import assert from 'node:assert/strict'
import { execFile } from 'node:child_process'
import { cpSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import path from 'node:path'
import { after, before, describe, it } from 'node:test'
import { fileURLToPath } from 'node:url'
import { promisify } from 'node:util'

import { formatSpec, generateSpec, parseArgs } from '../src/spec.ts'

const execFileAsync = promisify(execFile)

const PACKAGE_DIR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const CLI_PATH = path.join(PACKAGE_DIR, 'cli.js')

interface CliResult {
  code: number
  stdout: string
  stderr: string
}

async function runCliProcess(args: string[], cwd = PACKAGE_DIR): Promise<CliResult> {
  try {
    const { stdout, stderr } = await execFileAsync(process.execPath, [CLI_PATH, ...args], {
      cwd,
      maxBuffer: 10 * 1024 * 1024,
    })
    return { code: 0, stdout, stderr }
  } catch (error) {
    const err = error as { code?: number; stdout?: string; stderr?: string }
    return {
      code: typeof err.code === 'number' ? err.code : 1,
      stdout: err.stdout ?? '',
      stderr: err.stderr ?? '',
    }
  }
}

function createTempDir(prefix: string): string {
  return mkdtempSync(path.join(tmpdir(), prefix))
}

/** Copies packages and their runtime dependencies into an isolated node_modules directory. */
function copyPackageGraph(
  names: readonly string[],
  searchRoot: string,
  targetNodeModules: string,
): void {
  const copied = new Set<string>()
  const queue: Array<{ name: string; fromDir: string }> = names.map((name) => ({
    name,
    fromDir: searchRoot,
  }))

  while (queue.length > 0) {
    const { name, fromDir } = queue.shift()!
    if (copied.has(name)) {
      continue
    }

    const pkgDir = findPackageDir(name, fromDir)
    if (!pkgDir) {
      continue
    }
    copied.add(name)

    const realDir = realpathSync(pkgDir)
    const destDir = path.join(targetNodeModules, name)
    mkdirSync(path.dirname(destDir), { recursive: true })
    cpSync(realDir, destDir, { recursive: true, dereference: true })

    const manifest = JSON.parse(readFileSync(path.join(realDir, 'package.json'), 'utf8')) as {
      dependencies?: Record<string, string>
    }
    for (const dep of Object.keys(manifest.dependencies ?? {})) {
      if (!copied.has(dep)) {
        queue.push({ name: dep, fromDir: realDir })
      }
    }
  }
}

function findPackageDir(name: string, startDir: string): string | undefined {
  let dir = startDir
  while (true) {
    const candidate = path.join(dir, 'node_modules', name)
    try {
      readFileSync(path.join(candidate, 'package.json'))
      return candidate
    } catch {
      const parent = path.dirname(dir)
      if (parent === dir) {
        return undefined
      }
      dir = parent
    }
  }
}

describe('parseArgs', () => {
  it('parses target and all flags', () => {
    const parsed = parseArgs([
      'src/router.ts#appRouter',
      '--out',
      'out/spec.json',
      '--tsconfig=tsconfig.app.json',
      '--no-infer',
    ])
    assert.deepEqual(parsed, {
      file: 'src/router.ts',
      exportName: 'appRouter',
      out: 'out/spec.json',
      tsconfig: 'tsconfig.app.json',
      infer: false,
    })
  })

  it('returns null for --help', () => {
    assert.equal(parseArgs(['--help']), null)
    assert.equal(parseArgs(['-h']), null)
  })
})

describe('re-orpc-spec CLI', () => {
  let workDir: string

  before(() => {
    workDir = createTempDir('re-orpc-spec-test-')
    writeFileSync(
      path.join(workDir, 'tsconfig.json'),
      JSON.stringify(
        {
          compilerOptions: {
            target: 'esnext',
            module: 'nodenext',
            moduleResolution: 'nodenext',
            allowImportingTsExtensions: true,
            strict: true,
            noEmit: true,
            skipLibCheck: true,
          },
          include: ['**/*.ts'],
        },
        null,
        2,
      ),
    )

    const localModules = path.join(workDir, 'node_modules')
    copyPackageGraph(['@orpc/server', '@orpc/openapi', 'zod'], PACKAGE_DIR, localModules)
    writeFileSync(path.join(workDir, 'package.json'), JSON.stringify({ type: 'module' }))
  })

  after(() => {
    rmSync(workDir, { recursive: true, force: true })
  })

  it('infers types, emits x-re-orpc marks, and produces stable output on stdout', async () => {
    const routerFile = path.join(workDir, 'router-full.ts')
    writeFileSync(
      routerFile,
      `import { asyncIteratorObject, os } from '@orpc/server'
import { openapi } from '@orpc/openapi'
import * as z from 'zod'

export interface Note {
  id: string
  /** @type integer */
  revision: number
  createdAt: Date
  body?: string
}

const Base = z.object({ id: z.string() })

declare const anyVal: any
declare const unknownVal: unknown

export const router = {
  docs: {
    annotated: os
      .meta(openapi({ summary: 'Read note', description: 'Doc metadata is allowed', tags: ['notes'] }))
      .handler((): Note => ({ id: '1', revision: 1, createdAt: new Date(0) })),
  },
  marks: {
    voidOut: os.output(z.void()).handler(() => {}),
    undefinedOut: os.output(z.undefined()).handler(() => undefined),
    anyOut: os.output(z.any()).handler(() => 1),
    unknownOut: os.output(z.unknown()).handler(() => 'x'),
    optionalOut: os.output(Base.optional()).handler(() => undefined),
    nullishOut: os.output(z.string().nullish()).handler(() => undefined),
    nullableOut: os.output(Base.nullable()).handler(() => null),
    nullOut: os.output(z.null()).handler(() => null),
    defaultOut: os.output(z.string().default('x')).handler(() => 'x'),
    anyIn: os.input(z.any()).output(z.string()).handler(() => 'x'),
    unknownIn: os.input(z.unknown()).handler(() => 1),
    anyBoth: os.input(z.any()).output(z.any()).handler(({ input }) => input),
    voidIn: os.input(z.void()).output(z.string()).handler(() => 'x'),
    streamOut: os
      .output(asyncIteratorObject(z.object({ n: z.int() }), z.object({ total: z.int() })))
      .handler(async function* () {
        yield { n: 1 }
        return { total: 1 }
      }),
  },
  inferred: {
    nothing: os.handler(() => {}),
    anyVal: os.handler(() => anyVal),
    unknownVal: os.handler(() => unknownVal),
    maybe: os.handler((): Note | undefined => undefined),
  },
}
`,
    )

    const first = await runCliProcess([`${routerFile}#router`], workDir)
    assert.equal(first.code, 0, first.stderr)
    assert.equal(first.stderr, '')
    assert.ok(first.stdout.endsWith('\n'))
    assert.ok(!first.stdout.endsWith('\n\n'))

    const second = await runCliProcess([`${routerFile}#router`], workDir)
    assert.equal(second.code, 0, second.stderr)
    assert.equal(second.stdout, first.stdout)

    const doc = JSON.parse(first.stdout) as {
      openapi: string
      components?: { schemas?: Record<string, Record<string, unknown>> }
      paths: Record<string, { post?: Record<string, unknown> }>
    }

    assert.equal(doc.openapi, '3.2.0')
    assert.ok(doc.components?.schemas?.Note, 'inferred interface becomes a component')
    const noteProps = doc.components.schemas.Note.properties as Record<string, Record<string, unknown>>
    assert.equal(noteProps.revision?.type, 'integer')

    assert.deepEqual(doc.paths['/marks/voidOut']?.post?.['x-re-orpc'], { output: 'void' })
    assert.deepEqual(doc.paths['/marks/undefinedOut']?.post?.['x-re-orpc'], { output: 'void' })
    assert.deepEqual(doc.paths['/marks/anyOut']?.post?.['x-re-orpc'], { output: 'any' })
    assert.deepEqual(doc.paths['/marks/unknownOut']?.post?.['x-re-orpc'], { output: 'any' })
    assert.deepEqual(doc.paths['/marks/optionalOut']?.post?.['x-re-orpc'], { output: 'optional' })
    assert.deepEqual(doc.paths['/marks/nullishOut']?.post?.['x-re-orpc'], { output: 'optional' })

    assert.equal(doc.paths['/marks/nullableOut']?.post?.['x-re-orpc'], undefined)
    assert.equal(doc.paths['/marks/nullOut']?.post?.['x-re-orpc'], undefined)
    assert.equal(doc.paths['/marks/defaultOut']?.post?.['x-re-orpc'], undefined)
    assert.equal(doc.paths['/marks/streamOut']?.post?.['x-re-orpc'], undefined)

    assert.deepEqual(doc.paths['/marks/anyIn']?.post?.['x-re-orpc'], { input: 'any' })
    assert.deepEqual(doc.paths['/marks/unknownIn']?.post?.['x-re-orpc'], { input: 'any' })
    assert.deepEqual(doc.paths['/marks/anyBoth']?.post?.['x-re-orpc'], {
      input: 'any',
      output: 'any',
    })
    assert.equal(doc.paths['/marks/voidIn']?.post?.['x-re-orpc'], undefined)

    assert.equal(doc.paths['/inferred/nothing']?.post?.['x-re-orpc'], undefined)
    assert.equal(doc.paths['/inferred/anyVal']?.post?.['x-re-orpc'], undefined)
    assert.equal(doc.paths['/inferred/unknownVal']?.post?.['x-re-orpc'], undefined)
    assert.equal(doc.paths['/inferred/maybe']?.post?.['x-re-orpc'], undefined)
    assert.equal(doc.paths['/docs/annotated']?.post?.summary, 'Read note')
  })

  it('writes to --out without printing anything to stdout', async () => {
    const routerFile = path.join(workDir, 'router-out.ts')
    const outFile = path.join(workDir, 'nested', 'dir', 'spec.json')
    writeFileSync(
      routerFile,
      `import { os } from '@orpc/server'
import * as z from 'zod'
export const router = { ping: os.output(z.string()).handler(() => 'pong') }
`,
    )

    const res = await runCliProcess([`${routerFile}#router`, '--out', outFile], workDir)
    assert.equal(res.code, 0, res.stderr)
    assert.equal(res.stdout, '')
    assert.equal(res.stderr, '')

    const written = readFileSync(outFile, 'utf8')
    assert.ok(written.endsWith('\n'))
    const doc = JSON.parse(written) as { paths: Record<string, unknown> }
    assert.ok(doc.paths['/ping'])
  })

  it('supports --no-infer and lists every procedure missing .output()', async () => {
    const missingFile = path.join(workDir, 'router-missing-output.ts')
    writeFileSync(
      missingFile,
      `import { os } from '@orpc/server'
import * as z from 'zod'
export const router = {
  ok: os.output(z.string()).handler(() => 'ok'),
  firstMissing: os.handler(() => 1),
  nested: {
    secondMissing: os.input(z.string()).handler(() => true),
  },
}
`,
    )

    const fail = await runCliProcess([`${missingFile}#router`, '--no-infer'], workDir)
    assert.notEqual(fail.code, 0)
    assert.equal(fail.stdout, '')
    assert.match(fail.stderr, /firstMissing/)
    assert.match(fail.stderr, /nested\.secondMissing/)
    assert.doesNotMatch(fail.stderr, /\n\s+at\s/)

    const completeFile = path.join(workDir, 'router-complete.ts')
    writeFileSync(
      completeFile,
      `import { os } from '@orpc/server'
import * as z from 'zod'
export const router = {
  ok: os.output(z.string()).handler(() => 'ok'),
  voidOp: os.output(z.void()).handler(() => {}),
  anyOp: os.output(z.any()).handler(() => 1),
  optOp: os.output(z.string().optional()).handler(() => undefined),
}
`,
    )

    const ok = await runCliProcess([`${completeFile}#router`, '--no-infer'], workDir)
    assert.equal(ok.code, 0, ok.stderr)
    const doc = JSON.parse(ok.stdout) as {
      paths: Record<string, { post?: Record<string, unknown> }>
    }
    assert.deepEqual(doc.paths['/voidOp']?.post?.['x-re-orpc'], { output: 'void' })
    assert.deepEqual(doc.paths['/anyOp']?.post?.['x-re-orpc'], { output: 'any' })
    assert.deepEqual(doc.paths['/optOp']?.post?.['x-re-orpc'], { output: 'optional' })
  })

  it('fails listing every procedure with a custom openapi() route or non-path operationId', async () => {
    const badRoutesFile = path.join(workDir, 'router-bad-routes.ts')
    writeFileSync(
      badRoutesFile,
      `import { os } from '@orpc/server'
import { openapi } from '@orpc/openapi'
import * as z from 'zod'

export const router = {
  ok: os.output(z.string()).handler(() => 'ok'),
  customMethod: os.meta(openapi({ method: 'GET' })).output(z.string()).handler(() => 'a'),
  customPath: os.meta(openapi({ path: '/elsewhere' })).output(z.string()).handler(() => 'b'),
  customPrefix: os.meta(openapi({ prefix: '/v1' })).output(z.string()).handler(() => 'c'),
  customOpId: os.meta(openapi({ operationId: 'wrongName' })).output(z.string()).handler(() => 'd'),
  customDetailed: os
    .meta(openapi({ inputStructure: 'detailed' }))
    .input(z.object({ query: z.object({ q: z.string() }) }))
    .output(z.string())
    .handler(() => 'e'),
  customSpec: os
    .meta(openapi({ spec: (s) => s }))
    .output(z.string())
    .handler(() => 'f'),
}
`,
    )

    const res = await runCliProcess([`${badRoutesFile}#router`], workDir)
    assert.notEqual(res.code, 0)
    assert.equal(res.stdout, '')
    for (const name of [
      'customMethod',
      'customPath',
      'customPrefix',
      'customOpId',
      'customDetailed',
      'customSpec',
    ]) {
      assert.match(res.stderr, new RegExp(name), `expected stderr to list ${name}`)
    }
    assert.doesNotMatch(res.stderr, /\n\s+at\s/)
  })

  it('works for a router in an isolated project with its own @orpc/server, zod, and tsconfig paths', async () => {
    const otherDir = createTempDir('re-orpc-other-project-')
    try {
      const otherNm = path.join(otherDir, 'node_modules')
      copyPackageGraph(['@orpc/server', 'zod'], PACKAGE_DIR, otherNm)

      writeFileSync(path.join(otherDir, 'package.json'), JSON.stringify({ type: 'module' }))
      const customTsconfig = path.join(otherDir, 'tsconfig.custom.json')
      writeFileSync(
        customTsconfig,
        JSON.stringify(
          {
            compilerOptions: {
              target: 'esnext',
              module: 'nodenext',
              moduleResolution: 'nodenext',
              allowImportingTsExtensions: true,
              strict: true,
              noEmit: true,
              skipLibCheck: true,
              paths: {
                '@models/*': ['./src/models/*'],
              },
            },
            include: ['src/**/*.ts'],
          },
          null,
          2,
        ),
      )

      mkdirSync(path.join(otherDir, 'src/models'), { recursive: true })
      writeFileSync(
        path.join(otherDir, 'src/models/item.ts'),
        `export interface Item {
  id: string
  /** @type integer */
  count: number
}

export function makeItem(id: string): Item {
  return { id, count: 2 }
}
`,
      )
      const otherRouter = path.join(otherDir, 'src/router.ts')
      writeFileSync(
        otherRouter,
        `import { os } from '@orpc/server'
import * as z from 'zod'
import { makeItem, type Item } from '@models/item.ts'

const Tag = z.object({ slug: z.string() }).meta({ id: 'Tag' })

export const appRouter = {
  items: {
    get: os.input(z.object({ id: z.string() })).handler(({ input }): Item => makeItem(input.id)),
    tag: os.output(Tag.optional()).handler(() => undefined),
  },
}
`,
      )

      // Run from PACKAGE_DIR (a different cwd) passing --tsconfig explicitly.
      const res = await runCliProcess(
        [`${otherRouter}#appRouter`, '--tsconfig', customTsconfig],
        PACKAGE_DIR,
      )
      assert.equal(res.code, 0, res.stderr)
      const doc = JSON.parse(res.stdout) as {
        components?: { schemas?: Record<string, unknown> }
        paths: Record<string, { post?: Record<string, unknown> }>
      }
      assert.ok(doc.components?.schemas?.Item)
      assert.ok(doc.components?.schemas?.Tag)
      assert.deepEqual(doc.paths['/items/tag']?.post?.['x-re-orpc'], { output: 'optional' })

      // Also verify automatic discovery when a default tsconfig.json is present.
      cpSync(customTsconfig, path.join(otherDir, 'tsconfig.json'))
      const autoRes = await runCliProcess([`${otherRouter}#appRouter`], PACKAGE_DIR)
      assert.equal(autoRes.code, 0, autoRes.stderr)
      assert.equal(autoRes.stdout, res.stdout)
    } finally {
      rmSync(otherDir, { recursive: true, force: true })
    }
  })

  it('prints clear errors without stack traces for user mistakes', async () => {
    const cases: Array<{ name: string; args: string[]; match: RegExp }> = [
      { name: 'no args', args: [], match: /Missing <file>#<export>/ },
      { name: 'missing hash', args: ['router.ts'], match: /Expected <file>#<export>/ },
      { name: 'unknown flag', args: ['--wat'], match: /Unknown option/ },
      { name: 'missing file', args: ['does-not-exist.ts#router'], match: /does not exist/ },
      { name: 'directory target', args: [`${workDir}#router`], match: /is a directory/ },
    ]

    for (const c of cases) {
      const res = await runCliProcess(c.args, workDir)
      assert.notEqual(res.code, 0, c.name)
      assert.equal(res.stdout, '', c.name)
      assert.match(res.stderr, c.match, c.name)
      assert.doesNotMatch(res.stderr, /\n\s+at\s/, `${c.name} must not print a stack trace`)
    }

    const badExportsFile = path.join(workDir, 'bad-exports.ts')
    writeFileSync(
      badExportsFile,
      `export const num = 42
export const nil = null
export const arr = [1, 2]
export const empty = {}
export const plain = { a: 1, b: 'two' }
`,
    )

    const missingExport = await runCliProcess([`${badExportsFile}#nope`], workDir)
    assert.notEqual(missingExport.code, 0)
    assert.match(missingExport.stderr, /Export "nope" was not found/)
    assert.doesNotMatch(missingExport.stderr, /\n\s+at\s/)

    for (const exp of ['num', 'nil', 'arr', 'empty', 'plain']) {
      const res = await runCliProcess([`${badExportsFile}#${exp}`], workDir)
      assert.notEqual(res.code, 0, exp)
      assert.equal(res.stdout, '', exp)
      assert.match(res.stderr, /not an oRPC router or contract/, exp)
      assert.doesNotMatch(res.stderr, /\n\s+at\s/, `${exp} must not print a stack trace`)
    }
  })

  it('works programmatically via generateSpec and formatSpec', async () => {
    const file = path.join(workDir, 'router-prog.ts')
    writeFileSync(
      file,
      `import { os } from '@orpc/server'
import * as z from 'zod'
export const router = {
  echo: os.input(z.string()).output(z.string()).handler(({ input }) => input),
}
`,
    )
    const doc = await generateSpec({ file, exportName: 'router', infer: true, cwd: workDir })
    const formatted = formatSpec(doc)
    assert.ok(formatted.startsWith('{\n  "openapi": "3.2.0"'))
    assert.ok(formatted.endsWith('\n'))
  })
})

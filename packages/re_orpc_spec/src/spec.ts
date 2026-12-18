import { existsSync, statSync } from 'node:fs'
import path from 'node:path'
import { pathToFileURL } from 'node:url'

import { OpenAPIGenerator as InferOpenAPIGenerator } from '@orpc/experimental-openapi-inference'
import {
  DEFAULT_OPENAPI_METHOD,
  getDynamicPathParams,
  getOpenAPIMeta,
  OpenAPIGenerator as StockOpenAPIGenerator,
  OpenAPIGeneratorError,
} from '@orpc/openapi'
import type { AnyRouter } from '@orpc/server'
import { Lazy, unlazy, walkProcedureContractsAsync } from '@orpc/server'
import { ZodToJsonSchemaConverter } from '@orpc/zod'
import { tsImport } from 'tsx/esm/api'

const ASYNC_ITERATOR_SCHEMA_SYMBOL = Symbol.for('ORPC_ASYNC_ITERATOR_OBJECT_SCHEMA_DETAILS')
const SENTINEL = Symbol('re-orpc-spec-sentinel')

export type OutputMark = 'void' | 'any' | 'optional'

export interface CliOptions {
  file: string
  exportName: string
  out?: string
  tsconfig?: string
  infer: boolean
}

export interface GenerateSpecOptions {
  file: string
  exportName: string
  tsconfig?: string
  infer?: boolean
  cwd?: string
}

/** User-facing CLI error printed without a stack trace. */
export class CliError extends Error {
  override readonly name = 'CliError'
}

export const USAGE =
  'Usage: re-orpc-spec <file>#<export> [--out <file>] [--tsconfig <file>] [--no-infer]'

/** Parses CLI arguments into options, or returns `null` when `--help` was requested. */
export function parseArgs(argv: readonly string[]): CliOptions | null {
  let target: string | undefined
  let out: string | undefined
  let tsconfig: string | undefined
  let infer = true

  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i]!

    if (arg === '--help' || arg === '-h') {
      return null
    }

    if (arg === '--no-infer') {
      infer = false
      continue
    }

    if (arg === '--out' || arg.startsWith('--out=')) {
      const value = arg === '--out' ? argv[++i] : arg.slice('--out='.length)
      if (!value) {
        throw new CliError('Missing value for --out.')
      }
      out = value
      continue
    }

    if (arg === '--tsconfig' || arg.startsWith('--tsconfig=')) {
      const value = arg === '--tsconfig' ? argv[++i] : arg.slice('--tsconfig='.length)
      if (!value) {
        throw new CliError('Missing value for --tsconfig.')
      }
      tsconfig = value
      continue
    }

    if (arg.startsWith('-')) {
      throw new CliError(`Unknown option "${arg}".\n${USAGE}`)
    }

    if (target !== undefined) {
      throw new CliError(`Unexpected argument "${arg}".\n${USAGE}`)
    }

    target = arg
  }

  if (!target) {
    throw new CliError(`Missing <file>#<export> argument.\n${USAGE}`)
  }

  const hashIndex = target.lastIndexOf('#')
  if (hashIndex <= 0 || hashIndex === target.length - 1) {
    throw new CliError(`Invalid target "${target}". Expected <file>#<export>.\n${USAGE}`)
  }

  const file = target.slice(0, hashIndex)
  const exportName = target.slice(hashIndex + 1)

  return { file, exportName, out, tsconfig, infer }
}

/** Loads a router or contract module and generates its OpenAPI 3.2 document. */
export async function generateSpec(options: GenerateSpecOptions): Promise<Record<string, unknown>> {
  const cwd = options.cwd ?? process.cwd()
  const infer = options.infer ?? true
  const absFile = path.resolve(cwd, options.file)

  const fileStats = statSync(absFile, { throwIfNoEntry: false })
  if (!fileStats) {
    throw new CliError(`File "${options.file}" does not exist (${absFile}).`)
  }
  if (fileStats.isDirectory()) {
    throw new CliError(`"${options.file}" is a directory, expected a router or contract file.`)
  }

  const resolvedTsconfig =
    options.tsconfig === undefined ? undefined : resolveTsconfigOption(options.tsconfig, cwd)

  const mod = await loadModule(absFile, options.file, resolvedTsconfig)

  if (!Object.hasOwn(mod, options.exportName) || mod[options.exportName] === undefined) {
    const available = Object.keys(mod).filter((k) => mod[k] !== undefined)
    const hint = available.length ? ` Available exports: ${available.join(', ')}.` : ''
    throw new CliError(`Export "${options.exportName}" was not found in "${options.file}".${hint}`)
  }

  const rawExport = mod[options.exportName]
  const router = await unwrapRouter(rawExport, options.exportName, options.file)

  const procedures: WalkedContract[] = []
  await walkProcedureContractsAsync(router as AnyRouter, (contract, procPath) => {
    procedures.push({ contract: contract as ContractLike, path: [...procPath] })
  })

  if (procedures.length === 0) {
    throw new CliError(
      `Export "${options.exportName}" in "${options.file}" is not an oRPC router or contract (no procedures found).`,
    )
  }

  const problems = collectValidationProblems(procedures, infer)
  if (problems.length > 0) {
    throw new CliError(problems.join('\n'))
  }

  const converter = new ZodToJsonSchemaConverter()
  let doc: OpenAPIDocLike

  try {
    if (infer) {
      const generator = new InferOpenAPIGenerator({ converters: [converter] })
      doc = (await generator.generate(router as AnyRouter, {
        source: {
          file: absFile,
          export: options.exportName,
          tsconfig: resolvedTsconfig,
        },
      })) as unknown as OpenAPIDocLike
    } else {
      const generator = new StockOpenAPIGenerator({ converters: [converter] })
      doc = (await generator.generate(router as AnyRouter)) as unknown as OpenAPIDocLike
    }
  } catch (error) {
    if (error instanceof OpenAPIGeneratorError || error instanceof Error) {
      throw new CliError(error.message)
    }
    throw error
  }

  await annotateMarks(doc, procedures)
  return doc
}

/** Formats a generated OpenAPI document as stable, indented JSON ending with a newline. */
export function formatSpec(doc: Record<string, unknown>): string {
  return `${JSON.stringify(doc, null, 2)}\n`
}

interface StandardSchemaLike {
  '~standard': {
    [key: symbol]: unknown
    validate(value: unknown):
      | { value: unknown; issues?: undefined }
      | { issues: readonly unknown[] }
      | Promise<{ value: unknown; issues?: undefined } | { issues: readonly unknown[] }>
  }
}

interface ContractLike {
  '~orpc': {
    inputSchemas?: StandardSchemaLike[] | undefined
    outputSchemas?: StandardSchemaLike[] | undefined
    errorMap: Record<string, unknown>
    meta: Record<string, unknown>
  }
}

interface WalkedContract {
  contract: ContractLike
  path: string[]
}

interface OperationLike {
  operationId?: string
  requestBody?: unknown
  responses?: Record<string, { content?: Record<string, unknown> }>
  'x-re-orpc'?: { input?: 'any'; output?: OutputMark }
}

interface OpenAPIDocLike extends Record<string, unknown> {
  paths?: Record<string, Record<string, OperationLike>>
}

function resolveTsconfigOption(tsconfig: string, cwd: string): string {
  const abs = path.resolve(cwd, tsconfig)
  const stats = statSync(abs, { throwIfNoEntry: false })
  const target = stats?.isDirectory() ? path.join(abs, 'tsconfig.json') : abs

  if (!existsSync(target)) {
    throw new CliError(`tsconfig "${tsconfig}" does not exist (${target}).`)
  }
  return target
}

function findNearestTsconfig(directory: string): string | undefined {
  let current = directory
  while (true) {
    const candidate = path.join(current, 'tsconfig.json')
    if (existsSync(candidate)) {
      return candidate
    }
    const parent = path.dirname(current)
    if (parent === current) {
      return undefined
    }
    current = parent
  }
}

async function loadModule(
  absFile: string,
  displayFile: string,
  tsconfig: string | undefined,
): Promise<Record<string, unknown>> {
  const url = pathToFileURL(absFile).href
  const importTsconfig = tsconfig ?? findNearestTsconfig(path.dirname(absFile))
  try {
    return (await tsImport(url, { parentURL: url, tsconfig: importTsconfig })) as Record<
      string,
      unknown
    >
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error)
    throw new CliError(`Failed to load "${displayFile}": ${message}`)
  }
}

async function unwrapRouter(
  value: unknown,
  exportName: string,
  displayFile: string,
): Promise<object> {
  let current = value
  if (current instanceof Lazy) {
    current = (await unlazy(current)).default
  }

  if (
    current === null ||
    typeof current !== 'object' ||
    Array.isArray(current) ||
    current instanceof Date ||
    current instanceof RegExp ||
    current instanceof Map ||
    current instanceof Set ||
    current instanceof Error
  ) {
    throw new CliError(
      `Export "${exportName}" in "${displayFile}" is not an oRPC router or contract.`,
    )
  }

  return current
}

function collectValidationProblems(procedures: readonly WalkedContract[], infer: boolean): string[] {
  const problems: string[] = []

  for (const { contract, path: procPath } of procedures) {
    const name = procPath.length ? procPath.join('.') : '(root)'
    const expectedHttpPath = pathToHttpPath(procPath)
    const expectedOperationId = procPath.join('.')
    const meta = getOpenAPIMeta(contract as never)

    if (meta?.method !== undefined && meta.method !== DEFAULT_OPENAPI_METHOD) {
      problems.push(`Procedure "${name}" defines a custom openapi() method "${meta.method}".`)
    }

    const postPath = meta?.path ?? expectedHttpPath
    const effectivePath = meta?.prefix ? mergeHttpPath(meta.prefix, postPath) : postPath
    if (effectivePath !== expectedHttpPath || getDynamicPathParams(effectivePath)?.length) {
      problems.push(
        `Procedure "${name}" defines a custom openapi() route "${effectivePath}" (expected "${expectedHttpPath}").`,
      )
    }

    if (meta?.inputStructure !== undefined && meta.inputStructure !== 'compact') {
      problems.push(
        `Procedure "${name}" defines a custom openapi() inputStructure "${meta.inputStructure}".`,
      )
    }

    if (meta?.outputStructure !== undefined && meta.outputStructure !== 'compact') {
      problems.push(
        `Procedure "${name}" defines a custom openapi() outputStructure "${meta.outputStructure}".`,
      )
    }

    if (meta?.successStatus !== undefined && meta.successStatus !== 200) {
      problems.push(
        `Procedure "${name}" defines a custom openapi() successStatus ${meta.successStatus}.`,
      )
    }

    if (meta?.spec !== undefined) {
      problems.push(`Procedure "${name}" defines a custom openapi() spec override.`)
    }

    if (meta?.operationId !== undefined && meta.operationId !== expectedOperationId) {
      problems.push(
        `Procedure "${name}" has operationId "${meta.operationId}" (expected "${expectedOperationId}").`,
      )
    }

    if (!infer && (!contract['~orpc'].outputSchemas || contract['~orpc'].outputSchemas.length === 0)) {
      problems.push(`Procedure "${name}" has no .output() schema (required with --no-infer).`)
    }
  }

  return problems
}

async function annotateMarks(
  doc: OpenAPIDocLike,
  procedures: readonly WalkedContract[],
): Promise<void> {
  const problems: string[] = []

  for (const { contract, path: procPath } of procedures) {
    const name = procPath.length ? procPath.join('.') : '(root)'
    const httpPath = pathToHttpPath(procPath)
    const expectedOperationId = procPath.join('.')
    const operation = doc.paths?.[httpPath]?.post

    if (!operation) {
      problems.push(`Procedure "${name}" was not found at POST ${httpPath} in generated spec.`)
      continue
    }

    if (operation.operationId !== expectedOperationId) {
      problems.push(
        `Procedure "${name}" generated operationId "${operation.operationId ?? ''}" (expected "${expectedOperationId}").`,
      )
      continue
    }

    // An input schema that takes any value leaves no request body behind.
    const inputSchemas = contract['~orpc'].inputSchemas
    if (inputSchemas?.length && operation.requestBody === undefined) {
      if ((await runValidation(inputSchemas, SENTINEL)).ok) {
        operation['x-re-orpc'] = { input: 'any' }
      }
    }

    const outputSchemas = contract['~orpc'].outputSchemas
    if (!outputSchemas || outputSchemas.length === 0 || isAsyncIteratorSchemas(outputSchemas)) {
      continue
    }

    const content = operation.responses?.['200']?.content ?? {}
    if ('text/event-stream' in content) {
      continue
    }

    const hasContent = Object.keys(content).length > 0
    const mark = await detectOutputMark(outputSchemas, hasContent)
    if (mark !== undefined) {
      operation['x-re-orpc'] = { ...operation['x-re-orpc'], output: mark }
    }
  }

  if (problems.length > 0) {
    throw new CliError(problems.join('\n'))
  }
}

function isAsyncIteratorSchemas(schemas: readonly StandardSchemaLike[]): boolean {
  return schemas.every((schema) => schema['~standard'][ASYNC_ITERATOR_SCHEMA_SYMBOL] !== undefined)
}

async function detectOutputMark(
  outputSchemas: readonly StandardSchemaLike[],
  hasContent: boolean,
): Promise<OutputMark | undefined> {
  const sentinelResult = await runValidation(outputSchemas, SENTINEL)
  if (sentinelResult.ok) {
    return hasContent ? undefined : 'any'
  }

  const undefinedResult = await runValidation(outputSchemas, undefined)
  if (undefinedResult.ok && undefinedResult.value === undefined) {
    return hasContent ? 'optional' : 'void'
  }

  return undefined
}

async function runValidation(
  schemas: readonly StandardSchemaLike[],
  value: unknown,
): Promise<{ ok: true; value: unknown } | { ok: false }> {
  let current = value
  for (const schema of schemas) {
    try {
      const result = await schema['~standard'].validate(current)
      if (result.issues) {
        return { ok: false }
      }
      current = result.value
    } catch {
      return { ok: false }
    }
  }
  return { ok: true, value: current }
}

function pathToHttpPath(segments: readonly string[]): `/${string}` {
  return `/${segments.map((segment) => encodeURIComponent(segment)).join('/')}`
}

function mergeHttpPath(a: `/${string}`, b: `/${string}`): `/${string}` {
  return `${a.endsWith('/') ? a.slice(0, -1) : a}${b}` as `/${string}`
}

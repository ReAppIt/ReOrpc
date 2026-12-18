import { mkdirSync, writeFileSync } from 'node:fs'
import path from 'node:path'

import { CliError, formatSpec, generateSpec, parseArgs, USAGE } from './spec.ts'

/** Runs the re-orpc-spec CLI and returns the process exit code. */
export async function runCli(argv: readonly string[]): Promise<number> {
  try {
    const options = parseArgs(argv)
    if (options === null) {
      await writeStream(process.stdout, `${USAGE}\n`)
      return 0
    }

    const doc = await generateSpec({
      file: options.file,
      exportName: options.exportName,
      tsconfig: options.tsconfig,
      infer: options.infer,
    })

    const output = formatSpec(doc)

    if (options.out !== undefined) {
      const outPath = path.resolve(options.out)
      mkdirSync(path.dirname(outPath), { recursive: true })
      writeFileSync(outPath, output, 'utf8')
    } else {
      await writeStream(process.stdout, output)
    }

    return 0
  } catch (error) {
    if (error instanceof CliError) {
      await writeStream(process.stderr, `${error.message}\n`)
      return 1
    }

    const message = error instanceof Error ? error.message : String(error)
    await writeStream(process.stderr, `Unexpected error: ${message}\n`)
    return 1
  }
}

function writeStream(stream: NodeJS.WriteStream, text: string): Promise<void> {
  return new Promise((resolve, reject) => {
    stream.write(text, (error) => (error ? reject(error) : resolve()))
  })
}

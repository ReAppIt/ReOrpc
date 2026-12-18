#!/usr/bin/env node
import { register } from 'tsx/esm/api'

const unregister = register()
try {
  const { runCli } = await import('./src/main.ts')
  process.exitCode = await runCli(process.argv.slice(2))
} finally {
  await unregister()
}

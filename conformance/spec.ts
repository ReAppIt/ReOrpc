import { fileURLToPath } from 'node:url'

import { OpenAPIGenerator } from '@orpc/experimental-openapi-inference'
import { ZodToJsonSchemaConverter } from '@orpc/zod'

import { router } from './router.ts'

// Prints the router's OpenAPI document: `node spec.ts > spec.json`.
const generator = new OpenAPIGenerator({ converters: [new ZodToJsonSchemaConverter()] })
const spec = await generator.generate(router, {
  source: { file: fileURLToPath(new URL('./router.ts', import.meta.url)), export: 'router' },
})

process.stdout.write(`${JSON.stringify(spec, null, 2)}\n`)

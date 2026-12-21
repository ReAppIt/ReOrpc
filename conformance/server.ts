import { realpathSync } from 'node:fs'
import { createServer, type IncomingMessage, type Server, type ServerResponse } from 'node:http'
import type { AddressInfo } from 'node:net'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

import { RPCHandler } from '@orpc/server/node'
import { RequestHeadersHandlerPlugin, ResponseHeadersHandlerPlugin } from '@orpc/server/plugins'

import { type ConformanceContext, router } from './router.ts'
import { ConformanceState } from './state.ts'

const GET_ALLOWED_PATHS = new Set(['http.getAllowed', 'http.inspect'])
const DEFAULT_METHODS = new Set(['POST', 'PUT', 'PATCH', 'DELETE'])

export interface StartedConformanceServer {
  server: Server
  port: number
  origin: string
  rpcUrl: string
  state: ConformanceState
  close(): Promise<void>
}

/** Starts the conformance HTTP server on 127.0.0.1 with an OS-assigned port. */
export async function startConformanceServer(port = 0): Promise<StartedConformanceServer> {
  const state = new ConformanceState()
  const openPlainResponses = new Set<ServerResponse>()

  const handler = new RPCHandler<ConformanceContext>(router, {
    allowMethods: (method, _procedure, procPath) => {
      if (DEFAULT_METHODS.has(method)) {
        return true
      }
      return method === 'GET' && GET_ALLOWED_PATHS.has(procPath.join('.'))
    },
    plugins: [new RequestHeadersHandlerPlugin(), new ResponseHeadersHandlerPlugin()],
  })

  const server = createServer(async (req, res) => {
    try {
      if (handlePlainRoute(req, res, state, openPlainResponses)) {
        return
      }

      const result = await handler.handle(req, res, {
        prefix: '/rpc',
        context: {
          method: req.method ?? 'POST',
          state,
        },
      })

      if (!result.matched && !res.writableEnded) {
        res.statusCode = 404
        res.setHeader('content-type', 'text/plain; charset=utf-8')
        res.end('Not Found')
      }
    } catch (error) {
      if (!res.headersSent) {
        res.statusCode = 500
        res.setHeader('content-type', 'text/plain; charset=utf-8')
      }
      if (!res.writableEnded) {
        res.end(error instanceof Error ? error.message : 'Internal Server Error')
      }
    }
  })

  await new Promise<void>((resolve, reject) => {
    server.once('error', reject)
    server.listen(port, '127.0.0.1', () => {
      server.off('error', reject)
      resolve()
    })
  })

  const address = server.address() as AddressInfo
  const origin = `http://127.0.0.1:${address.port}`

  return {
    server,
    port: address.port,
    origin,
    rpcUrl: `${origin}/rpc`,
    state,
    close: async () => {
      for (const res of openPlainResponses) {
        res.destroy()
      }
      openPlainResponses.clear()
      server.closeAllConnections()
      await new Promise<void>((resolve) => server.close(() => resolve()))
    },
  }
}

function handlePlainRoute(
  req: IncomingMessage,
  res: ServerResponse,
  state: ConformanceState,
  openPlainResponses: Set<ServerResponse>,
): boolean {
  const url = new URL(req.url ?? '/', 'http://127.0.0.1')

  switch (url.pathname) {
    case '/plain/html': {
      res.statusCode = 200
      res.setHeader('content-type', 'text/html; charset=utf-8')
      res.end('<!doctype html><html><body><h1>Captive Portal</h1></body></html>')
      return true
    }

    case '/plain/untyped': {
      // Chunked, so the response has neither a content-type nor a content-length.
      res.statusCode = 200
      res.write('<!doctype html><html><body>')
      res.end('<h1>Captive Portal</h1></body></html>')
      return true
    }

    case '/plain/redirect': {
      res.statusCode = 302
      res.setHeader('location', '/plain/html')
      res.setHeader('content-type', 'text/plain; charset=utf-8')
      res.end('Found')
      return true
    }

    case '/plain/bad-gateway': {
      res.statusCode = 502
      res.setHeader('content-type', 'text/html; charset=utf-8')
      res.end('<!doctype html><html><body><h1>502 Bad Gateway</h1></body></html>')
      return true
    }

    case '/plain/cut-stream': {
      const mode = url.searchParams.get('mode')
      res.writeHead(200, {
        'content-type': 'text/event-stream; charset=utf-8',
        'cache-control': 'no-cache',
        connection: 'close',
      })
      res.write('id: 1\ndata: {"json":{"n":1}}\n\n')
      if (mode === 'eof') {
        // Ends cleanly after a complete event without sending event: close.
        res.end()
      } else if (mode === 'drop') {
        // Drops the connection without ending the response.
        res.write('data: {"json":{"n":2}', () => res.destroy())
      } else {
        // Cut in the middle of an event with no terminating blank line.
        res.write('data: {"json":{"n":2}')
        res.end()
      }
      return true
    }

    case '/plain/silent-stream': {
      const release = state.trackStream()
      openPlainResponses.add(res)
      const cleanup = () => {
        openPlainResponses.delete(res)
        release()
      }
      res.once('close', cleanup)
      res.once('error', cleanup)
      res.writeHead(200, {
        'content-type': 'text/event-stream; charset=utf-8',
        'cache-control': 'no-cache',
      })
      res.flushHeaders()
      return true
    }

    case '/plain/open-streams': {
      res.statusCode = 200
      res.setHeader('content-type', 'application/json; charset=utf-8')
      res.end(JSON.stringify({ count: state.openStreams }))
      return true
    }

    default:
      return false
  }
}

function isMainModule(): boolean {
  if (!process.argv[1]) {
    return false
  }
  try {
    return realpathSync(path.resolve(process.argv[1])) === realpathSync(fileURLToPath(import.meta.url))
  } catch {
    return false
  }
}

if (isMainModule()) {
  const started = await startConformanceServer(0)
  process.stdout.write(`${JSON.stringify({ port: started.port })}\n`)

  const shutdown = () => {
    void started.close().finally(() => process.exit(0))
  }
  process.once('SIGINT', shutdown)
  process.once('SIGTERM', shutdown)
}

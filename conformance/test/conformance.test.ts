import assert from 'node:assert/strict'
import { execFile, spawn } from 'node:child_process'
import { readFileSync } from 'node:fs'
import path from 'node:path'
import { after, before, describe, it } from 'node:test'
import { fileURLToPath } from 'node:url'
import { promisify } from 'node:util'

import {
  createORPCClient,
  getEventMeta,
  isDefinedError,
  MalformedResponseError,
  ORPCError,
  safe,
  TimeoutError,
} from '@orpc/client'
import { RPCLink } from '@orpc/client/fetch'
import { RetryAfterLinkPlugin, RetryLinkPlugin, TimeoutLinkPlugin } from '@orpc/client/plugins'
import type { RouterClient } from '@orpc/server'

import type { AppRouter } from '../router.ts'
import { startConformanceServer, type StartedConformanceServer } from '../server.ts'

const execFileAsync = promisify(execFile)

const CONFORMANCE_DIR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')

async function waitForOpenStreams(origin: string, expected: number, timeoutMs = 2000): Promise<void> {
  const deadline = Date.now() + timeoutMs
  while (Date.now() < deadline) {
    const res = await fetch(`${origin}/plain/open-streams`)
    const body = (await res.json()) as { count: number }
    if (body.count === expected) {
      return
    }
    await new Promise((r) => setTimeout(r, 20))
  }
  const res = await fetch(`${origin}/plain/open-streams`)
  const body = (await res.json()) as { count: number }
  assert.equal(body.count, expected, `expected open streams to reach ${expected}`)
}

describe('conformance spec freshness', () => {
  it('matches the output of spec.ts', async () => {
    const { stdout } = await execFileAsync(process.execPath, ['spec.ts'], {
      cwd: CONFORMANCE_DIR,
      maxBuffer: 10 * 1024 * 1024,
    })
    const committed = readFileSync(path.join(CONFORMANCE_DIR, 'spec.json'), 'utf8')
    assert.equal(
      committed,
      stdout,
      'conformance/spec.json is stale; run `node spec.ts > spec.json`',
    )
  })
})

describe('conformance server process startup', () => {
  it('starts on a free port, prints exactly {"port": N}, and exits on SIGTERM', async () => {
    const child = spawn(process.execPath, [path.join(CONFORMANCE_DIR, 'server.ts')], {
      cwd: CONFORMANCE_DIR,
      stdio: ['ignore', 'pipe', 'pipe'],
    })

    let stdout = ''
    let stderr = ''
    child.stderr.on('data', (chunk: Buffer) => {
      stderr += chunk.toString('utf8')
    })

    const line = await new Promise<string>((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error(`Timed out waiting for port. stderr=${stderr}`)), 5000)
      child.stdout.on('data', (chunk: Buffer) => {
        stdout += chunk.toString('utf8')
        const nl = stdout.indexOf('\n')
        if (nl !== -1) {
          clearTimeout(timer)
          resolve(stdout.slice(0, nl))
        }
      })
      child.once('exit', (code) => {
        clearTimeout(timer)
        reject(new Error(`Server exited early with code ${code}. stderr=${stderr}`))
      })
    })

    try {
      const parsed = JSON.parse(line) as { port: number }
      assert.equal(typeof parsed.port, 'number')
      assert.ok(parsed.port > 0)
      assert.equal(stdout, `${line}\n`)

      const res = await fetch(`http://127.0.0.1:${parsed.port}/plain/open-streams`)
      assert.equal(res.status, 200)
      assert.deepEqual(await res.json(), { count: 0 })
    } finally {
      child.kill('SIGTERM')
      await new Promise<void>((resolve) => child.once('exit', () => resolve()))
    }
    assert.equal(stderr, '')
  })
})

describe('conformance server with @orpc/client', () => {
  let srv: StartedConformanceServer
  let client: RouterClient<AppRouter>

  before(async () => {
    srv = await startConformanceServer(0)
    client = createORPCClient(new RPCLink({ origin: srv.origin, url: '/rpc' }))
  })

  after(async () => {
    await srv.close()
  })

  it('echoes every value type alone and nested, and handles no-input/no-output', async () => {
    assert.equal(await client.values.echo(undefined), undefined)
    assert.equal(await client.values.echo(null), null)
    assert.equal(await client.values.echo(true), true)
    assert.equal(await client.values.echo(42), 42)
    assert.equal(await client.values.echo(3.5), 3.5)
    assert.ok(Number.isNaN(await client.values.echo(Number.NaN)))
    assert.equal(await client.values.echo(Number.POSITIVE_INFINITY), Number.POSITIVE_INFINITY)
    assert.equal(await client.values.echo(Number.NEGATIVE_INFINITY), Number.NEGATIVE_INFINITY)
    assert.equal(await client.values.echo(9007199254740993n), 9007199254740993n)

    const epoch = new Date('2025-01-02T03:04:05.678Z')
    const echoedDate = (await client.values.echo(epoch)) as Date
    assert.ok(echoedDate instanceof Date)
    assert.equal(echoedDate.getTime(), epoch.getTime())

    const invalidDate = (await client.values.echo(new Date(Number.NaN))) as Date
    assert.ok(invalidDate instanceof Date)
    assert.ok(Number.isNaN(invalidDate.getTime()))

    const url = new URL('https://example.com/path?a=1#frag')
    const echoedUrl = (await client.values.echo(url)) as URL
    assert.ok(echoedUrl instanceof URL)
    assert.equal(echoedUrl.href, url.href)

    const nested = {
      big: -12345678901234567890n,
      dates: new Set([epoch]),
      map: new Map<unknown, unknown>([
        ['k', url],
        [1n, [Number.NaN, Number.POSITIVE_INFINITY, Number.NEGATIVE_INFINITY]],
      ]),
    }
    const echoedNested = (await client.values.echo(nested)) as typeof nested
    assert.equal(echoedNested.big, nested.big)
    assert.deepEqual([...echoedNested.dates].map((d) => d.getTime()), [epoch.getTime()])
    assert.equal((echoedNested.map.get('k') as URL).href, url.href)
    const specials = echoedNested.map.get(1n) as number[]
    assert.ok(Number.isNaN(specials[0]))
    assert.equal(specials[1], Number.POSITIVE_INFINITY)
    assert.equal(specials[2], Number.NEGATIVE_INFINITY)

    const natives = await client.values.natives({
      count: 7n,
      when: epoch,
      tags: new Set(['x']),
      lookup: new Map([['t', epoch]]),
    })
    assert.equal(natives.url.href, 'https://example.com/native?x=1')
    assert.equal(natives.nested.byId.get(7n)?.href, 'https://example.com/nested')

    assert.equal(await client.values.nothing(), undefined)
    assert.equal(await client.values.ping(), undefined)
  })

  it('handles schema-based and inferred procedures', async () => {
    assert.equal(await client.schemas.voidOut(), undefined)
    assert.equal(await client.schemas.undefinedOut(), undefined)
    assert.equal(await client.schemas.optionalOut({ present: false }), undefined)
    assert.equal((await client.schemas.optionalOut({ present: true }))?.id, 'u1')
    assert.equal(await client.schemas.nullableOut({ present: false }), null)
    assert.equal(await client.schemas.nullOut(), null)
    assert.equal(await client.schemas.optionalInput(), 'default')
    assert.equal(await client.schemas.optionalInput({ label: 'hi' }), 'hi')
    assert.deepEqual(await client.schemas.union({ kind: 'metric', value: 3.5 }), {
      kind: 'metric',
      value: 3.5,
    })
    assert.deepEqual(
      await client.schemas.tree({ id: 'root', children: [{ id: 'leaf', children: [] }] }),
      { id: 'root', children: [{ id: 'leaf', children: [] }] },
    )

    const rec = await client.inferred.record({ id: 't9' })
    assert.equal(rec.id, 't9')
    assert.equal(rec.position, 1)
    assert.equal(rec.homepage.href, 'https://example.com/tasks/1')

    const money = await client.inferred.money({ cents: 250, currency: 'EUR' })
    assert.deepEqual(money, { cents: 250, currency: 'EUR' })
    assert.deepEqual(await client.inferred.shape({ kind: 'circle' }), { kind: 'circle', radius: 5 })
    assert.equal(await client.inferred.maybeRecord({ found: false }), undefined)
    assert.equal(await client.inferred.unionOther({ asNumber: true }), 7)
    assert.deepEqual(await client.inferred.unknownOut(), { opaque: true })
    assert.equal(await client.inferred.asyncNothing(), undefined)
  })

  it('supports GET with URL fallback and echoes method and headers', async () => {
    const getClient: RouterClient<AppRouter> = createORPCClient(
      new RPCLink({
        origin: srv.origin,
        url: '/rpc',
        method: () => 'GET',
        headers: () => ({ 'x-custom-test': 'hello-orpc' }),
      }),
    )

    const at = new Date('2025-06-01T00:00:00.000Z')
    const shortRes = await getClient.http.getAllowed({ message: 'short', at })
    assert.equal(shortRes.method, 'GET')
    assert.equal(shortRes.message, 'short')
    assert.equal(shortRes.at?.getTime(), at.getTime())

    // Exceeds default maxUrlLength (2083), so RPCLink falls back to POST.
    const longMessage = 'x'.repeat(2500)
    const longRes = await getClient.http.getAllowed({ message: longMessage })
    assert.equal(longRes.method, 'POST')
    assert.equal(longRes.message, longMessage)

    const inspected = await getClient.http.inspect({ tag: 'probe' })
    assert.equal(inspected.method, 'GET')
    assert.equal(inspected.headers['x-custom-test'], 'hello-orpc')
    assert.equal(inspected.tag, 'probe')

    await assert.rejects(
      () => getClient.http.postOnly({ ok: true }),
      (err: unknown) => err instanceof MalformedResponseError,
    )
  })

  it('returns defined and undefined errors with native types in data', async () => {
    const res = await safe(client.errors.defined({ code: 'NOT_FOUND', id: 'abc' }))
    assert.equal(res.isSuccess, false)
    assert.ok(isDefinedError(res.error))
    assert.equal(res.error.code, 'NOT_FOUND')
    assert.equal(res.error.data.id, 'abc')
    assert.ok(res.error.data.when instanceof Date)
    assert.equal(res.error.data.score, 42n)

    await assert.rejects(
      () => client.errors.undefinedError({ code: 'BAD_REQUEST', message: 'nope' }),
      (err: unknown) => {
        assert.ok(err instanceof ORPCError)
        assert.equal(err.defined, false)
        assert.equal(err.code, 'BAD_REQUEST')
        const data = err.data as { at: Date; count: bigint; url: URL }
        assert.ok(data.at instanceof Date)
        assert.equal(data.count, 99n)
        assert.equal(data.url.href, 'https://example.com/error')
        return true
      },
    )
  })

  it('exercises RetryLinkPlugin, RetryAfterLinkPlugin, and TimeoutLinkPlugin', async () => {
    const retryClient: RouterClient<AppRouter> = createORPCClient(
      new RPCLink({
        origin: srv.origin,
        url: '/rpc',
        plugins: [
          new RetryLinkPlugin({ default: { retry: 3, retryDelay: 5 } }),
          new RetryAfterLinkPlugin({ maxAttempts: 3 }),
        ],
      }),
    )

    const retried = await retryClient.retry.failThenSucceed({ key: 'r1', failCount: 2 })
    assert.deepEqual(retried, { key: 'r1', attempts: 3 })

    // 400 BAD_REQUEST is not retried by default.
    await assert.rejects(
      () => retryClient.retry.failThenSucceed({ key: 'r-400', failCount: 2, code: 'BAD_REQUEST' }),
      (err: unknown) => err instanceof ORPCError && err.code === 'BAD_REQUEST',
    )

    const afterRes = await retryClient.retry.retryAfter({
      key: 'ra-1',
      failCount: 1,
      status: 'TOO_MANY_REQUESTS',
      retryAfter: '0',
    })
    assert.deepEqual(afterRes, { key: 'ra-1', attempts: 2 })

    const rawRetry = (json: object) =>
      fetch(`${srv.origin}/rpc/retry/retryAfter`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ json }),
      })
    const withHeader = await rawRetry({ key: 'ra-raw-1', status: 'SERVICE_UNAVAILABLE', retryAfter: '7' })
    assert.equal(withHeader.status, 503)
    assert.equal(withHeader.headers.get('retry-after'), '7')
    const withoutHeader = await rawRetry({ key: 'ra-raw-2' })
    assert.equal(withoutHeader.status, 429)
    assert.equal(withoutHeader.headers.get('retry-after'), null)

    const timeoutClient: RouterClient<AppRouter> = createORPCClient(
      new RPCLink({
        origin: srv.origin,
        url: '/rpc',
        plugins: [new TimeoutLinkPlugin({ timeout: 50 })],
      }),
    )

    await assert.rejects(
      () => timeoutClient.retry.slow({ delayMs: 500 }),
      (err: unknown) => err instanceof TimeoutError,
    )
    assert.deepEqual(await timeoutClient.retry.slow({ delayMs: 5 }), { waitedMs: 5 })
  })

  it('streams events with metadata, return value, error, resume, cancellation, and live changes', async () => {
    const iter = await client.streams.ticks({ count: 2, retryMs: 250 }, { lastEventId: '5' })
    const items: Array<{ n: number; id?: string; retry?: number }> = []
    let ret: { total: number } | undefined

    while (true) {
      const next = await iter.next()
      if (next.done) {
        ret = next.value
        break
      }
      const meta = getEventMeta(next.value)
      items.push({ n: next.value.n, id: meta?.id, retry: meta?.retry })
    }
    assert.deepEqual(items, [
      { n: 6, id: '6', retry: 250 },
      { n: 7, id: '7', retry: 250 },
    ])
    assert.deepEqual(ret, { total: 2 })

    const errIter = await client.streams.withError({ yieldBeforeError: 1 })
    const first = await errIter.next()
    assert.equal(first.done, false)
    assert.equal(first.value.n, 1)
    await assert.rejects(
      () => errIter.next(),
      (err: unknown) => err instanceof ORPCError && err.code === 'CONFLICT',
    )

    const resumeClient: RouterClient<AppRouter> = createORPCClient(
      new RPCLink({
        origin: srv.origin,
        url: '/rpc',
        plugins: [new RetryLinkPlugin({ default: { retry: 2, retryDelay: 5 } })],
      }),
    )
    const resumedIter = await resumeClient.streams.resumable({
      key: 'res-1',
      total: 4,
      failAfter: 2,
      retryMs: 5,
    })
    const seqs: number[] = []
    let resumeRet: { resumedFrom: string | null; delivered: number } | undefined
    while (true) {
      const step = await resumedIter.next()
      if (step.done) {
        resumeRet = step.value
        break
      }
      seqs.push(step.value.seq)
    }
    assert.deepEqual(seqs, [1, 2, 3, 4])
    assert.deepEqual(resumeRet, { resumedFrom: '2', delivered: 2 })

    // Endless stream increments open-streams and cleans up on cancel.
    const endless = await client.streams.endless({ intervalMs: 25 })
    const firstEndless = await endless.next()
    assert.equal(firstEndless.done, false)
    await waitForOpenStreams(srv.origin, 1)
    await endless.return()
    await waitForOpenStreams(srv.origin, 0)

    // Live changes yields ['*'] immediately, then receives triggered namespaces.
    const liveIter = await client.live.changes()
    const initial = await liveIter.next()
    assert.equal(initial.done, false)
    assert.deepEqual(initial.value, { namespaces: ['*'] })

    const notifyRes = await client.live.notify({ namespaces: ['tasks', 'users'] })
    assert.equal(notifyRes.listeners, 1)
    const triggered = await liveIter.next()
    assert.equal(triggered.done, false)
    assert.deepEqual(triggered.value, { namespaces: ['tasks', 'users'] })

    const bumped = await client.live.bumpCounter({ name: 'visits', delta: 2 })
    assert.deepEqual(bumped, { name: 'visits', value: 2 })
    assert.deepEqual(await client.live.getCounter({ name: 'visits' }), { name: 'visits', value: 2 })
    const counterEvent = await liveIter.next()
    assert.equal(counterEvent.done, false)
    assert.deepEqual(counterEvent.value, { namespaces: ['visits'] })

    await liveIter.return()
    await waitForOpenStreams(srv.origin, 0)
  })

  it('serves all non-oRPC plain routes', async () => {
    const htmlRes = await fetch(`${srv.origin}/plain/html`, { method: 'POST' })
    assert.equal(htmlRes.status, 200)
    assert.match(htmlRes.headers.get('content-type') ?? '', /text\/html/)

    const plainLink = new RPCLink({ origin: srv.origin, url: '/plain' })
    await assert.rejects(
      () => plainLink.call(['bad-gateway'], undefined, { context: {} }),
      (err: unknown) => err instanceof MalformedResponseError,
    )

    const cutIter = (await plainLink.call(['cut-stream'], undefined, {
      context: {},
    })) as AsyncIteratorObject<{ n: number }>
    const cutFirst = await cutIter.next()
    assert.equal(cutFirst.done, false)
    assert.deepEqual(cutFirst.value, { n: 1 })
    await assert.rejects(() => cutIter.next())

    const redirectRes = await fetch(`${srv.origin}/plain/redirect`, { redirect: 'manual' })
    assert.equal(redirectRes.status, 302)
    assert.equal(redirectRes.headers.get('location'), '/plain/html')

    const badGatewayRes = await fetch(`${srv.origin}/plain/bad-gateway`, { method: 'POST' })
    assert.equal(badGatewayRes.status, 502)
    assert.match(badGatewayRes.headers.get('content-type') ?? '', /text\/html/)

    const cutText = await (await fetch(`${srv.origin}/plain/cut-stream`)).text()
    assert.match(cutText, /id: 1/)
    assert.ok(cutText.endsWith('data: {"json":{"n":2}'))

    const eofText = await (await fetch(`${srv.origin}/plain/cut-stream?mode=eof`)).text()
    assert.equal(eofText, 'id: 1\ndata: {"json":{"n":1}}\n\n')

    await assert.rejects(async () =>
      (await fetch(`${srv.origin}/plain/cut-stream?mode=drop`)).text(),
    )

    const untypedRes = await fetch(`${srv.origin}/plain/untyped`)
    assert.equal(untypedRes.headers.get('content-type'), null)
    assert.equal(untypedRes.headers.get('content-length'), null)
    assert.match(await untypedRes.text(), /Captive Portal/)

    // Silent stream sends headers and zero bytes, and releases when aborted.
    const ac = new AbortController()
    const silentRes = await fetch(`${srv.origin}/plain/silent-stream`, { signal: ac.signal })
    assert.equal(silentRes.status, 200)
    assert.match(silentRes.headers.get('content-type') ?? '', /text\/event-stream/)
    await waitForOpenStreams(srv.origin, 1)
    ac.abort()
    await silentRes.body?.cancel().catch(() => {})
    await waitForOpenStreams(srv.origin, 0)
  })
})

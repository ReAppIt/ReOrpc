import { asyncIteratorObject, ORPCError, os, withEventMeta } from '@orpc/server'
import type {
  RequestHeadersHandlerPluginContext,
  ResponseHeadersHandlerPluginContext,
} from '@orpc/server/plugins'
import * as z from 'zod'

import { type ConformanceState, sleep } from './state.ts'

export interface ConformanceContext
  extends RequestHeadersHandlerPluginContext, ResponseHeadersHandlerPluginContext {
  method: string
  state: ConformanceState
}

const base = os.$context<ConformanceContext>()

export interface TaskRecord {
  id: string
  /** @type integer */
  position: number
  weight: number
  done: boolean
  due: Date | null
  note?: string
  maybe?: string | null
  tags: string[]
  extra: Record<string, number>
  status: 'open' | 'closed'
  pair: [string, number]
  homepage: URL
  owner: { id: string; name: string }
}

export class Money {
  /** @type integer */
  cents: number
  currency: string

  constructor(cents: number, currency: string) {
    this.cents = cents
    this.currency = currency
  }
}

export type Shape =
  | { kind: 'circle'; radius: number }
  | { kind: 'square'; side: number }

export interface StreamTick {
  /** @type integer */
  seq: number
  at: Date
}

const Profile = z
  .object({
    id: z.string(),
    name: z.string(),
    role: z.enum(['admin', 'member']),
    createdAt: z.date(),
    score: z.bigint(),
    tags: z.set(z.string()),
    nick: z.string().nullish(),
    rating: z.number(),
    age: z.int(),
    active: z.boolean(),
    weights: z.record(z.string(), z.number()),
    milestones: z.map(z.string(), z.date()),
  })
  .meta({ id: 'Profile' })

type ProfileData = z.infer<typeof Profile>

const TreeNode = z
  .object({
    id: z.string(),
    get children(): z.ZodArray<typeof TreeNode> {
      return z.array(TreeNode)
    },
  })
  .meta({ id: 'TreeNode' })

const UnionItem = z.discriminatedUnion('kind', [
  z.object({ kind: z.literal('text'), body: z.string() }),
  z.object({ kind: z.literal('metric'), value: z.number() }),
])

function sampleProfile(id = 'u1'): ProfileData {
  return {
    id,
    name: 'Ada',
    role: 'admin',
    createdAt: new Date(0),
    score: 9007199254740993n,
    tags: new Set(['alpha', 'beta']),
    nick: undefined,
    rating: 4.5,
    age: 30,
    active: true,
    weights: { a: 1.5, b: 2 },
    milestones: new Map([['launch', new Date(1000)]]),
  }
}

function sampleTask(id = 't1'): TaskRecord {
  return {
    id,
    position: 1,
    weight: 2.5,
    done: false,
    due: new Date(0),
    note: 'first',
    maybe: null,
    tags: ['core'],
    extra: { priority: 1.5 },
    status: 'open',
    pair: ['k', 3],
    homepage: new URL('https://example.com/tasks/1'),
    owner: { id: 'o1', name: 'Sam' },
  }
}

export const router = {
  values: {
    echo: base
      .input(z.any())
      .output(z.any())
      .handler(({ input }) => input),

    natives: base
      .input(
        z.object({
          count: z.bigint(),
          when: z.date(),
          tags: z.set(z.string()),
          lookup: z.map(z.string(), z.date()),
        }),
      )
      .handler(({ input }) => ({
        count: input.count,
        when: input.when,
        tags: input.tags,
        lookup: input.lookup,
        url: new URL('https://example.com/native?x=1'),
        nan: Number.NaN,
        inf: Number.POSITIVE_INFINITY,
        negInf: Number.NEGATIVE_INFINITY,
        nested: {
          dates: new Set([input.when]),
          byId: new Map([[input.count, new URL('https://example.com/nested')]]),
        },
      })),

    nothing: base.handler(() => {}),

    ping: base.output(z.void()).handler(() => {}),
  },

  schemas: {
    voidOut: base.output(z.void()).handler(() => {}),

    undefinedOut: base.output(z.undefined()).handler(() => undefined),

    anyOut: base
      .input(z.any())
      .output(z.any())
      .handler(({ input }) => input),

    optionalOut: base
      .input(z.object({ present: z.boolean() }))
      .output(Profile.optional())
      .handler(({ input }) => (input.present ? sampleProfile() : undefined)),

    nullableOut: base
      .input(z.object({ present: z.boolean() }))
      .output(Profile.nullable())
      .handler(({ input }) => (input.present ? sampleProfile() : null)),

    nullOut: base.output(z.null()).handler(() => null),

    profile: base
      .input(z.object({ id: z.string(), since: z.date().optional() }))
      .output(Profile)
      .handler(({ input }) => sampleProfile(input.id)),

    optionalInput: base
      .input(z.object({ label: z.string() }).optional())
      .output(z.string())
      .handler(({ input }) => input?.label ?? 'default'),

    union: base
      .input(UnionItem)
      .output(UnionItem)
      .handler(({ input }) => input),

    tree: base
      .input(TreeNode)
      .output(TreeNode)
      .handler(({ input }) => input),

    tupleAndRecord: base
      .output(
        z.object({
          pair: z.tuple([z.string(), z.int()]),
          scores: z.record(z.string(), z.number()),
          values: z.array(z.number()),
        }),
      )
      .handler(() => ({
        pair: ['rank', 1] as [string, number],
        scores: { first: 1, second: 2.5 },
        values: [1, 2.5, 3],
      })),
  },

  inferred: {
    record: base
      .input(z.object({ id: z.string().optional() }).optional())
      .handler(({ input }): TaskRecord => sampleTask(input?.id ?? 't1')),

    list: base.handler(async (): Promise<TaskRecord[]> => [sampleTask('t1'), sampleTask('t2')]),

    money: base
      .input(z.object({ cents: z.int(), currency: z.string() }))
      .handler(({ input }) => new Money(input.cents, input.currency)),

    shape: base
      .input(z.object({ kind: z.enum(['circle', 'square']) }))
      .handler(({ input }): Shape =>
        input.kind === 'circle' ? { kind: 'circle', radius: 5 } : { kind: 'square', side: 4 },
      ),

    maybeRecord: base
      .input(z.object({ found: z.boolean() }))
      .handler(({ input }): TaskRecord | undefined => (input.found ? sampleTask() : undefined)),

    unionOther: base
      .input(z.object({ asNumber: z.boolean() }))
      .handler(({ input }): string | number => (input.asNumber ? 7 : 'seven')),

    unknownOut: base.handler((): unknown => ({ opaque: true })),

    asyncNothing: base.handler(async () => {}),
  },

  http: {
    getAllowed: base
      .input(z.object({ message: z.string(), at: z.date().optional() }).optional())
      .handler(({ input, context }) => ({
        method: context.method,
        message: input?.message ?? '',
        at: input?.at ?? null,
      })),

    postOnly: base
      .input(z.object({ ok: z.boolean() }))
      .output(z.object({ ok: z.boolean() }))
      .handler(({ input }) => ({ ok: input.ok })),

    inspect: base
      .input(z.object({ tag: z.string() }).optional())
      .handler(({ input, context }) => {
        const headers: Record<string, string> = {}
        context.reqHeaders?.forEach((value, key) => {
          headers[key.toLowerCase()] = value
        })
        return {
          method: context.method,
          headers,
          tag: input?.tag ?? null,
        }
      }),
  },

  errors: {
    defined: base
      .input(
        z.object({
          code: z.enum(['NOT_FOUND', 'FORBIDDEN', 'CONFLICT', 'OK']),
          id: z.string().optional(),
        }),
      )
      .output(z.object({ ok: z.boolean() }))
      .errors({
        NOT_FOUND: {
          message: 'Item not found',
          data: z.object({ id: z.string(), when: z.date(), score: z.bigint() }),
        },
        FORBIDDEN: {
          message: 'Access denied',
        },
        CONFLICT: {
          data: z.object({ at: z.date(), keys: z.set(z.string()) }),
        },
      })
      .handler(({ input, errors }) => {
        if (input.code === 'NOT_FOUND') {
          throw errors.NOT_FOUND({
            data: { id: input.id ?? 'missing', when: new Date(0), score: 42n },
          })
        }
        if (input.code === 'FORBIDDEN') {
          throw errors.FORBIDDEN()
        }
        if (input.code === 'CONFLICT') {
          throw errors.CONFLICT({
            data: { at: new Date(1000), keys: new Set(['k1', 'k2']) },
          })
        }
        return { ok: true }
      }),

    undefinedError: base
      .input(
        z.object({
          code: z.string().default('INTERNAL_SERVER_ERROR'),
          message: z.string().optional(),
          includeNatives: z.boolean().default(true),
          throwError: z.boolean().default(true),
        }),
      )
      .handler(({ input }) => {
        if (!input.throwError) {
          return { ok: true }
        }
        throw new ORPCError(input.code, {
          message: input.message ?? 'Unexpected failure',
          data: input.includeNatives
            ? { at: new Date(0), count: 99n, url: new URL('https://example.com/error') }
            : undefined,
        })
      }),
  },

  retry: {
    failThenSucceed: base
      .input(
        z.object({
          key: z.string(),
          failCount: z.int().min(0),
          code: z.string().default('INTERNAL_SERVER_ERROR'),
        }),
      )
      .handler(({ input, context }) => {
        const attempt = context.state.nextAttempt(input.key)
        if (attempt <= input.failCount) {
          throw new ORPCError(input.code, {
            message: `Attempt ${attempt} failed`,
            data: { attempt },
          })
        }
        context.state.clearAttempt(input.key)
        return { key: input.key, attempts: attempt }
      }),

    retryAfter: base
      .input(
        z.object({
          key: z.string(),
          failCount: z.int().min(0).default(1),
          status: z
            .enum(['TOO_MANY_REQUESTS', 'SERVICE_UNAVAILABLE', 'INTERNAL_SERVER_ERROR'])
            .default('TOO_MANY_REQUESTS'),
          retryAfter: z.string().optional(),
        }),
      )
      .handler(({ input, context }) => {
        const attempt = context.state.nextAttempt(input.key)
        if (attempt <= input.failCount) {
          if (input.retryAfter !== undefined) {
            context.resHeaders?.set('retry-after', input.retryAfter)
          }
          throw new ORPCError(input.status, {
            message: `Retry later (attempt ${attempt})`,
          })
        }
        context.state.clearAttempt(input.key)
        return { key: input.key, attempts: attempt }
      }),

    slow: base
      .input(z.object({ delayMs: z.int().min(0) }))
      .handler(async ({ input, signal }) => {
        await sleep(input.delayMs, signal)
        return { waitedMs: input.delayMs }
      }),
  },

  streams: {
    ticks: base
      .input(
        z
          .object({
            count: z.int().min(0).default(3),
            delayMs: z.int().min(0).default(0),
            retryMs: z.int().min(0).optional(),
          })
          .optional(),
      )
      .output(
        asyncIteratorObject(
          z.object({ n: z.int(), at: z.date() }),
          z.object({ total: z.int() }),
        ),
      )
      .handler(async function* ({ input, lastEventId, signal, context }) {
        const release = context.state.trackStream()
        const count = input?.count ?? 3
        const delayMs = input?.delayMs ?? 0
        const start = lastEventId !== undefined ? Number(lastEventId) + 1 : 1
        let emitted = 0

        try {
          for (let i = 0; i < count; i++) {
            if (delayMs > 0) {
              await sleep(delayMs, signal)
            }
            const n = start + i
            emitted++
            yield withEventMeta(
              { n, at: new Date(n * 1000) },
              { id: String(n), retry: input?.retryMs },
            )
          }
          return { total: emitted }
        } finally {
          release()
        }
      }),

    withError: base
      .input(
        z
          .object({
            yieldBeforeError: z.int().min(0).default(1),
            code: z.string().default('CONFLICT'),
          })
          .optional(),
      )
      .output(asyncIteratorObject(z.object({ n: z.int() })))
      .handler(async function* ({ input, context }) {
        const release = context.state.trackStream()
        const yieldCount = input?.yieldBeforeError ?? 1
        const code = input?.code ?? 'CONFLICT'

        try {
          for (let i = 1; i <= yieldCount; i++) {
            yield withEventMeta({ n: i }, { id: String(i) })
          }
          throw new ORPCError(code, {
            message: 'Stream failed',
            data: { at: new Date(0) },
          })
        } finally {
          release()
        }
      }),

    resumable: base
      .input(
        z.object({
          key: z.string(),
          total: z.int().min(1).default(4),
          failAfter: z.int().min(0).default(2),
          retryMs: z.int().min(0).default(20),
        }),
      )
      .handler(async function* ({
        input,
        lastEventId,
        context,
      }): AsyncGenerator<StreamTick, { resumedFrom: string | null; delivered: number }> {
        const release = context.state.trackStream()
        const openCount = context.state.nextStreamOpen(input.key)
        const start = lastEventId !== undefined ? Number(lastEventId) + 1 : 1
        let delivered = 0

        try {
          for (let seq = start; seq <= input.total; seq++) {
            yield withEventMeta(
              { seq, at: new Date(seq * 1000) },
              { id: String(seq), retry: input.retryMs },
            )
            delivered++
            if (openCount === 1 && delivered >= input.failAfter && seq < input.total) {
              throw new ORPCError('SERVICE_UNAVAILABLE', {
                message: 'Transient stream disconnect',
              })
            }
          }
          return { resumedFrom: lastEventId ?? null, delivered }
        } finally {
          release()
        }
      }),

    endless: base
      .input(z.object({ intervalMs: z.int().min(1).default(50) }).optional())
      .handler(async function* ({
        input,
        signal,
        context,
      }): AsyncGenerator<{ seq: number }, void> {
        const release = context.state.trackStream()
        const intervalMs = input?.intervalMs ?? 50
        let seq = 0

        try {
          while (!signal?.aborted) {
            seq++
            yield withEventMeta({ seq }, { id: String(seq) })
            await sleep(intervalMs, signal)
          }
        } catch {
          // Aborted by client disconnect or cancellation.
        } finally {
          release()
        }
      }),
  },

  live: {
    changes: base.handler(async function* ({
      signal,
      context,
    }): AsyncGenerator<{ namespaces: string[] }, void> {
      const release = context.state.trackStream()
      const queue: string[][] = []
      let wake: (() => void) | undefined

      const unsubscribe = context.state.subscribeLive((namespaces) => {
        queue.push(namespaces)
        wake?.()
        wake = undefined
      })

      const onAbort = () => {
        wake?.()
        wake = undefined
      }
      signal?.addEventListener('abort', onAbort, { once: true })

      try {
        // Yield once immediately after subscribing to close the fetch/subscribe gap.
        yield { namespaces: ['*'] }

        while (!signal?.aborted) {
          if (queue.length === 0) {
            await new Promise<void>((resolve) => {
              if (signal?.aborted || queue.length > 0) {
                resolve()
                return
              }
              wake = resolve
            })
            if (signal?.aborted) {
              break
            }
          }

          while (queue.length > 0) {
            const namespaces = queue.shift()!
            yield { namespaces }
          }
        }
      } finally {
        signal?.removeEventListener('abort', onAbort)
        unsubscribe()
        release()
      }
    }),

    notify: base
      .input(z.object({ namespaces: z.array(z.string()).min(1) }))
      .output(z.object({ listeners: z.int() }))
      .handler(({ input, context }) => ({
        listeners: context.state.publishLive(input.namespaces),
      })),

    getCounter: base
      .input(z.object({ name: z.string() }))
      .handler(({ input, context }) => ({
        name: input.name,
        value: context.state.getCounter(input.name),
      })),

    bumpCounter: base
      .input(
        z.object({
          name: z.string(),
          delta: z.int().default(1),
          notify: z.boolean().default(true),
        }),
      )
      .handler(({ input, context }) => {
        const value = context.state.bumpCounter(input.name, input.delta)
        if (input.notify) {
          context.state.publishLive([input.name])
        }
        return { name: input.name, value }
      }),
  },
}

export type AppRouter = typeof router

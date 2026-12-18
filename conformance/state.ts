export type LiveListener = (namespaces: string[]) => void

/** Mutable per-server state for retry counters, open streams, and live query broadcasts. */
export class ConformanceState {
  private readonly attempts = new Map<string, number>()
  private readonly streamOpens = new Map<string, number>()
  private readonly counters = new Map<string, number>()
  private readonly liveListeners = new Set<LiveListener>()
  private openStreamCount = 0

  get openStreams(): number {
    return this.openStreamCount
  }

  /** Tracks an open stream and returns an idempotent release function. */
  trackStream(): () => void {
    let released = false
    this.openStreamCount++
    return () => {
      if (!released) {
        released = true
        this.openStreamCount--
      }
    }
  }

  /** Increments and returns the 1-based attempt count for a retry key. */
  nextAttempt(key: string): number {
    const count = (this.attempts.get(key) ?? 0) + 1
    this.attempts.set(key, count)
    return count
  }

  clearAttempt(key: string): void {
    this.attempts.delete(key)
  }

  /** Increments and returns the 1-based open count for a resumable stream key. */
  nextStreamOpen(key: string): number {
    const count = (this.streamOpens.get(key) ?? 0) + 1
    this.streamOpens.set(key, count)
    return count
  }

  getCounter(name: string): number {
    return this.counters.get(name) ?? 0
  }

  bumpCounter(name: string, delta: number): number {
    const next = this.getCounter(name) + delta
    this.counters.set(name, next)
    return next
  }

  subscribeLive(listener: LiveListener): () => void {
    this.liveListeners.add(listener)
    return () => {
      this.liveListeners.delete(listener)
    }
  }

  publishLive(namespaces: string[]): number {
    for (const listener of this.liveListeners) {
      listener(namespaces)
    }
    return this.liveListeners.size
  }
}

/** Resolves after `ms`, or rejects immediately if `signal` aborts. */
export function sleep(ms: number, signal?: AbortSignal): Promise<void> {
  if (ms <= 0) {
    return signal?.aborted ? Promise.reject(signal.reason) : Promise.resolve()
  }

  return new Promise((resolve, reject) => {
    if (signal?.aborted) {
      reject(signal.reason)
      return
    }

    const onAbort = () => {
      clearTimeout(timer)
      reject(signal!.reason)
    }

    const timer = setTimeout(() => {
      signal?.removeEventListener('abort', onAbort)
      resolve()
    }, ms)

    signal?.addEventListener('abort', onAbort, { once: true })
  })
}

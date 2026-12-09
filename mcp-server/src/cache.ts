// 簡單的快取：同一個 Worker isolate 內用記憶體 Map，另外在 Cloudflare 上
// 也寫進 Cache API（同一個機房的其他 isolate 也能共用）。
// 目的主要是避免 TDX 限流（HTTP 429）：時刻表一天才變一次，沒必要一直重抓。

const memory = new Map<string, { expires: number; value: unknown }>();
// 同一個 key 正在載入時，其他呼叫直接等同一個結果，不要重複打 API
const pending = new Map<string, Promise<unknown>>();

function cacheApi(): Cache | null {
  const c = (globalThis as { caches?: { default?: Cache } }).caches;
  return c?.default ?? null;
}

export async function cached<T>(key: string, ttlSeconds: number, load: () => Promise<T>): Promise<T> {
  const running = pending.get(key);
  if (running) return running as Promise<T>;
  const p = cachedInner(key, ttlSeconds, load);
  pending.set(key, p);
  try {
    return await p;
  } finally {
    pending.delete(key);
  }
}

async function cachedInner<T>(key: string, ttlSeconds: number, load: () => Promise<T>): Promise<T> {
  const now = Date.now();
  const hit = memory.get(key);
  if (hit && hit.expires > now) return hit.value as T;

  const store = cacheApi();
  const cacheUrl = `https://ncubus-cache.internal/${encodeURIComponent(key)}`;
  if (store) {
    const res = await store.match(cacheUrl);
    if (res) {
      const value = (await res.json()) as T;
      memory.set(key, { expires: now + ttlSeconds * 1000, value });
      return value;
    }
  }

  const value = await load();
  memory.set(key, { expires: now + ttlSeconds * 1000, value });
  if (memory.size > 500) {
    for (const [k, v] of memory) if (v.expires <= now) memory.delete(k);
  }
  if (store) {
    await store.put(
      cacheUrl,
      new Response(JSON.stringify(value), {
        headers: { "Content-Type": "application/json", "Cache-Control": `max-age=${ttlSeconds}` },
      }),
    );
  }
  return value;
}

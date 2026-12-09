// 台北時間工具。Cloudflare Workers 跑在 UTC，台灣沒有日光節約，直接 +8 小時。

const OFFSET_MS = 8 * 60 * 60 * 1000;

export interface TaipeiNow {
  date: string; // YYYY-MM-DD
  minutes: number; // 今天 00:00 起算的分鐘數
  weekday: number; // 0 = 週日 … 6 = 週六
  iso: string; // 例如 2026-10-30T22:45:00+08:00
}

export function taipeiNow(nowMs: number = Date.now()): TaipeiNow {
  const d = new Date(nowMs + OFFSET_MS);
  const date = d.toISOString().slice(0, 10);
  const hh = d.getUTCHours();
  const mm = d.getUTCMinutes();
  return {
    date,
    minutes: hh * 60 + mm,
    weekday: d.getUTCDay(),
    iso: `${date}T${pad(hh)}:${pad(mm)}:${pad(d.getUTCSeconds())}+08:00`,
  };
}

export function pad(n: number): string {
  return String(n).padStart(2, "0");
}

/** "HH:mm" 或 "HH:mm:ss" → 分鐘數；格式不對回傳 null。 */
export function hhmmToMinutes(text: string | null | undefined): number | null {
  if (!text) return null;
  const m = /^(\d{1,2}):(\d{2})(?::\d{2})?$/.exec(text.trim());
  if (!m) return null;
  const h = Number(m[1]);
  const min = Number(m[2]);
  if (h > 47 || min > 59) return null;
  return h * 60 + min;
}

/** 分鐘數 → "HH:mm"，超過一天或負數會繞回 0–24 小時。 */
export function minutesToHHmm(minutes: number): string {
  const wrapped = ((Math.round(minutes) % 1440) + 1440) % 1440;
  return `${pad(Math.floor(wrapped / 60))}:${pad(wrapped % 60)}`;
}

/** 把一個時間調整到最接近 reference 的那一天（處理跨午夜）。 */
export function normalizedNear(minutes: number, reference: number): number {
  const candidates = [minutes, minutes + 1440, minutes - 1440];
  return candidates.reduce((best, c) => (Math.abs(c - reference) < Math.abs(best - reference) ? c : best));
}

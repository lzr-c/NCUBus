// 捷運：用 TDX 車站時刻表找「下一班」，用站間秒數估算搭乘時間。
import { METRO_LINES, type MetroLineData } from "./data.ts";
import { metroLiveBoard, metroStationTimetable, type Env } from "./tdx.ts";
import { hhmmToMinutes, minutesToHHmm, taipeiNow } from "./time.ts";

export interface StationRef {
  line: MetroLineData;
  index: number;
  id: string;
  name: string;
}

/** 用站代碼（R26）或站名（竹圍、北車、台北車站）找車站；轉乘站可能回傳多條線。 */
export function findStations(query: string): StationRef[] {
  const q = query.trim().replace(/^北車$/, "台北車站").replace(/臺/g, "台");
  const out: StationRef[] = [];
  for (const line of Object.values(METRO_LINES)) {
    line.stations.forEach((s, index) => {
      if (s.id.toUpperCase() === q.toUpperCase() || s.name === q) out.push({ line, index, id: s.id, name: s.name });
    });
  }
  return out;
}

function stationById(id: string): StationRef {
  const r = findStations(id)[0];
  if (!r) throw new Error(`未知捷運站：${id}`);
  return r;
}

/** 終點站名稱在這條線上的位置（找不到回傳 null）。 */
function indexOfName(line: MetroLineData, name: string): number | null {
  const i = line.stations.findIndex((s) => s.name === name);
  return i >= 0 ? i : null;
}

/** 開往 destination 的車，從 boardIndex 上車能不能到 targetIndex。 */
function reaches(line: MetroLineData, boardIndex: number, targetIndex: number, destination: string): boolean {
  const d = indexOfName(line, destination);
  if (d === null) return false;
  return targetIndex > boardIndex ? d >= targetIndex : d <= targetIndex;
}

export function travelMinutes(line: MetroLineData, a: number, b: number): number | null {
  const [lo, hi] = a < b ? [a, b] : [b, a];
  let sec = 0;
  for (let i = lo; i < hi; i++) {
    const s = line.secondsToNext[i];
    if (s == null) return null;
    sec += s;
  }
  return Math.round(sec / 60);
}

/** TDX 的 ServiceTag：淡水信義線分「週六／週日」，板南線只有「假日」。 */
function serviceTagsFor(weekday: number): string[] {
  if (weekday === 0) return ["週日", "假日"];
  if (weekday === 6) return ["週六", "假日"];
  return ["平日"];
}

/** 凌晨 0–3 點的班次算成「前一天的延續」，跨午夜比較才不會出錯。 */
function serviceMinutes(t: string): number | null {
  const m = hhmmToMinutes(t);
  if (m === null) return null;
  return m < 180 ? m + 1440 : m;
}

function nowServiceMinutes(minutes: number): number {
  return minutes < 180 ? minutes + 1440 : minutes;
}

/** 某站今天開往各終點站的所有發車分鐘數（已排序）。 */
async function departuresToday(env: Env, stationId: string): Promise<{ destination: string; minutes: number }[]> {
  const now = taipeiNow();
  const tags = serviceTagsFor(now.weekday);
  const entries = await metroStationTimetable(env, stationId);
  const out: { destination: string; minutes: number }[] = [];
  for (const e of entries) {
    if (!tags.includes(e.serviceTag)) continue;
    for (const t of e.times) {
      const m = serviceMinutes(t);
      if (m !== null) out.push({ destination: e.destination, minutes: m });
    }
  }
  return out.sort((a, b) => a.minutes - b.minutes);
}

/** metro_next_trains 工具：某站接下來每個終點方向的幾班車。 */
export async function nextTrains(env: Env, station: string, limit = 3) {
  const refs = findStations(station);
  if (!refs.length) throw new Error(`找不到捷運站「${station}」（目前支援淡水信義線、板南線）`);
  const now = taipeiNow();
  const nowM = nowServiceMinutes(now.minutes);
  const lines = await Promise.all(
    refs.map(async (ref) => {
      const deps = (await departuresToday(env, ref.id)).filter((d) => d.minutes >= nowM);
      const byDest = new Map<string, number[]>();
      for (const d of deps) {
        const list = byDest.get(d.destination) ?? [];
        if (list.length < limit) list.push(d.minutes);
        byDest.set(d.destination, list);
      }
      let live: { destination: string; estimateMinutes: number }[] = [];
      try {
        live = (await metroLiveBoard(env, [ref.id])).map(({ destination, estimateMinutes }) => ({ destination, estimateMinutes }));
      } catch {
        // 看板失敗不影響時刻表結果
      }
      return {
        line: ref.line.name,
        stationId: ref.id,
        directions: [...byDest].map(([destination, mins]) => ({
          destination,
          next: mins.map((m) => ({ time: minutesToHHmm(m), inMinutes: m - nowM })),
        })),
        liveBoard: live,
      };
    }),
  );
  return {
    asOf: now.iso,
    station: refs[0].name,
    note: "時間來自 TDX 車站時刻表（平日／週六／週日，國定假日可能不準）；liveBoard 只在列車即將進站時才有資料。",
    lines,
  };
}

export interface MetroLeg {
  from: string;
  to: string;
  towards: string;
  departure: string;
  arrival: string;
  waitMinutes: number;
}

/** 最早在 earliest（分鐘）之後從 fromId 出發、能到 toId 的那班車。 */
export async function earliestTrip(env: Env, fromId: string, toId: string, earliest: number): Promise<MetroLeg | null> {
  const a = stationById(fromId);
  const b = stationById(toId);
  if (a.line.id !== b.line.id) throw new Error("目前只支援同一條線上的捷運段");
  const ride = travelMinutes(a.line, a.index, b.index);
  if (ride === null) return null;
  const e = earliest < 180 ? earliest + 1440 : earliest;
  const dep = (await departuresToday(env, a.id)).find((d) => d.minutes >= e && reaches(a.line, a.index, b.index, d.destination));
  if (!dep) return null;
  return {
    from: a.name,
    to: b.name,
    towards: dep.destination,
    departure: minutesToHHmm(dep.minutes),
    arrival: minutesToHHmm(dep.minutes + ride),
    waitMinutes: dep.minutes - e,
  };
}

/** 最晚要在 latestArrival（分鐘）之前抵達 toId、且不早於 notBefore 出發的那班車。 */
export async function latestTrip(env: Env, fromId: string, toId: string, latestArrival: number, notBefore: number): Promise<MetroLeg | null> {
  const a = stationById(fromId);
  const b = stationById(toId);
  if (a.line.id !== b.line.id) throw new Error("目前只支援同一條線上的捷運段");
  const ride = travelMinutes(a.line, a.index, b.index);
  if (ride === null) return null;
  const limit = (latestArrival < 180 ? latestArrival + 1440 : latestArrival) - ride;
  const nb = nowServiceMinutes(notBefore);
  const candidates = (await departuresToday(env, a.id)).filter(
    (d) => d.minutes <= limit && d.minutes >= nb && reaches(a.line, a.index, b.index, d.destination),
  );
  const dep = candidates.at(-1);
  if (!dep) return null;
  return {
    from: a.name,
    to: b.name,
    towards: dep.destination,
    departure: minutesToHHmm(dep.minutes),
    arrival: minutesToHHmm(dep.minutes + ride),
    waitMinutes: 0,
  };
}

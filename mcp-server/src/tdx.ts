// TDX：token（Client Credentials）、台鐵／高鐵 OD 時刻表、捷運車站時刻表與即時看板。
import { cached } from "./cache.ts";

export interface Env {
  TDX_CLIENT_ID: string;
  TDX_CLIENT_SECRET: string;
  ACCESS_TOKEN?: string;
}

const BASE = "https://tdx.transportdata.tw/api/basic/v2";
const TOKEN_URL = "https://tdx.transportdata.tw/auth/realms/TDXConnect/protocol/openid-connect/token";

async function fetchToken(env: Env): Promise<{ token: string }> {
  const res = await fetch(TOKEN_URL, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "client_credentials",
      client_id: env.TDX_CLIENT_ID,
      client_secret: env.TDX_CLIENT_SECRET,
    }),
  });
  if (!res.ok) throw new Error(`TDX 認證失敗 HTTP ${res.status}`);
  const json: any = await res.json();
  return { token: json.access_token };
}

/** token 有效 1 天；快取 20 小時，同時多個請求只申請一次（同 App 的 TDXAuthService）。 */
async function token(env: Env): Promise<string> {
  return (await cached("tdx-token", 20 * 3600, () => fetchToken(env))).token;
}

// TDX 免費方案每秒能打的次數有限，連續請求之間至少隔一小段時間，碰到 429 再等一下重試一次。
let lastCall = 0;
const MIN_GAP_MS = 300;
async function throttle() {
  const wait = lastCall + MIN_GAP_MS - Date.now();
  lastCall = Math.max(Date.now(), lastCall + MIN_GAP_MS);
  if (wait > 0) await new Promise((r) => setTimeout(r, wait));
}

async function tdxGet(env: Env, path: string, retried = false): Promise<any> {
  const t = await token(env);
  await throttle();
  const res = await fetch(`${BASE}${path}`, { headers: { Authorization: `Bearer ${t}`, "Accept-Encoding": "gzip" } });
  if (res.status === 429 && !retried) {
    await new Promise((r) => setTimeout(r, 1500));
    return tdxGet(env, path, true);
  }
  if (res.status === 429) throw new Error("TDX 限流（HTTP 429），請稍後再試");
  if (!res.ok) throw new Error(`TDX HTTP ${res.status}`);
  return res.json();
}

export interface RailTrip {
  trainNo: string;
  label: string; // 例如「高鐵 803」「自強 123」
  departure: string; // HH:mm
  arrival: string; // HH:mm
}

/** 台鐵車種名稱去掉括號註解，例如「自強(3000)」→「自強」 */
function cleanTypeName(name: string): string {
  return name.replace(/[（(][^）)]*[）)]/g, "").trim();
}

export async function railOD(env: Env, system: "tra" | "thsr", fromId: string, toId: string, date: string): Promise<RailTrip[]> {
  const sys = system === "tra" ? "TRA" : "THSR";
  const raw: any[] = await cached(`tdx-od-${sys}-${fromId}-${toId}-${date}`, 3600, () =>
    tdxGet(env, `/Rail/${sys}/DailyTimetable/OD/${fromId}/to/${toId}/${date}?%24format=JSON`),
  );
  return raw
    .map((e) => {
      const info = e.DailyTrainInfo;
      const trainNo: string = info.TrainNo;
      const label =
        system === "thsr"
          ? `高鐵 ${trainNo.replace(/^0+/, "")}`
          : `${cleanTypeName(info.TrainTypeName?.Zh_tw ?? "台鐵")} ${trainNo}`;
      return { trainNo, label, departure: e.OriginStopTime.DepartureTime, arrival: e.DestinationStopTime.ArrivalTime };
    })
    .sort((a, b) => a.departure.localeCompare(b.departure));
}

export interface MetroTimetableEntry {
  destination: string;
  direction: number;
  serviceTag: string; // 平日／週六／週日
  times: string[];
}

export async function metroStationTimetable(env: Env, stationId: string): Promise<MetroTimetableEntry[]> {
  const raw: any[] = await cached(`tdx-metro-tt-${stationId}`, 6 * 3600, () =>
    tdxGet(env, `/Rail/Metro/StationTimeTable/TRTC?%24filter=StationID%20eq%20%27${stationId}%27&%24format=JSON`),
  );
  return raw.map((e) => ({
    destination: e.DestinationStationName?.Zh_tw ?? "",
    direction: e.Direction,
    serviceTag: e.ServiceDay?.ServiceTag ?? "",
    times: (e.Timetables ?? []).map((t: any) => t.DepartureTime),
  }));
}

export interface LiveBoardEntry {
  stationId: string;
  destination: string;
  estimateMinutes: number;
}

/** 即時看板：TDX 只列出「現在有車要進站」的車站，大部分時間每站是空的。 */
export async function metroLiveBoard(env: Env, stationIds: string[]): Promise<LiveBoardEntry[]> {
  const filter = stationIds.map((id) => `StationID%20eq%20%27${id}%27`).join("%20or%20");
  const raw: any[] = await cached(`tdx-metro-lb-${stationIds.join(",")}`, 20, () =>
    tdxGet(env, `/Rail/Metro/LiveBoard/TRTC?%24filter=${filter}&%24format=JSON`),
  );
  return raw.map((e) => ({
    stationId: e.StationID,
    destination: e.DestinationStationName?.Zh_tw ?? "",
    estimateMinutes: e.EstimateTime ?? 0,
  }));
}

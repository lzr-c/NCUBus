// MCP 工具定義與實作。
import { busArrivals, busSchedule } from "./bus.ts";
import { BUS_ROUTES, THSR_STATIONS, TRA_STATIONS } from "./data.ts";
import { nextTrains } from "./metro.ts";
import { PLACES, recommend } from "./recommend.ts";
import { railOD, type Env } from "./tdx.ts";
import { hhmmToMinutes, taipeiNow } from "./time.ts";

export interface ToolDef {
  name: string;
  title: string;
  description: string;
  inputSchema: Record<string, unknown>;
  run: (env: Env, args: any) => Promise<unknown>;
}

const ROUTE_NAMES = Object.keys(BUS_ROUTES);

async function railTimetable(env: Env, args: any) {
  const system: "tra" | "thsr" = args.system ?? "thsr";
  const stations = system === "thsr" ? THSR_STATIONS : TRA_STATIONS;
  const from = stations[args.from];
  const to = stations[args.to];
  if (!from || !to) throw new Error(`車站不支援，可用：${Object.keys(stations).join("、")}`);
  const now = taipeiNow();
  const date = args.date ?? now.date;
  const limit = args.limit ?? 8;
  const trips = await railOD(env, system, from, to, date);
  const upcoming = date === now.date ? trips.filter((t) => (hhmmToMinutes(t.departure) ?? 0) >= now.minutes) : trips;
  return {
    asOf: now.iso,
    system: system === "thsr" ? "高鐵" : "台鐵",
    from: args.from,
    to: args.to,
    date,
    trains: upcoming.slice(0, limit),
    message: upcoming.length ? undefined : date === now.date ? "今日剩餘時間已無班次" : "查無班次資料",
  };
}

export const TOOLS: ToolDef[] = [
  {
    name: "recommend_route",
    title: "推薦轉乘路線",
    description:
      "推薦中央大學往返台北／南港／竹圍／北車／昆陽的公車＋高鐵（或台鐵）＋捷運轉乘方案，只查今天。以公車為主軸，每張卡片 1 班公車配最多 2 班鐵路，竹圍、昆陽會再接捷運段。出發地或目的地其中一個必須是「中央大學」。",
    inputSchema: {
      type: "object",
      properties: {
        from: { type: "string", enum: [...PLACES], description: "出發地" },
        to: { type: "string", enum: [...PLACES], description: "目的地" },
        mode: { type: "string", enum: ["thsr", "tra"], default: "thsr", description: "thsr = 172/173 接高鐵桃園站；tra = 132/133 接中壢台鐵" },
        transfer_buffer_minutes: { type: "integer", minimum: 0, maximum: 30, default: 5, description: "公車與鐵路之間至少留的轉乘時間" },
        max_wait_minutes: { type: "integer", minimum: 10, maximum: 180, default: 60, description: "可接受的轉乘等待上限" },
      },
      required: ["from", "to"],
      additionalProperties: false,
    },
    run: (env, a) =>
      recommend(env, {
        from: a.from,
        to: a.to,
        mode: a.mode,
        transferBufferMinutes: a.transfer_buffer_minutes,
        maxWaitMinutes: a.max_wait_minutes,
      }),
  },
  {
    name: "bus_arrivals",
    title: "公車即時動態",
    description: "查 172、173、172B、132、133 在中央大學校內站牌與轉乘站（高鐵桃園站／中壢）的即時到站狀態，兩個方向都會列出。",
    inputSchema: {
      type: "object",
      properties: {
        routes: { type: "array", items: { type: "string", enum: ROUTE_NAMES }, description: "要查的路線，預設全部" },
      },
      additionalProperties: false,
    },
    run: (_env, a) => busArrivals(a.routes?.length ? a.routes : ROUTE_NAMES),
  },
  {
    name: "bus_schedule",
    title: "公車全日時刻表",
    description: "查某條公車某一天的完整發車時刻；循環路線的方向會改列班距（例如尖峰 5~8 分鐘一班）。",
    inputSchema: {
      type: "object",
      properties: {
        route: { type: "string", enum: ROUTE_NAMES },
        date: { type: "string", pattern: "^\\d{4}-\\d{2}-\\d{2}$", description: "YYYY-MM-DD，預設今天（台北時間）" },
      },
      required: ["route"],
      additionalProperties: false,
    },
    run: (_env, a) => busSchedule(a.route, a.date),
  },
  {
    name: "rail_timetable",
    title: "高鐵／台鐵時刻表",
    description: "查高鐵或台鐵起訖站時刻表；查今天時只列還沒開走的班次。高鐵支援南港、台北、板橋、桃園；台鐵支援中壢、台北、南港。",
    inputSchema: {
      type: "object",
      properties: {
        system: { type: "string", enum: ["thsr", "tra"], default: "thsr" },
        from: { type: "string", description: "出發站名，例如 桃園" },
        to: { type: "string", description: "到達站名，例如 台北" },
        date: { type: "string", pattern: "^\\d{4}-\\d{2}-\\d{2}$", description: "YYYY-MM-DD，預設今天" },
        limit: { type: "integer", minimum: 1, maximum: 40, default: 8 },
      },
      required: ["from", "to"],
      additionalProperties: false,
    },
    run: railTimetable,
  },
  {
    name: "metro_next_trains",
    title: "捷運下一班車",
    description: "查台北捷運某站接下來各方向的班次（淡水信義線、板南線）。可輸入站名（竹圍、北車、台北車站、昆陽）或站代碼（R26、BL21）。",
    inputSchema: {
      type: "object",
      properties: {
        station: { type: "string", description: "站名或站代碼" },
        limit: { type: "integer", minimum: 1, maximum: 10, default: 3, description: "每個方向列幾班" },
      },
      required: ["station"],
      additionalProperties: false,
    },
    run: (env, a) => nextTrains(env, a.station, a.limit ?? 3),
  },
  {
    name: "transit_overview",
    title: "常用站總覽",
    description:
      "一次取得 K 常用站的現況：172/173/132/133 在中大的即時動態、高鐵桃園往台北／南港接下來的班次、捷運竹圍／台北車站／昆陽的下一班車。適合看板定時更新。",
    inputSchema: { type: "object", properties: {}, additionalProperties: false },
    run: async (env) => {
      const settle = async <T>(p: Promise<T>) => {
        try {
          return await p;
        } catch (e) {
          return { error: String((e as Error).message ?? e) };
        }
      };
      const [buses, thsrTaipei, thsrNangang, zhuwei, taipei, kunyang] = await Promise.all([
        settle(busArrivals(["172", "173", "132", "133"])),
        settle(railTimetable(env, { system: "thsr", from: "桃園", to: "台北", limit: 3 })),
        settle(railTimetable(env, { system: "thsr", from: "桃園", to: "南港", limit: 3 })),
        settle(nextTrains(env, "竹圍", 2)),
        settle(nextTrains(env, "台北車站", 2)),
        settle(nextTrains(env, "昆陽", 2)),
      ]);
      return { asOf: taipeiNow().iso, buses, thsr: [thsrTaipei, thsrNangang], metro: [zhuwei, taipei, kunyang] };
    },
  },
];

// 桃園市 ebus GraphQL（不需要金鑰）。查詢字串照抄 App 的 BusService.swift。
import { cached } from "./cache.ts";
import { BUS_ROUTES, CAMPUS_STOPS, returnGoBack, type BusRoute } from "./data.ts";
import { hhmmToMinutes, minutesToHHmm, taipeiNow } from "./time.ts";

const ENDPOINT = "https://ebus.tycg.gov.tw/ebus/graphql";

const ESTIMATE_QUERY = `query QUERY_ESTIMATE_TIMES($routeId: Int!, $lang: String!) {
  route(xno: $routeId, lang: $lang) {
    id departure destination
    estimateTimes { edges { node { id goBack comeTime isSuspended isConstruction isEvent isOperationDay etas { busId etaTime isLast } } } }
    stations { edges { node { id name } } }
  }
}`;

const SCHEDULE_QUERY = `query QUERY_TIME_TABLE($routeId: Int!, $lang: String!, $date: String) {
  dailyTimeTable: dailySchedule(xno: $routeId, date: $date) { ...dailyTimeTableFragment __typename }
  dailySchedule(xno: $routeId, date: $date) { ...headwayFragment __typename }
  route(xno: $routeId, lang: $lang) { isCycled name __typename }
}
fragment dailyTimeTableFragment on DailyScheduleConnection {
  __typename
  ... on DailyTimeTableConnection { edges { node { id goBack scheduleTime __typename } __typename } __typename }
}
fragment headwayFragment on DailyScheduleConnection {
  __typename
  ... on DailyHeadwayConnection { edges { node { id goBack peakType startTime endTime upperLimit lowerLimit __typename } __typename } __typename }
}`;

export interface EstimateNode {
  id: number;
  goBack: number;
  comeTime: string;
  isSuspended: boolean;
  isConstruction: boolean;
  isEvent: boolean;
  isOperationDay: boolean;
  etas: { busId: string; etaTime: number; isLast: boolean }[];
}

export interface RouteEstimate {
  departure: string;
  destination: string;
  nodes: EstimateNode[]; // 照 API 回傳順序（站序）
  stationNames: Map<number, string>;
}

async function graphql(operationName: string, query: string, variables: Record<string, unknown>): Promise<any> {
  const res = await fetch(ENDPOINT, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ operationName, query, variables }),
  });
  if (!res.ok) throw new Error(`ebus HTTP ${res.status}`);
  const json: any = await res.json();
  if (json.errors?.length) throw new Error(`ebus GraphQL: ${json.errors[0].message}`);
  return json.data;
}

export async function fetchEstimate(route: BusRoute): Promise<RouteEstimate> {
  const raw = await cached(`ebus-est-${route.xno}`, 20, () =>
    graphql("QUERY_ESTIMATE_TIMES", ESTIMATE_QUERY, { routeId: route.xno, lang: "zh" }),
  );
  const r = raw.route;
  const stationNames = new Map<number, string>();
  for (const e of r.stations.edges) stationNames.set(e.node.id, e.node.name);
  return {
    departure: r.departure,
    destination: r.destination,
    nodes: r.estimateTimes.edges.map((e: any) => e.node),
    stationNames,
  };
}

export interface DailySchedule {
  departures: { goBack: number; time: string }[];
  headways: { goBack: number; peakType: string; startTime: string; endTime: string; lowerLimit: number; upperLimit: number }[];
}

export async function fetchDailySchedule(route: BusRoute, date: string): Promise<DailySchedule> {
  const raw = await cached(`ebus-sched-${route.xno}-${date}`, 3600, () =>
    graphql("QUERY_TIME_TABLE", SCHEDULE_QUERY, { routeId: route.xno, lang: "zh", date }),
  );
  const departures = (raw.dailyTimeTable?.edges ?? [])
    .filter((e: any) => e.node.scheduleTime)
    .map((e: any) => ({ goBack: e.node.goBack, time: e.node.scheduleTime }));
  const headways = (raw.dailySchedule?.edges ?? [])
    .filter((e: any) => e.node.peakType && e.node.startTime)
    .map((e: any) => ({
      goBack: e.node.goBack,
      peakType: e.node.peakType,
      startTime: e.node.startTime,
      endTime: e.node.endTime,
      lowerLimit: e.node.lowerLimit,
      upperLimit: e.node.upperLimit,
    }));
  return { departures, headways };
}

export function goBackFor(route: BusRoute, outbound: boolean): number {
  return outbound ? route.outboundGoBack : returnGoBack(route);
}

/** 依方向取出這條路線的節點，並找到校內站與轉乘站（App 的 departures(for:outbound:) 前半段）。 */
export function keyNodes(est: RouteEstimate, route: BusRoute, outbound: boolean) {
  const goBack = goBackFor(route, outbound);
  const nodes = est.nodes.filter((n) => n.goBack === goBack);
  const name = (n: EstimateNode) => est.stationNames.get(n.id) ?? "";
  let campus: EstimateNode | undefined;
  for (const stop of CAMPUS_STOPS) {
    campus = nodes.find((n) => name(n) === stop);
    if (campus) break;
  }
  const hub = nodes.find((n) => name(n).includes(route.hub));
  return { goBack, nodes, campus, hub, name };
}

/** 一站目前的狀態文字（對應 App 的 BusStopStatus + ScheduleKind）。 */
export function stopStatus(node: EstimateNode, kind: "fixed" | "loop", nowMinutes: number) {
  if (!node.isOperationDay) return { status: "今日未營運", minutes: null as number | null, clock: null as string | null };
  if (node.etas.length) {
    const eta = Math.min(...node.etas.map((e) => e.etaTime));
    return {
      status: eta <= 0 ? "即將進站" : `${eta} 分鐘`,
      minutes: Math.max(eta, 0),
      clock: minutesToHHmm(nowMinutes + Math.max(eta, 0)),
    };
  }
  const t = hhmmToMinutes(node.comeTime);
  if (t !== null && kind === "fixed") {
    const wait = t - nowMinutes;
    return { status: wait <= 0 ? "即將發車" : `${wait} 分鐘（表定 ${node.comeTime}）`, minutes: Math.max(wait, 0), clock: node.comeTime };
  }
  if (kind === "loop") return { status: "無固定班表", minutes: null, clock: null };
  return { status: node.comeTime ? node.comeTime : "末班已過或無資料", minutes: null, clock: null };
}

/** bus_arrivals 工具：常用路線在校內站、轉乘站的即時狀態。 */
export async function busArrivals(routeNames: string[]) {
  const now = taipeiNow();
  const results = await Promise.all(
    routeNames.map(async (rn) => {
      const route = BUS_ROUTES[rn];
      if (!route) return { route: rn, error: "未知路線" };
      try {
        const est = await fetchEstimate(route);
        const directions = [true, false].map((outbound) => {
          const { campus, hub, name } = keyNodes(est, route, outbound);
          const kind = outbound ? route.outboundKind : route.returnKind;
          const stops = (outbound ? [campus, hub] : [hub, campus])
            .filter((n): n is EstimateNode => !!n)
            .map((n) => ({ stop: name(n), ...stopStatus(n, kind, now.minutes) }));
          return {
            direction: outbound ? `中大 → ${route.hub}` : `${route.hub} → 中大`,
            scheduleKind: kind === "loop" ? "循環路線（無固定班表）" : "固定班表",
            stops,
          };
        });
        return { route: route.name, directions };
      } catch (e) {
        return { route: rn, error: String((e as Error).message ?? e) };
      }
    }),
  );
  return { asOf: now.iso, routes: results };
}

/** bus_schedule 工具：某一天的完整時刻表或班距。 */
export async function busSchedule(routeName: string, date?: string) {
  const route = BUS_ROUTES[routeName];
  if (!route) throw new Error(`未知路線：${routeName}`);
  const day = date ?? taipeiNow().date;
  const s = await fetchDailySchedule(route, day);
  const dir = (outbound: boolean) => {
    const goBack = goBackFor(route, outbound);
    const times = s.departures
      .filter((d) => d.goBack === goBack)
      .map((d) => d.time)
      .sort((a, b) => (hhmmToMinutes(a) ?? 0) - (hhmmToMinutes(b) ?? 0));
    const headways = s.headways
      .filter((h) => h.goBack === goBack)
      .map((h) => ({ period: `${h.peakType} ${h.startTime}-${h.endTime}`, every: `${h.lowerLimit}~${h.upperLimit} 分鐘一班` }));
    return { direction: outbound ? `中大 → ${route.hub}` : `${route.hub} → 中大`, departures: times, headways };
  };
  return { route: route.name, date: day, directions: [dir(true), dir(false)] };
}

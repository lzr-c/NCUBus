// 推薦引擎：移植自 App 的 RecommendationEngine.swift，再加上捷運段。
// 公車班次少、鐵路班次多，所以以公車為主軸：每張卡片 1 班公車（同一組最多 2 班），
// 配上接得上的最多 2 班鐵路；校內出發 = 去程（outbound）。
import { fetchDailySchedule, fetchEstimate, keyNodes, type EstimateNode, type RouteEstimate } from "./bus.ts";
import { BUS_ROUTES, METRO_TARGETS, THSR_STATIONS, TRA_STATIONS, type BusRoute } from "./data.ts";
import { earliestTrip, findStations, latestTrip, travelMinutes, type MetroLeg } from "./metro.ts";
import { railOD, type Env, type RailTrip } from "./tdx.ts";
import { hhmmToMinutes, minutesToHHmm, normalizedNear, taipeiNow } from "./time.ts";

const MAX_OPTIONS = 2;
const MAX_CARDS = 5;

export const PLACES = ["中央大學", "台北", "南港", "竹圍", "北車", "昆陽"] as const;
export type Place = (typeof PLACES)[number];

interface TimePoint {
  text: string;
  minutes: number | null;
}

interface BusDeparture {
  route: BusRoute;
  boardStop: string;
  alightStop: string;
  board: TimePoint;
  alight: TimePoint;
  source: "即時動態" | "時刻表";
}

function timePoints(node: EstimateNode, nowMinutes: number): TimePoint[] {
  if (node.etas.length) {
    return node.etas.slice(0, MAX_OPTIONS).map((eta) => {
      const m = nowMinutes + Math.max(eta.etaTime, 0);
      return { text: eta.etaTime <= 0 ? "即將進站" : minutesToHHmm(m), minutes: m % 1440 };
    });
  }
  if (node.comeTime) return [{ text: node.comeTime, minutes: hhmmToMinutes(node.comeTime) }];
  return [];
}

/** 用「排定時間格式」的站推算平均每站幾分鐘（App 的 estimatedTravelMinutes）。 */
function estimatedTravelMinutes(board: EstimateNode, alight: EstimateNode, nodes: EstimateNode[]): number | null {
  const scheduled = nodes.filter((n) => hhmmToMinutes(n.comeTime) !== null);
  let total = 0;
  let stops = 0;
  for (let i = 0; i + 1 < scheduled.length; i++) {
    const a = hhmmToMinutes(scheduled[i].comeTime)!;
    const b = hhmmToMinutes(scheduled[i + 1].comeTime)!;
    if (b < a) continue;
    total += b - a;
    stops += 1;
  }
  if (!stops) return null;
  const bi = nodes.findIndex((n) => n.id === board.id);
  const ai = nodes.findIndex((n) => n.id === alight.id);
  if (bi < 0 || ai <= bi) return null;
  return Math.round((ai - bi) * (total / stops));
}

async function departuresFor(route: BusRoute, outbound: boolean, date: string, nowMinutes: number): Promise<BusDeparture[]> {
  let est: RouteEstimate;
  try {
    est = await fetchEstimate(route);
  } catch {
    return [];
  }
  const { goBack, nodes, campus, hub, name } = keyNodes(est, route, outbound);
  if (!campus || !hub) return [];
  if (!campus.isOperationDay || !hub.isOperationDay) return []; // 今天沒開就跳過，改看另一條路線

  const boardNode = outbound ? campus : hub;
  const alightNode = outbound ? hub : campus;
  const base = { route, boardStop: name(boardNode), alightStop: name(alightNode) };
  const boards = timePoints(boardNode, nowMinutes);
  const alights = timePoints(alightNode, nowMinutes);

  const out: BusDeparture[] = [];
  boards.forEach((bp, i) => {
    const ap = i < alights.length ? alights[i] : alights.at(-1);
    if (ap && bp.minutes !== null && ap.minutes !== null && ap.minutes >= bp.minutes) {
      out.push({ ...base, board: bp, alight: ap, source: "即時動態" });
      return;
    }
    const travel = bp.minutes !== null ? estimatedTravelMinutes(boardNode, alightNode, nodes) : null;
    if (bp.minutes !== null && travel !== null) {
      const m = bp.minutes + travel;
      out.push({ ...base, board: bp, alight: { text: minutesToHHmm(m), minutes: m }, source: "即時動態" });
    } else {
      out.push({ ...base, board: bp, alight: { text: "", minutes: null }, source: "即時動態" });
    }
  });

  // 用完整時刻表補上今天剩下的班次
  let schedule;
  try {
    schedule = await fetchDailySchedule(route, date);
  } catch {
    return out;
  }
  let travel: number | null = null;
  if (outbound) {
    travel =
      out
        .map((d) => (d.board.minutes !== null && d.alight.minutes !== null && d.alight.minutes >= d.board.minutes ? d.alight.minutes - d.board.minutes : null))
        .find((v) => v !== null) ?? null;
    if (travel === null) return out; // 沒有即時資料可估車程，寧可不補
  }
  const known = out.map((d) => d.board.minutes).filter((m): m is number => m !== null);
  for (const dep of schedule.departures) {
    if (dep.goBack !== goBack) continue;
    const m = hhmmToMinutes(dep.time);
    if (m === null || m < nowMinutes) continue;
    if (known.some((k) => Math.abs(k - m) <= 2)) continue;
    const alight = outbound && travel !== null ? { text: minutesToHHmm(m + travel), minutes: m + travel } : { text: "", minutes: null };
    out.push({ ...base, board: { text: dep.time, minutes: m }, alight, source: "時刻表" });
  }
  return out;
}

interface Settings {
  transferBuffer: number;
  maxWait: number;
}

function pairBusRail(outbound: boolean, buses: BusDeparture[], rails: RailTrip[], s: Settings, earliestRailDeparture: number) {
  // App 原本回程是用「鐵路抵達時間 >= 現在」篩選，會推薦已經開走的車；這裡兩個方向都改用發車時間。
  const upcoming = rails.filter((r) => {
    const m = hhmmToMinutes(r.departure);
    return m === null || m >= earliestRailDeparture;
  });
  const pairs: { bus: BusDeparture; rail: RailTrip }[] = [];
  for (const bus of buses) {
    const ref = outbound ? bus.alight.minutes : bus.board.minutes;
    if (ref === null) continue;
    let matching: { rail: RailTrip; m: number }[];
    if (outbound) {
      const deadline = ref + s.transferBuffer;
      matching = upcoming
        .map((rail) => ({ rail, m: normalizedNear(hhmmToMinutes(rail.departure) ?? -9999, deadline) }))
        .filter((x) => x.m >= deadline && x.m <= deadline + s.maxWait)
        .sort((a, b) => a.m - b.m);
    } else {
      const deadline = ref - s.transferBuffer;
      matching = upcoming
        .map((rail) => ({ rail, m: normalizedNear(hhmmToMinutes(rail.arrival) ?? -9999, deadline) }))
        .filter((x) => x.m <= deadline && x.m >= deadline - s.maxWait)
        .sort((a, b) => b.m - a.m);
    }
    for (const x of matching.slice(0, MAX_OPTIONS)) pairs.push({ bus, rail: x.rail });
  }
  return pairs;
}

/** 並查集：把有配對關係的公車、鐵路合成一組（App 的 groupByConnection）。 */
function groupByConnection(pairs: { bus: BusDeparture; rail: RailTrip }[]) {
  const busKey = (b: BusDeparture) => `bus_${b.route.xno}_${b.board.minutes ?? b.board.text}`;
  const railKey = (r: RailTrip) => `rail_${r.label}_${r.departure}_${r.arrival}`;
  const parent = new Map<string, string>();
  const find = (x: string): string => {
    let c = x;
    while (parent.get(c) !== undefined && parent.get(c) !== c) c = parent.get(c)!;
    parent.set(x, c);
    return c;
  };
  const busBy = new Map<string, BusDeparture>();
  const railBy = new Map<string, RailTrip>();
  const order: string[] = [];
  for (const { bus, rail } of pairs) {
    const bk = busKey(bus);
    const rk = railKey(rail);
    if (!busBy.has(bk)) (busBy.set(bk, bus), parent.set(bk, bk), order.push(bk));
    if (!railBy.has(rk)) (railBy.set(rk, rail), parent.set(rk, rk), order.push(rk));
    const ra = find(bk);
    const rb = find(rk);
    if (ra !== rb) parent.set(ra, rb);
  }
  const groups = new Map<string, { buses: BusDeparture[]; rails: RailTrip[] }>();
  const roots: string[] = [];
  for (const k of order) {
    const r = find(k);
    if (!groups.has(r)) (groups.set(r, { buses: [], rails: [] }), roots.push(r));
    if (busBy.has(k)) groups.get(r)!.buses.push(busBy.get(k)!);
    if (railBy.has(k)) groups.get(r)!.rails.push(railBy.get(k)!);
  }
  return roots.map((r) => groups.get(r)!);
}

export interface RecommendInput {
  from: Place;
  to: Place;
  mode?: "thsr" | "tra";
  transferBufferMinutes?: number;
  maxWaitMinutes?: number;
}

export async function recommend(env: Env, input: RecommendInput) {
  const { from, to } = input;
  const mode = input.mode ?? "thsr";
  const settings: Settings = { transferBuffer: input.transferBufferMinutes ?? 5, maxWait: input.maxWaitMinutes ?? 60 };
  if ((from === "中央大學") === (to === "中央大學")) {
    throw new Error("出發地和目的地必須一個是「中央大學」，另一個是台北、南港、竹圍、北車或昆陽");
  }
  const outbound = from === "中央大學";
  const cityPlace = (outbound ? to : from) as Exclude<Place, "中央大學">;
  const target = cityPlace in METRO_TARGETS ? METRO_TARGETS[cityPlace] : null;
  const railCity = target ? target.railCity : (cityPlace as "台北" | "南港");

  const now = taipeiNow();
  const busRoutes = (mode === "thsr" ? ["172", "173"] : ["132", "133"]).map((r) => BUS_ROUTES[r]);
  const [hubName, stations] = mode === "thsr" ? ["桃園", THSR_STATIONS] : ["中壢", TRA_STATIONS];
  const [railFrom, railTo] = outbound ? [stations[hubName], stations[railCity]] : [stations[railCity], stations[hubName]];

  const [busLists, rails] = await Promise.all([
    Promise.all(busRoutes.map((r) => departuresFor(r, outbound, now.date, now.minutes))),
    railOD(env, mode, railFrom, railTo, now.date), // 鐵路失敗就往外拋，讓呼叫端分辨「查詢失敗」和「沒車」
  ]);
  const buses = busLists
    .flat()
    .sort((a, b) => (a.board.minutes ?? Infinity) - (b.board.minutes ?? Infinity));

  // 從台北端出發還要先搭捷運的話，鐵路至少要晚於「現在＋捷運＋走路」才趕得上
  let earliestRail = now.minutes;
  if (!outbound && target?.metroFrom && target.metroTo) {
    const a = findStations(target.metroTo)[0];
    const b = findStations(target.metroFrom)[0];
    earliestRail += (travelMinutes(a.line, a.index, b.index) ?? 0) + target.walkMinutes;
  }
  const groups = groupByConnection(pairBusRail(outbound, buses, rails, settings, earliestRail))
    .sort((a, b) => (a.buses[0]?.board.minutes ?? Infinity) - (b.buses[0]?.board.minutes ?? Infinity))
    .slice(0, MAX_CARDS);

  const railLabel = mode === "thsr" ? "高鐵" : "台鐵";
  const railStationName = (city: string) => `${railLabel}${city}`;
  const cards = await Promise.all(
    groups.map(async (g) => {
      const busOptions = g.buses.slice(0, MAX_OPTIONS);
      const railOptions = g.rails
        .slice(0, MAX_OPTIONS)
        .sort((a, b) => a.departure.localeCompare(b.departure));
      const railWithMetro = await Promise.all(
        railOptions.map(async (r) => {
          let metro: MetroLeg | null = null;
          if (target?.metroFrom && target.metroTo) {
            try {
              if (outbound) {
                const arr = hhmmToMinutes(r.arrival)!;
                metro = await earliestTrip(env, target.metroFrom, target.metroTo, arr + target.walkMinutes);
              } else {
                const dep = hhmmToMinutes(r.departure)!;
                metro = await latestTrip(env, target.metroTo, target.metroFrom, dep - target.walkMinutes, now.minutes);
              }
            } catch (e) {
              if ((globalThis as any).process?.env?.DEBUG) console.error("metro leg failed:", e);
              metro = null;
            }
          }
          return {
            label: r.label,
            from: railStationName(outbound ? hubName : railCity),
            to: railStationName(outbound ? railCity : hubName),
            departure: r.departure,
            arrival: r.arrival,
            metro,
          };
        }),
      );
      const bus = busOptions.map((b) => ({
        route: b.route.name,
        boardStop: b.boardStop,
        board: b.board.text,
        alightStop: b.alightStop,
        alight: b.alight.text || null,
        source: b.source,
      }));
      return { bus, rail: railWithMetro, summary: summarize(outbound, bus[0], railWithMetro[0], target?.label) };
    }),
  );

  return {
    asOf: now.iso,
    from,
    to,
    mode: railLabel,
    settings: { transferBufferMinutes: settings.transferBuffer, maxWaitMinutes: settings.maxWait },
    note: target?.metroFrom
      ? `捷運段：${railCity} 站走到捷運月台估 ${target.walkMinutes} 分鐘，搭乘時間用站間秒數估算。`
      : undefined,
    cards,
    message: cards.length ? undefined : "目前查無可行的建議路線（可能今天班次已結束，或等待上限太短）",
  };
}

function summarize(outbound: boolean, bus: any, rail: any, metroLabel?: string): string {
  if (!bus || !rail) return "";
  const busPart = `${bus.route} ${bus.board} ${bus.boardStop}${bus.alight ? ` → ${bus.alight} ${bus.alightStop}` : ` → ${bus.alightStop}`}`;
  const railPart = `${rail.label} ${rail.departure}→${rail.arrival}`;
  const m = rail.metro;
  const metroPart = m ? `捷運 ${m.departure} ${m.from}→${m.arrival} ${m.to}` : metroLabel && metroLabel !== "台北車站" ? "捷運班次待確認" : "";
  const parts = outbound ? [busPart, railPart, metroPart] : [metroPart, railPart, busPart];
  return parts.filter(Boolean).join(" ｜ ");
}

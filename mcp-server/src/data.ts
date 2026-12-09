// 靜態資料：從 NCUBus App（BusRoute.swift、RailStation.swift、THSRStation.swift、
// MetroStation.swift、MetroTravelGraph.swift）整理過來。

export type ScheduleKind = "fixed" | "loop";

export interface BusRoute {
  xno: number; // ebus GraphQL 的路線代碼
  name: string; // 路線編號
  hub: string; // 另一端（用來比對站名）
  outboundGoBack: 1 | 2; // 中央大學 → hub 的 goBack 值
  outboundKind: ScheduleKind;
  returnKind: ScheduleKind;
}

export const BUS_ROUTES: Record<string, BusRoute> = {
  "172": { xno: 3221, name: "172", hub: "高鐵桃園站", outboundGoBack: 1, outboundKind: "fixed", returnKind: "fixed" },
  "173": { xno: 1730, name: "173", hub: "高鐵桃園站", outboundGoBack: 1, outboundKind: "fixed", returnKind: "fixed" },
  "172B": { xno: 1722, name: "172B", hub: "高鐵桃園站", outboundGoBack: 2, outboundKind: "loop", returnKind: "fixed" },
  "132": { xno: 3220, name: "132", hub: "中壢", outboundGoBack: 2, outboundKind: "loop", returnKind: "fixed" },
  "133": { xno: 133, name: "133", hub: "中壢", outboundGoBack: 2, outboundKind: "loop", returnKind: "fixed" },
};

export function returnGoBack(route: BusRoute): 1 | 2 {
  return route.outboundGoBack === 1 ? 2 : 1;
}

/** 校內站牌優先順序：先後門，查不到再用警衛室。 */
export const CAMPUS_STOPS = ["中央大學後門", "中央大學警衛室"];

export const TRA_STATIONS: Record<string, string> = { 中壢: "1100", 台北: "1000", 南港: "0980" };
export const THSR_STATIONS: Record<string, string> = { 南港: "0990", 台北: "1000", 板橋: "1010", 桃園: "1020" };

/** 捷運路線：站序（index 0 起）、站名、相鄰兩站行車秒數（TDX S2STravelTime）。 */
export interface MetroLineData {
  id: string;
  name: string;
  stations: { id: string; name: string }[];
  /** secondsToNext[i] = stations[i] → stations[i+1] 的秒數；null = 沒有資料 */
  secondsToNext: (number | null)[];
}

const R_NAMES = [
  "廣慈/奉天宮", "象山", "台北101/世貿", "信義安和", "大安", "大安森林公園", "東門", "中正紀念堂", "台大醫院", "台北車站",
  "中山", "雙連", "民權西路", "圓山", "劍潭", "士林", "芝山", "明德", "石牌", "唭哩岸",
  "奇岩", "北投", "復興崗", "忠義", "關渡", "竹圍", "紅樹林", "淡水",
];
const BL_NAMES = [
  "頂埔", "永寧", "土城", "海山", "亞東醫院", "府中", "板橋", "新埔", "江子翠", "龍山寺",
  "西門", "台北車站", "善導寺", "忠孝新生", "忠孝復興", "忠孝敦化", "國父紀念館", "市政府", "永春", "後山埤",
  "昆陽", "南港", "南港展覽館",
];

export const METRO_LINES: Record<string, MetroLineData> = {
  R: {
    id: "R",
    name: "淡水信義線",
    stations: R_NAMES.map((name, i) => ({ id: `R${pad2(i + 1)}`, name })),
    // R01→R02 沒有資料；其餘來自 App 的 MetroTravelGraph
    secondsToNext: [null, 122, 120, 127, 99, 106, 205, 121, 102, 96, 90, 94, 114, 138, 121, 120, 105, 89, 127, 98, 119, 160, 137, 105, 173, 163, 175],
  },
  BL: {
    id: "BL",
    name: "板南線",
    stations: BL_NAMES.map((name, i) => ({ id: `BL${pad2(i + 1)}`, name })),
    secondsToNext: [208, 121, 132, 168, 130, 95, 135, 105, 221, 145, 162, 91, 121, 130, 93, 99, 105, 112, 105, 132, 133, 112],
  },
};

function pad2(n: number): string {
  return String(n).padStart(2, "0");
}

/** K 常用的捷運目的地，以及從哪個高鐵／台鐵站轉乘、走哪一段捷運。 */
export interface MetroTarget {
  label: string;
  railCity: "台北" | "南港"; // 高鐵／台鐵在哪一站下車
  metroFrom: string | null; // 捷運上車站 ID（null = 不用搭捷運）
  metroTo: string | null; // 捷運目的地站 ID
  walkMinutes: number; // 高鐵／台鐵站走到捷運月台的估計時間
}

export const METRO_TARGETS: Record<string, MetroTarget> = {
  竹圍: { label: "竹圍", railCity: "台北", metroFrom: "R10", metroTo: "R26", walkMinutes: 7 },
  北車: { label: "台北車站", railCity: "台北", metroFrom: null, metroTo: null, walkMinutes: 0 },
  昆陽: { label: "昆陽", railCity: "南港", metroFrom: "BL22", metroTo: "BL21", walkMinutes: 5 },
};

// 用假的公車即時資料測試「去程＋捷運」推薦（晚上公車沒資料時也能測）。TDX 仍打真的 API。
// 用法：NODE_USE_ENV_PROXY=1 node test/mock-recommend.ts [目的地]
import { readFileSync } from "node:fs";
import { handleRpc } from "../src/index.ts";

const secrets = readFileSync(new URL("../../NCUBus/Networking/TDX/TDXSecrets.swift", import.meta.url), "utf8");
const env = {
  TDX_CLIENT_ID: /clientID = "([^"]+)"/.exec(secrets)![1],
  TDX_CLIENT_SECRET: /clientSecret = "([^"]+)"/.exec(secrets)![1],
};

const offset = Date.parse("2026-10-30T16:00:00+08:00") - Date.now();
const realNow = Date.now;
Date.now = () => realNow() + offset;

const realFetch = globalThis.fetch;
globalThis.fetch = (async (input: any, init?: any) => {
  const url = String(input);
  if (!url.includes("ebus.tycg.gov.tw")) return realFetch(input, init);
  const body = JSON.parse(init.body);
  if (body.operationName === "QUERY_TIME_TABLE") {
    const edges = ["17:00", "18:00"].map((t, i) => ({ node: { id: i, goBack: 1, scheduleTime: t } }));
    return new Response(JSON.stringify({ data: { dailyTimeTable: { edges }, dailySchedule: {}, route: {} } }));
  }
  // 假設：後門 5 分鐘後到站、高鐵桃園站 30 分鐘後到（同一班車）
  const node = (id: number, goBack: number, etas: number[]) => ({
    id, goBack, comeTime: "", isSuspended: false, isConstruction: false, isEvent: false, isOperationDay: true,
    etas: etas.map((e) => ({ busId: "X", etaTime: e, isLast: false })),
  });
  const route = {
    id: "1", departure: "中央大學", destination: "高鐵桃園站",
    estimateTimes: { edges: [node(1, 1, [5]), node(2, 1, []), node(3, 1, [30])].map((n) => ({ node: n })) },
    stations: { edges: [{ node: { id: 1, name: "中央大學後門" } }, { node: { id: 2, name: "某站" } }, { node: { id: 3, name: "高鐵桃園站" } }] },
  };
  return new Response(JSON.stringify({ data: { route } }));
}) as typeof fetch;

const to = process.argv[2] ?? "竹圍";
const res: any = await handleRpc(env, { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: "recommend_route", arguments: { from: "中央大學", to } } });
console.log(res.result.content[0].text);

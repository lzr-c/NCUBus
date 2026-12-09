// 本機冒煙測試：直接呼叫 MCP handler（不經過 Cloudflare），金鑰讀 App 的 TDXSecrets.swift。
// 用法：node test/smoke.ts [tool] [jsonArgs]
import { readFileSync } from "node:fs";
import { handleRpc } from "../src/index.ts";

const secrets = readFileSync(new URL("../../NCUBus/Networking/TDX/TDXSecrets.swift", import.meta.url), "utf8");
const env = {
  TDX_CLIENT_ID: /clientID = "([^"]+)"/.exec(secrets)![1],
  TDX_CLIENT_SECRET: /clientSecret = "([^"]+)"/.exec(secrets)![1],
  ACCESS_TOKEN: "local",
};

// FAKE_NOW="2026-10-30T16:00:00+08:00" 可以假裝成別的時間，測試推薦邏輯
if (process.env.FAKE_NOW) {
  const offset = Date.parse(process.env.FAKE_NOW) - Date.now();
  const realNow = Date.now;
  Date.now = () => realNow() + offset;
}

const [tool, args] = process.argv.slice(2);
if (!tool) {
  const init: any = await handleRpc(env, { jsonrpc: "2.0", id: 1, method: "initialize", params: { protocolVersion: "2025-06-18" } });
  console.log("initialize →", init.result.protocolVersion, init.result.serverInfo.name);
  const list: any = await handleRpc(env, { jsonrpc: "2.0", id: 2, method: "tools/list" });
  console.log("tools →", list.result.tools.map((t: any) => t.name).join(", "));
} else {
  const res: any = await handleRpc(env, { jsonrpc: "2.0", id: 3, method: "tools/call", params: { name: tool, arguments: args ? JSON.parse(args) : {} } });
  console.log(res.result.isError ? "ERROR" : "OK");
  console.log(res.result.content[0].text.slice(0, 6000));
}

// NCUBus 交通助理 MCP server（Cloudflare Workers）。
// 傳輸：Streamable HTTP，無狀態，每個 POST 直接回 JSON（不開 SSE）。
// 連線網址：https://<worker>/mcp/<ACCESS_TOKEN>，路徑裡的 token 當作簡單的存取密碼。
import { TOOLS } from "./tools.ts";
import type { Env } from "./tdx.ts";

const SUPPORTED_VERSIONS = ["2025-06-18", "2025-03-26", "2024-11-05"];
const SERVER_INFO = { name: "ncubus-transit", title: "NCUBus 交通助理", version: "0.1.0" };

type JsonRpc = { jsonrpc: "2.0"; id?: string | number | null; method?: string; params?: any };

function rpcResult(id: JsonRpc["id"], result: unknown) {
  return { jsonrpc: "2.0", id, result };
}
function rpcError(id: JsonRpc["id"], code: number, message: string) {
  return { jsonrpc: "2.0", id: id ?? null, error: { code, message } };
}

export async function handleRpc(env: Env, msg: JsonRpc): Promise<object | null> {
  const isNotification = msg.id === undefined || msg.id === null;
  switch (msg.method) {
    case "initialize": {
      const requested = msg.params?.protocolVersion;
      const version = SUPPORTED_VERSIONS.includes(requested) ? requested : SUPPORTED_VERSIONS[0];
      return rpcResult(msg.id, {
        protocolVersion: version,
        capabilities: { tools: { listChanged: false } },
        serverInfo: SERVER_INFO,
        instructions:
          "K（中央大學）的交通助理：查公車 172/173/172B/132/133、高鐵、台鐵、台北捷運。時間一律是台北時間；推薦路線只查今天。",
      });
    }
    case "ping":
      return rpcResult(msg.id, {});
    case "tools/list":
      return rpcResult(msg.id, {
        tools: TOOLS.map(({ name, title, description, inputSchema }) => ({
          name,
          title,
          description,
          inputSchema,
          annotations: { readOnlyHint: true, openWorldHint: true },
        })),
      });
    case "tools/call": {
      const tool = TOOLS.find((t) => t.name === msg.params?.name);
      if (!tool) return rpcError(msg.id, -32602, `Unknown tool: ${msg.params?.name}`);
      try {
        const data = await tool.run(env, msg.params?.arguments ?? {});
        return rpcResult(msg.id, {
          content: [{ type: "text", text: JSON.stringify(data, null, 1) }],
          structuredContent: data,
        });
      } catch (e) {
        return rpcResult(msg.id, {
          content: [{ type: "text", text: `查詢失敗：${(e as Error).message ?? e}` }],
          isError: true,
        });
      }
    }
    default:
      if (isNotification) return null; // notifications/initialized 等
      return rpcError(msg.id, -32601, `Method not found: ${msg.method}`);
  }
}

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname === "/") return new Response("NCUBus transit MCP server", { status: 200 });

    const expected = env.ACCESS_TOKEN ? `/mcp/${env.ACCESS_TOKEN}` : null;
    if (!expected || url.pathname !== expected) return new Response("Not found", { status: 404 });

    if (request.method === "GET" || request.method === "DELETE") return new Response(null, { status: 405, headers: { Allow: "POST" } });
    if (request.method !== "POST") return new Response(null, { status: 405 });

    let body: JsonRpc | JsonRpc[];
    try {
      body = await request.json();
    } catch {
      return json(rpcError(null, -32700, "Parse error"), 400);
    }
    if (Array.isArray(body)) {
      const out = (await Promise.all(body.map((m) => handleRpc(env, m)))).filter(Boolean);
      return out.length ? json(out) : new Response(null, { status: 202 });
    }
    const out = await handleRpc(env, body);
    return out ? json(out) : new Response(null, { status: 202 });
  },
};

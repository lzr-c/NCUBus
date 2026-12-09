# NCUBus 交通助理 MCP server

把 NCUBus App 的資料查詢與推薦邏輯搬到 Cloudflare Workers，做成 claude.ai 的自訂連接器。
連上之後，Claude 對話和「交通助理」頁面都能直接查公車、高鐵、台鐵、捷運。

## 提供的工具

| 工具 | 用途 |
| --- | --- |
| `recommend_route` | 中央大學 ↔ 台北／南港／竹圍／北車／昆陽 的公車＋高鐵（或台鐵）＋捷運推薦，只查今天 |
| `bus_arrivals` | 172、173、172B、132、133 在校內站與轉乘站的即時動態 |
| `bus_schedule` | 公車某一天的完整時刻表或班距 |
| `rail_timetable` | 高鐵（南港、台北、板橋、桃園）／台鐵（中壢、台北、南港）起訖站時刻表 |
| `metro_next_trains` | 捷運某站各方向的下一班車（淡水信義線、板南線） |
| `transit_overview` | 常用站一次看完，給看板定時更新用 |

## 部署（第一次，約 10 分鐘）

需要：免費的 Cloudflare 帳號、Mac 上的 Node.js。以下指令都在這個資料夾（`NCUBus/mcp-server`）裡執行。

```bash
npm install
npx wrangler login            # 會開瀏覽器登入 Cloudflare

# 設定機密（每個指令會要你貼上值，不會出現在程式碼裡）
npx wrangler secret put TDX_CLIENT_ID       # 貼 TDXSecrets.swift 裡的 clientID
npx wrangler secret put TDX_CLIENT_SECRET   # 貼 clientSecret
openssl rand -hex 16                        # 產生一組隨機字串，記下來
npx wrangler secret put ACCESS_TOKEN        # 貼上剛剛那組隨機字串

npx wrangler deploy
```

部署完會顯示網址，例如 `https://ncubus-mcp.<你的帳號>.workers.dev`。
連接器網址就是：

```
https://ncubus-mcp.<你的帳號>.workers.dev/mcp/<ACCESS_TOKEN>
```

`ACCESS_TOKEN` 等於這個連接器的密碼，網址不要公開分享；網址不對會回 404。

## 部署後先測一下

```bash
URL="https://ncubus-mcp.<你的帳號>.workers.dev/mcp/<ACCESS_TOKEN>"
curl -s -X POST "$URL" -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"bus_arrivals","arguments":{"routes":["172"]}}}'
curl -s -X POST "$URL" -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"metro_next_trains","arguments":{"station":"竹圍"}}}'
```

兩個都有資料，代表 Cloudflare 連得到 ebus 跟 TDX。如果 `bus_arrivals` 回 `fetch failed` 或 HTTP 403，可能是桃園 ebus 擋了國外機房的 IP，再跟 Claude 說，改用其他方式轉接。

## 加到 claude.ai

在 claude.ai 的連接器設定裡新增自訂連接器（custom connector），名稱建議取「NCUBus 交通助理」，網址貼上面那串連接器網址。
加好之後回到 Claude 說一聲，就可以開始做交通助理頁面。

## 本機測試（不用部署）

```bash
npm run smoke                                          # 列出工具
npm run smoke -- bus_schedule '{"route":"132"}'        # 呼叫單一工具
FAKE_NOW="2026-10-30T16:00:00+08:00" npm run smoke -- recommend_route '{"from":"竹圍","to":"中央大學"}'
NODE_USE_ENV_PROXY=1 node test/mock-recommend.ts 竹圍  # 用假的公車即時資料測去程＋捷運
```

本機測試會直接讀 App 的 `TDXSecrets.swift`。

## 跟 App 不一樣的地方

- 回程推薦改用「鐵路發車時間 ≥ 現在」篩選。App 用的是抵達時間，可能推薦已經開走的車。
- 捷運直接用 TDX 的「廣慈/奉天宮」資料，沒有用手抄的「往象山」舊班表。
- TDX 車站時刻表的 ServiceTag：淡水信義線是平日／週六／週日，板南線是平日／假日，兩種都支援。
- 竹圍、昆陽多一段捷運：台北車站走到捷運估 7 分鐘、南港估 5 分鐘，搭乘時間用站間秒數估算。
- 國定假日仍會用平日班表（TDX 時刻表沒有假日旗標）。

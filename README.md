# NCUBus

中央大學往返台北的交通查詢 iOS App。整合桃園公車、高鐵、台鐵與台北捷運的時刻與即時資料，推薦可以接得上的轉乘路線；同一套查詢與推薦邏輯也包成 MCP server，讓 LLM 可以透過工具呼叫查詢即時交通資訊。

> 個人專案，2026 年 9 月～10 月開發。

## 功能

### 轉乘推薦
- 中央大學 ↔ 台北／南港，路線為「公車＋高鐵」或「公車＋台鐵」
- 公車班次少、鐵路班次多，因此以公車為主軸：每班公車配對一小時內接得上的最多 2 個鐵路班次，合併成一張卡片
- 高鐵模式優先走 172 接駁高鐵桃園站（當天沒開則改看 173）；台鐵模式優先走 132 接駁中壢（當天沒開則改看 133）
- 轉乘緩衝時間（預設 5 分鐘）與最長等待時間（預設 60 分鐘）可以在設定頁調整

### 公車
- 172、173、172B、132、133 在校內站與轉乘站的即時到站動態
- 當日時刻表或班距；區分「今日未營運」「末班已駛離」「無固定班表」等狀態

### 高鐵／台鐵
- 起訖站時刻表查詢（資料來源：TDX）

### 台北捷運
- 以 TDX 站對站行車時間建立路網圖（含同站轉乘邊），用 **Dijkstra** 演算法規劃最短路徑
- 結合各站下一班車資料，估計實際抵達時間
- 常用車站可加入最愛

## 技術重點

| 項目 | 說明 |
|---|---|
| UI | SwiftUI |
| 資料串接 | 交通部 TDX API（OAuth 2.0 Client Credentials 取得 token，自動快取與更新）、桃園市公車動態 API（GraphQL） |
| 可測試性 | 各資料服務以 protocol 抽象，推薦引擎透過依賴注入取得資料來源與「現在時間」，測試可用假資料與固定時間重現結果 |
| 單元測試 | XCTest，31 個測試：推薦引擎、捷運路線規劃、TDX 認證、班表種類判斷、時間格式等 |
| MCP server | TypeScript，部署在 Cloudflare Workers，提供 6 個工具（見下方） |

## 專案結構

```
NCUBus/
├── NCUBus/
│   ├── Views/            SwiftUI 畫面（推薦、公車、高鐵、台鐵、捷運、設定）
│   ├── Networking/       TDX 認證、公車／台鐵／高鐵／捷運資料服務、推薦引擎
│   ├── Models/           路線、班表、捷運路網與路線規劃
│   └── Utilities/        時間處理、捷運班距估算
├── NCUBusTests/          XCTest 單元測試
└── mcp-server/           MCP server（TypeScript／Cloudflare Workers）
```

## MCP server：交通助理

`mcp-server/` 把 App 的資料查詢與推薦邏輯移植到 Cloudflare Workers，做成 MCP（Model Context Protocol）server，可以加到 Claude 等 LLM 應用當作自訂連接器。

| 工具 | 用途 |
|---|---|
| `recommend_route` | 中央大學 ↔ 台北／南港／竹圍／台北車站／昆陽的公車＋鐵路（＋捷運）推薦 |
| `bus_arrivals` | 公車即時動態 |
| `bus_schedule` | 公車某一天的時刻表或班距 |
| `rail_timetable` | 高鐵／台鐵起訖站時刻表 |
| `metro_next_trains` | 捷運某站各方向的下一班車 |
| `transit_overview` | 常用站一次看完，給看板定時更新用 |

部署與測試方式見 [`mcp-server/README.md`](mcp-server/README.md)。

## 執行方式

需求：Xcode（專案設定 iOS 26.5）、[TDX](https://tdx.transportdata.tw/) 帳號

1. 到 TDX 申請帳號，取得 Client ID 與 Client Secret
2. 複製 `NCUBus/Networking/TDX/TDXSecrets.swift.example` 為 `TDXSecrets.swift`，填入金鑰（此檔已列入 `.gitignore`，不會被提交）
3. 用 Xcode 開啟 `NCUBus.xcodeproj`，選擇模擬器或實機執行
4. 執行測試：Xcode 中按 `⌘U`

## 已知限制

- 公車即時 API 沒有日期參數，推薦功能只支援查詢「今天」
- 國定假日仍套用平日班表（TDX 時刻表沒有假日旗標）
- 部分捷運班表為靜態資料，捷運調整班距時需要手動更新

## 資料來源

- [交通部 TDX 運輸資料流通服務](https://tdx.transportdata.tw/)：高鐵、台鐵、台北捷運
- 桃園市公車動態資訊系統：公車即時動態與時刻表
- [台北捷運時刻表（ericyu.org）](https://ericyu.org/TaipeiMetroTime/)：部分捷運靜態班表

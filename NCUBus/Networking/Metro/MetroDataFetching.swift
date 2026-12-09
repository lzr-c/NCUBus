import Foundation

/// 跟 BusDataFetching 一樣的道理：畫面只認識這個抽象介面，
/// 不知道實際上是打 TDX 真的 API，還是 Preview 用的假資料版本。
protocol MetroDataFetching {
    /// stationIDs 給 nil（或空陣列）代表查整個系統的看板；
    /// 只關心某幾站的話帶進站點清單，實作端可以用 $filter 只跟 TDX 要這幾站的
    /// 資料，不用每次都抓、解碼全系統的看板（跟 fetchStationTimetable 用
    /// $filter 縮小範圍是同樣的道理）。
    func fetchLiveBoard(operatorCode: String, stationIDs: [String]?) async throws -> [MetroLiveBoardEntry]
}

extension MetroDataFetching {
    /// 沒特別指定車站時的預設呼叫方式，保留舊的呼叫端不用全部跟著改。
    func fetchLiveBoard(operatorCode: String) async throws -> [MetroLiveBoardEntry] {
        try await fetchLiveBoard(operatorCode: operatorCode, stationIDs: nil)
    }
}

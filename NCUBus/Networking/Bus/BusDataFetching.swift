import Foundation

/// 「抓公車資料」這件事的抽象介面。
///
/// ContentView 只認識這個 protocol，不認識 BusService 這個具體類別。
/// 好處是：
/// 1. 之後如果想換資料來源（例如改接 TDX 官方 API 當備援），
///    只要再寫一個新的 class 遵守這個 protocol，ContentView 完全不用改。
/// 2. 可以另外寫一個「假資料」版本（見 PreviewBusService.swift），
///    用來做 SwiftUI Preview 或未來寫測試，不用每次都真的打網路。
protocol BusDataFetching {
    func fetchEstimateTimes(for route: BusRoute) async throws -> RouteInfo

    /// 查這條路線「某一天」完整的班次資訊（時刻表，或循環路線的班距說明）。
    /// date 格式是 "yyyy-MM-dd"；ebus 這支 API 支援查未來日期，不像即時動態只能查「現在」。
    func fetchDailySchedule(for route: BusRoute, date: String) async throws -> DailyBusSchedule
}

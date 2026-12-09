import Foundation

/// 跟 TRADataFetching 一樣的道理：畫面只認識這個抽象介面，
/// 不知道實際上是打 TDX 真的 API，還是 Preview 用的假資料版本。
protocol THSRDataFetching {
    func fetchTimetable(from origin: THSRStation, to destination: THSRStation, date: String) async throws -> [THSRTimetableEntry]
}

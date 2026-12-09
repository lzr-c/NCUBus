import Foundation

/// 跟 BusDataFetching 一樣的道理：畫面（未來的 TrainScheduleView）
/// 只認識這個抽象介面，不知道實際上是打 TDX 真的 API，
/// 還是 Preview 用的假資料版本。
protocol TRADataFetching {
    func fetchTimetable(from origin: RailStation, to destination: RailStation, date: String) async throws -> [TRATimetableEntry]
}

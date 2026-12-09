import Foundation

/// 跟 MetroDataFetching 分開一個 protocol，是因為「查即時看板」跟「查時刻表」
/// 是兩件不同的事，呼叫端不一定兩個都需要——例如 MetroTripEstimator
/// 只在乎即時看板，不需要知道時刻表這件事存在。
protocol MetroTimetableFetching {
    func fetchStationTimetable(stationID: String, operatorCode: String) async throws -> [MetroStationTimetableEntry]
}

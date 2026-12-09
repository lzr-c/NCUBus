import Foundation

/// 給 SwiftUI Preview 用的高鐵假資料版本，不用真的打網路、也不用 TDX 帳密。
final class PreviewTHSRService: THSRDataFetching {
    func fetchTimetable(from origin: THSRStation, to destination: THSRStation, date: String) async throws -> [THSRTimetableEntry] {
        let json = """
        [
          {
            "DailyTrainInfo": { "TrainNo": "0502" },
            "OriginStopTime": { "ArrivalTime": "06:47", "DepartureTime": "06:49" },
            "DestinationStopTime": { "ArrivalTime": "07:09", "DepartureTime": "07:12" }
          },
          {
            "DailyTrainInfo": { "TrainNo": "0300" },
            "OriginStopTime": { "ArrivalTime": "07:10", "DepartureTime": "07:12" },
            "DestinationStopTime": { "ArrivalTime": "07:32", "DepartureTime": "07:35" }
          }
        ]
        """
        return try JSONDecoder().decode([THSRTimetableEntry].self, from: Data(json.utf8))
    }
}

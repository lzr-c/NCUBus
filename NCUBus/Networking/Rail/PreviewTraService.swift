import Foundation

/// 給 SwiftUI Preview 用的台鐵假資料版本，不用真的打網路、也不用 TDX 帳密。
final class PreviewTRAService: TRADataFetching {
    func fetchTimetable(from origin: RailStation, to destination: RailStation, date: String) async throws -> [TRATimetableEntry] {
        let json = """
        [
          {
            "DailyTrainInfo": { "TrainNo": "123", "TrainTypeName": { "Zh_tw": "自強" } },
            "OriginStopTime": { "ArrivalTime": "08:05", "DepartureTime": "08:10" },
            "DestinationStopTime": { "ArrivalTime": "09:02", "DepartureTime": "09:05" }
          },
          {
            "DailyTrainInfo": { "TrainNo": "456", "TrainTypeName": { "Zh_tw": "區間快" } },
            "OriginStopTime": { "ArrivalTime": "08:20", "DepartureTime": "08:25" },
            "DestinationStopTime": { "ArrivalTime": "09:30", "DepartureTime": "09:33" }
          }
        ]
        """
        return try JSONDecoder().decode([TRATimetableEntry].self, from: Data(json.utf8))
    }
}

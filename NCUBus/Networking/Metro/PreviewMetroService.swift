import Foundation

/// 給 SwiftUI Preview 用的假資料版本，不用真的打網路。
final class PreviewMetroService: MetroDataFetching {
    func fetchLiveBoard(operatorCode: String, stationIDs: [String]?) async throws -> [MetroLiveBoardEntry] {
        let json = """
        [
            {"StationID":"BL12","TripHeadSign":"往南港展覽館","DestinationStationName":{"Zh_tw":"南港展覽館"},"EstimateTime":90,"ServiceStatus":0},
            {"StationID":"BL12","TripHeadSign":"往頂埔","DestinationStationName":{"Zh_tw":"頂埔"},"EstimateTime":210,"ServiceStatus":0}
        ]
        """
        return try JSONDecoder().decode([MetroLiveBoardEntry].self, from: Data(json.utf8))
    }
}

extension PreviewMetroService: MetroTimetableFetching {
    func fetchStationTimetable(stationID: String, operatorCode: String) async throws -> [MetroStationTimetableEntry] {
        let json = """
        [
            {"RouteID":"BL-1","LineID":"BL","StationID":"BL12","Direction":1,
             "DestinationStationName":{"Zh_tw":"頂埔（預覽假資料）"},
             "Timetables":[{"Sequence":1,"DepartureTime":"06:00"},{"Sequence":2,"DepartureTime":"06:08"}],
             "ServiceDay":{"ServiceTag":"平日","Saturday":false,"Sunday":false}},
            {"RouteID":"BL-1","LineID":"BL","StationID":"BL12","Direction":0,
             "DestinationStationName":{"Zh_tw":"南港展覽館（預覽假資料）"},
             "Timetables":[{"Sequence":1,"DepartureTime":"06:02"},{"Sequence":2,"DepartureTime":"06:10"}],
             "ServiceDay":{"ServiceTag":"平日","Saturday":false,"Sunday":false}}
        ]
        """
        return try JSONDecoder().decode([MetroStationTimetableEntry].self, from: Data(json.utf8))
    }
}

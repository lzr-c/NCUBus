import Foundation

/// 對應 TDX「/Rail/Metro/StationTimeTable/{OperatorCode}」回傳陣列裡的每一筆資料：
/// 某個車站、某個方向、某一種服務日（平日／假日），一整天所有班次的發車時間。
///
/// 跟台鐵/高鐵的 DailyTimetable 不一樣的地方：這裡的時刻表不是查「某一天」，
/// 而是查「平日班表」或「假日班表」（用 ServiceDay 分辨），
/// 因為捷運的班表本來就是照星期幾決定，不是每天都不一樣。
struct MetroStationTimetableEntry: Decodable {
    let routeID: String
    let lineID: String
    let stationID: String
    let direction: Int
    let destinationStationName: LocalizedName
    let timetables: [MetroTimetableSlot]
    let serviceDay: MetroServiceDay

    enum CodingKeys: String, CodingKey {
        case routeID = "RouteID"
        case lineID = "LineID"
        case stationID = "StationID"
        case direction = "Direction"
        case destinationStationName = "DestinationStationName"
        case timetables = "Timetables"
        case serviceDay = "ServiceDay"
    }
}

struct MetroTimetableSlot: Decodable {
    let sequence: Int
    let departureTime: String

    enum CodingKeys: String, CodingKey {
        case sequence = "Sequence"
        case departureTime = "DepartureTime"
    }
}

/// 這筆時刻表適用哪幾天。TDX 目前只分「平日」（週一～五）跟「假日」
/// （週六日＋國定假日），沒有細到某個特定日期，所以畫面上只需要讓使用者選
/// 「平日／假日」，不需要真的選日期、也不用管今天是不是國定假日的行事曆資料。
struct MetroServiceDay: Decodable {
    let serviceTag: String
    let saturday: Bool
    let sunday: Bool

    enum CodingKeys: String, CodingKey {
        case serviceTag = "ServiceTag"
        case saturday = "Saturday"
        case sunday = "Sunday"
    }

    /// 平日班表 Saturday/Sunday 都是 false；假日班表兩個都是 true。
    /// 只需要看其中一個欄位就能分辨，不需要把七天都解析出來。
    var isWeekend: Bool { saturday || sunday }
}

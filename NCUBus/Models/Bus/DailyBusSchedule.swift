import Foundation

/// 一條路線「某一天」完整的發車資訊——跟 EstimateTimeNode（即時動態，只知道
/// 「下一班」）不一樣，這裡是 ebus 網站「時刻表」彈出視窗背後那支 API
/// （dailySchedule）回傳的完整資料，一次就能拿到當天全部的班次。
///
/// 有固定時刻表的路線（172、173）會有 departureTimes；
/// 沒有固定時刻表、只公告「大概多久一班」的循環路線（172B、132、133 的循環方向）
/// 改用 headwayRanges 描述——兩者是互斥的，一條路線某個查詢日只會有其中一種。
struct DailyBusSchedule {
    /// 固定時刻表路線的一個班次：往哪個方向（goBack）、幾點發車。
    struct DepartureTime {
        let goBack: Int
        let time: String
    }

    /// 循環路線的一段班距資訊：例如「尖峰 07:00-09:00，5~8 分鐘一班」。
    struct HeadwayRange: Identifiable {
        let goBack: Int
        let peakType: String
        let startTime: String
        let endTime: String
        let lowerLimitMinutes: Int
        let upperLimitMinutes: Int

        var id: String { "\(goBack)_\(peakType)_\(startTime)_\(endTime)" }
    }

    let departureTimes: [DepartureTime]
    let headwayRanges: [HeadwayRange]

    /// 依方向（goBack）分組、由早到晚排序——畫面上通常會分「去程」「返程」兩欄呈現。
    func departureTimes(goBack: Int) -> [String] {
        departureTimes
            .filter { $0.goBack == goBack }
            .sorted { (ClockTime.minutes(from: $0.time) ?? 0) < (ClockTime.minutes(from: $1.time) ?? 0) }
            .map(\.time)
    }

    func headwayRanges(goBack: Int) -> [HeadwayRange] {
        headwayRanges.filter { $0.goBack == goBack }
    }
}

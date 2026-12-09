import Foundation

/// 把「捷運車站時刻表」換算成「現在之後、依方向由近到遠的到站秒數推估」。
///
/// 即時看板（MetroLiveBoard）偶爾會查無資料，或是資料源本身暫時異常
/// （例如 EstimateTime 不正常地全部回傳 0），這時候退而求其次，
/// 用車站的固定時刻表（平日／假日班表）推算「大概還要等多久」，
/// 雖然會有一點誤差（沒有考慮誤點、臨時調度），但作為備援資訊已經足夠。
///
/// 抽成獨立檔案是因為 MetroTripEstimator（站到站規劃）跟 MetroView（單站看板）
/// 都需要「時刻表 → 還要等幾秒」這個換算邏輯，不應該各寫一份。
enum MetroTimetableEstimator {
    /// 時刻表上「凌晨很早的時間」該怎麼解讀，跟現在幾點有關：
    /// 如果現在是晚上（例如 23:50），凌晨 00:15 這種時間代表的是「今晚跨過午夜之後
    /// 的末班車」，應該排在所有今天的班次之後、當作 24:15 來算還要等多久；
    /// 但如果現在本來就已經是凌晨（例如現在是 00:05），那凌晨 00:15 就只是
    /// 「等一下、10 分鐘後」的正常班次，不能硬加一天。
    ///
    /// 用「凌晨兩點」當分界：捷運末班車幾乎不會晚於凌晨兩點收班，頭班車也幾乎
    /// 不會早於凌晨兩點發車，兩點以前的時間點不會同時是「今晚的末班」又是
    /// 「現在正要搭的頭班」，用這個分界可以簡單分辨兩種情況。
    private static let postMidnightCutoffMinutes = 2 * 60

    struct Estimate: Identifiable {
        let destinationStationName: String
        let direction: Int
        let secondsUntilDeparture: Int

        var id: String { "\(destinationStationName)_\(direction)_\(secondsUntilDeparture)" }
    }

    /// 即時看板查無資料時，時刻表能不能告訴我們「為什麼」查無資料。
    enum ServiceStatus {
        /// 今天（這個服務日）根本沒有查到任何時刻表資料——可能是 TDX 這一站
        /// 這個方向本來就沒有發布資料（例如竹圍站南下），不是收班了。
        case noScheduleData
        /// 今天有時刻表資料，但全部都已經是「現在之前」的班次——末班車真的已經開走了。
        case lastTrainDeparted
        /// 今天還有「現在之後」的班次——正常情況，看板應該要顯示得出來才對，
        /// 這個 case 主要是讓呼叫端能完整處理所有狀況，不會漏判。
        case hasUpcoming
    }

    /// entries 通常是針對「單一車站」查回來的整天班表——平日、假日兩種班表都會在裡面，
    /// 這裡只留跟今天服務日相符的那一種。
    private static func todaysEntries(
        in entries: [MetroStationTimetableEntry],
        now: Date,
        calendar: Calendar
    ) -> [MetroStationTimetableEntry] {
        let weekday = calendar.component(.weekday, from: now)
        // Calendar 的 weekday：1 = 星期日、7 = 星期六。
        let isWeekend = (weekday == 1 || weekday == 7)
        return entries.filter { $0.serviceDay.isWeekend == isWeekend }
    }

    /// 把時刻表上的時間字串換算成「以今天午夜為 0 分」的分鐘數，並處理跨午夜的末班車：
    /// 現在如果不是凌晨（currentMinutes 超過分界），時刻表上小於等於分界的時間
    /// 一律視為「今晚過午夜之後」，加上一整天換算成 24:00 之後的分鐘數再比較。
    private static func normalizedMinutes(fromDepartureTime time: String, currentMinutes: Int) -> Int {
        let minutes = ClockTime.minutes(from: time) ?? 0
        if minutes <= postMidnightCutoffMinutes && currentMinutes > postMidnightCutoffMinutes {
            return minutes + 24 * 60
        }
        return minutes
    }

    /// 篩出「現在之後」的班次，由近到遠排序，並把同一班車在資料裡重複出現的紀錄去掉重複。
    static func upcomingEstimates(
        in entries: [MetroStationTimetableEntry],
        now: Date = Date(),
        calendar: Calendar = SharedDateFormatters.calendar
    ) -> [Estimate] {
        let currentMinutes = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        let todaysEntries = todaysEntries(in: entries, now: now, calendar: calendar)

        var seenKeys = Set<String>()
        var upcoming: [(destination: String, direction: Int, minutes: Int)] = []
        for entry in todaysEntries {
            let destination = entry.destinationStationName.zhTw
            for slot in entry.timetables {
                let minutes = normalizedMinutes(fromDepartureTime: slot.departureTime, currentMinutes: currentMinutes)
                guard minutes >= currentMinutes else { continue }

                let key = "\(destination)_\(entry.direction)_\(minutes)"
                guard seenKeys.insert(key).inserted else { continue }
                upcoming.append((destination, entry.direction, minutes))
            }
        }

        upcoming.sort { $0.minutes < $1.minutes }

        return upcoming.map { entry in
            Estimate(
                destinationStationName: entry.destination,
                direction: entry.direction,
                secondsUntilDeparture: (entry.minutes - currentMinutes) * 60
            )
        }
    }

    /// 即時看板、時刻表備援都查無資料時，判斷究竟是「末班車已過」還是「這個方向本來
    /// 就沒有時刻表資料」，好讓畫面顯示對的訊息，而不是一律說「查無到站資訊」。
    static func serviceStatus(
        in entries: [MetroStationTimetableEntry],
        now: Date = Date(),
        calendar: Calendar = SharedDateFormatters.calendar
    ) -> ServiceStatus {
        guard !todaysEntries(in: entries, now: now, calendar: calendar).isEmpty else {
            return .noScheduleData
        }
        return upcomingEstimates(in: entries, now: now, calendar: calendar).isEmpty ? .lastTrainDeparted : .hasUpcoming
    }

    // 目前沒有呼叫端在用（MetroTripEstimator 原本靠這個函式找「方向編號」
    // 當比對錨點，後來改成跟即時看板一樣直接用路網可達性判斷方向，不再需要
    // 先找一筆「目的地站名字面完全一樣」的班次當錨點——那個錨點在某些情況
    // 下根本不存在，例如某條線的終點站名跟 MetroTravelGraph 裡寫死的
    // terminusStationName 對不起來時，看板/時刻表實際顯示的目的地永遠找不到
    // 那個字面值當錨點）。保留不刪除，之後如果哪裡真的需要「這個終點站名對應
    // 的方向編號」還是用得到。
    static func direction(forTerminus terminus: String, in entries: [MetroStationTimetableEntry]) -> Int? {
        entries.first { $0.destinationStationName.zhTw == terminus }?.direction
    }

    /// 等待時間顯示的上限：不管資料是從即時看板還是時刻表算出來的，只要
    /// 「還要等這麼久」超過這個數字，幾乎都代表資料本身有問題（例如借資料
    /// 借到了隔天的班次，或是資料源那一瞬間回傳異常的數字），不是真的要等
    /// 這麼久——正常等車、轉乘不會等超過 1 小時。
    ///
    /// 抽到這裡（而不是各自留一份）是因為即時看板（MetroView 直接顯示）、
    /// 站到站規劃（MetroTripEstimator）都需要同一套「超過多久就不可信」的
    /// 判斷標準，兩處各自維護一份數字的話，以後要調整很容易漏改其中一邊。
    static let maxDisplayableWaitSeconds = 60 * 60

    /// 濾掉不可信的等待秒數：負數（理論上不該出現，代表這班車其實已經開走了）、
    /// 以及超過 maxDisplayableWaitSeconds 的離譜大數字。
    static func filterDisplayableWaitSeconds(_ secondsList: [Int]) -> [Int] {
        secondsList.filter { $0 >= 0 && $0 <= maxDisplayableWaitSeconds }
    }
}

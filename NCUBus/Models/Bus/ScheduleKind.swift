import Foundation

/// 代表一條路線「排班方式」的行為。
///
/// 這就是這次要的「多型」：同一個方法名稱
/// `statusWhenNoLiveData`，不同型別各自實作出不同的行為。
/// 呼叫端（ContentView）只需要呼叫這個方法，完全不用知道
/// 背後實際上是哪一種排班方式，也不用寫 if/else 判斷。
///
/// 之後如果又出現第三種排班方式（例如「只有尖峰時段行駛」），
/// 只要再寫一個新的 struct 遵守這個 protocol，
/// ContentView 完全不用改一行程式碼。
protocol ScheduleKind {
    /// 這一站目前沒有即時倒數資料時，應該顯示什麼狀態
    func statusWhenNoLiveData(comeTime: String) -> BusStopStatus

    /// 要在畫面最上方額外顯示的提醒文字（例如跟使用者說明「這是循環路線」）。
    /// 大部分排班方式都不需要特別提醒，所以用 extension 給預設值 nil，
    /// 只有真的需要提醒的類型（像 LoopSchedule）才需要覆寫它。
    var noticeMessage: String? { get }
}

extension ScheduleKind {
    var noticeMessage: String? { nil }
}

/// 一般路線：有固定時刻表，伺服器回傳的 comeTime 就是可信的表定時間。
/// 172、173 都是這種類型。
struct FixedSchedule: ScheduleKind {
    func statusWhenNoLiveData(comeTime: String) -> BusStopStatus {
        // 表定時間原本是「12:45」這種時鐘時間，跟即時倒數的呈現方式不一致，
        // 這裡改成算出「還要等幾分鐘」，跟即時資料的顯示方式（X 分鐘後）統一。
        guard let minutes = Self.minutesUntil(comeTime) else {
            // 時間格式萬一不是預期的「HH:mm」，就保底顯示原始文字，不要讓 App 掛掉。
            return .upcoming(text: comeTime, isImminent: false, secondaryText: nil)
        }

        if minutes <= 0 {
            return .upcoming(text: "即將發車", isImminent: true, secondaryText: comeTime)
        }
        return .upcoming(text: "\(minutes) 分鐘後", isImminent: minutes <= 1, secondaryText: comeTime)
    }

    /// 用「現在時間」跟表定的「HH:mm」時間算出還要等幾分鐘。
    /// 因為公車班表都是當天的時間，這裡假設 comeTime 指的就是「今天」的那個時間點。
    /// 字串拆成時、分這部分交給共用的 ClockTime，跟其他地方用同一套解析邏輯。
    private static func minutesUntil(_ comeTime: String) -> Int? {
        guard let (hour, minute) = ClockTime.hourAndMinute(from: comeTime) else { return nil }

        let now = Date()
        let calendar = SharedDateFormatters.calendar
        guard let target = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) else {
            return nil
        }

        return Int(target.timeIntervalSince(now) / 60)
    }
}

/// 循環路線：這個方向沒有固定發車時間，comeTime 不可信，
/// 老實顯示「無固定班表」，不要拿假時間唬弄使用者。
/// 172B 是這種類型。
struct LoopSchedule: ScheduleKind {
    func statusWhenNoLiveData(comeTime: String) -> BusStopStatus {
        .noScheduledTime
    }

    var noticeMessage: String? {
        "本路線為循環路線，此方向沒有固定時刻表。時間僅供即時參考。"
    }
}

import Foundation

/// 統一處理「HH:mm」時鐘時間字串的常用運算。
///
/// 這段「把字串拆成時、分」的邏輯，原本在台鐵/高鐵時刻表（算搭乘時間）、
/// 捷運行程估算（算還要等幾分鐘）、推薦路線邏輯（比對公車、鐵路時間）、
/// 公車固定班表（算倒數）裡各自重複寫了一份，統一成這一個型別之後，
/// 以後這段解析邏輯要修改（例如要處理奇怪的時間格式），只需要改一個地方，
/// 也不用擔心各處的實作不小心寫得不一致。
enum ClockTime {
    /// 把 "HH:mm" 拆成 (時, 分)；格式不對（缺冒號、不是數字等）就回傳 nil。
    static func hourAndMinute(from timeString: String) -> (hour: Int, minute: Int)? {
        let parts = timeString.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return (parts[0], parts[1])
    }

    /// 把 "HH:mm" 換算成「從當天 00:00 算起的第幾分鐘」。
    static func minutes(from timeString: String) -> Int? {
        guard let (hour, minute) = hourAndMinute(from: timeString) else { return nil }
        return hour * 60 + minute
    }

    /// 兩個 "HH:mm" 字串相差幾分鐘；結束時間比開始時間早就視為跨過午夜，自動加一天。
    static func minutesBetween(from start: String, to end: String) -> Int? {
        guard let startMinutes = minutes(from: start), let endMinutes = minutes(from: end) else {
            return nil
        }
        var diff = endMinutes - startMinutes
        if diff < 0 {
            diff += 24 * 60
        }
        return diff
    }

    /// 排版成「N時NN分」的字串，台鐵、高鐵時刻表卡片顯示搭乘時間用。
    static func durationText(from start: String, to end: String) -> String {
        guard let diff = minutesBetween(from: start, to: end) else { return "" }
        return "\(diff / 60)時\(String(format: "%02d", diff % 60))分"
    }

    /// minutes(from:) 的反函式：把「從當天 00:00 算起的第幾分鐘」換回 "HH:mm"。
    /// 超過 24 小時（例如推算出來的抵達時間跨過午夜）會自動折成隔天的時間。
    static func timeString(fromMinutes totalMinutes: Int) -> String {
        let normalized = ((totalMinutes % (24 * 60)) + 24 * 60) % (24 * 60)
        return String(format: "%02d:%02d", normalized / 60, normalized % 60)
    }
}

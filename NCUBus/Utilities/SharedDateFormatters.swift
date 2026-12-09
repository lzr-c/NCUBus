import Foundation

/// 共用、只建立一次的 DateFormatter / Calendar。
///
/// `DateFormatter()` 本身的初始化不算便宜（要載入時區、曆法規則），
/// 但專案裡好幾個畫面／邏輯（台鐵、高鐵查詢日期，捷運行程估算比對現在時間）
/// 各自在每次呼叫時都重新 `DateFormatter()` 一次，等於同樣的格式設定重複做了
/// 好幾遍。這裡改成整個 App 共用固定的兩、三個實例，只設定一次格式，
/// 之後只呼叫 `string(from:)` 讀取，不會再重新設定格式，所以可以放心重用。
///
/// 這裡也把時區、曆法固定成台灣（Asia/Taipei、西曆），而不是用
/// `Calendar.current` / `TimeZone.current`（裝置目前的設定）。這個 App
/// 服務的公車、捷運、台鐵、高鐵全部都在台灣，平假日判斷、現在幾點、
/// 時刻表比對這些邏輯都假設「現在」是台灣時間；如果手機的時區被設到
/// 其他地方（出國、GPS 自動偵測時區在邊境誤判等），這些運算會整批算錯，
/// 卻不會有任何錯誤訊息。固定時區、曆法可以讓這個假設變成明確的程式碼，
/// 不再隱性依賴使用者裝置的設定。
enum SharedDateFormatters {
    static let timeZone = TimeZone(identifier: "Asia/Taipei")!

    /// 全案共用、固定 Asia/Taipei 時區的 Calendar，取代所有 `Calendar.current`。
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }()

    /// TDX API 查詢用的日期格式，例如 "2026-09-13"。
    static let apiDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()

    /// 畫面上顯示、比對用的時鐘時間，例如 "18:05"。
    static let clockTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        formatter.timeZone = timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()
}

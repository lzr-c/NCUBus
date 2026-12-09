import Foundation

/// 台鐵、高鐵時刻表查詢頁面共用的「可選日期範圍」邏輯，原本兩個畫面
/// （TrainScheduleView、THSRScheduleView）各自貼了一份一模一樣的實作，
/// 統一成這裡之後，以後要調整「開放查詢幾天內」，只需要改一個地方。
enum SelectableDateRange {
    /// 開放查詢的天數：今天算第 1 天，總共可以查到「今天 + 這個天數」，
    /// 跟 TDX 時刻表通常能查到的天數（大約一星期）對齊。
    static let daysAhead = 6

    /// 「今天～六天後」的日期範圍，給 DatePicker 的 `in:` 使用。
    static var upcoming: ClosedRange<Date> {
        let start = SharedDateFormatters.calendar.startOfDay(for: Date())
        let end = SharedDateFormatters.calendar.date(byAdding: .day, value: daysAhead, to: start) ?? start
        return start...end
    }
}

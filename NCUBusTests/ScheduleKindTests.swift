import XCTest
@testable import NCUBus

/// 測試 ScheduleKind 的兩種實作（FixedSchedule／LoopSchedule）。
/// 這兩個型別是這個專案裡「多型」的示範：呼叫端只認識 ScheduleKind 這個
/// protocol，實際行為依實際型別而不同——這裡就是驗證兩種型別
/// 真的各自表現出不一樣的行為。
final class ScheduleKindTests: XCTestCase {

    // MARK: - FixedSchedule

    /// comeTime 格式不是預期的「HH:mm」時，直接把原始文字當保底顯示，
    /// 不應該讓 App 崩潰或算出奇怪的分鐘數。這條路徑跟「現在幾點」無關，
    /// 所以是完全確定（deterministic）的測試，不會因為測試跑的時間不同而變動。
    func testFixedSchedule_unparsableComeTime_fallsBackToRawText() {
        let schedule = FixedSchedule()
        let status = schedule.statusWhenNoLiveData(comeTime: "即將進站")

        XCTAssertEqual(status, .upcoming(text: "即將進站", isImminent: false, secondaryText: nil))
    }

    /// comeTime 剛好等於「現在」這一分鐘時，換算出來的分鐘數一定會落在
    /// 0 分鐘以內（因為只差幾十秒），應該顯示「即將發車」。
    /// 用「現在」自己的 HH:mm 組字串，不需要猜測未來某個絕對時間，
    /// 所以不管實際測試是幾點跑的都會成立。
    func testFixedSchedule_comeTimeIsNow_showsAboutToDepart() {
        let now = Date()
        let calendar = SharedDateFormatters.calendar
        let hour = calendar.component(.hour, from: now)
        let minute = calendar.component(.minute, from: now)
        let comeTime = String(format: "%02d:%02d", hour, minute)

        let schedule = FixedSchedule()
        let status = schedule.statusWhenNoLiveData(comeTime: comeTime)

        XCTAssertEqual(status, .upcoming(text: "即將發車", isImminent: true, secondaryText: comeTime))
    }

    /// 一般路線不需要特別提醒，noticeMessage 應該維持 protocol extension
    /// 給的預設值 nil。
    func testFixedSchedule_hasNoNoticeMessage() {
        XCTAssertNil(FixedSchedule().noticeMessage)
    }

    // MARK: - LoopSchedule

    /// 循環路線的這個方向沒有固定班表，不管傳入什麼 comeTime，
    /// 都應該老實回答「沒有固定時間」，不能假裝有表定時間。
    func testLoopSchedule_alwaysReportsNoScheduledTime() {
        let schedule = LoopSchedule()

        XCTAssertEqual(schedule.statusWhenNoLiveData(comeTime: "14:30"), .noScheduledTime)
        XCTAssertEqual(schedule.statusWhenNoLiveData(comeTime: ""), .noScheduledTime)
    }

    /// 循環路線需要額外提醒使用者「這個方向沒有固定班表」。
    func testLoopSchedule_hasNoticeMessage() {
        XCTAssertEqual(
            LoopSchedule().noticeMessage,
            "本路線為循環路線，此方向沒有固定時刻表。時間僅供即時參考。"
        )
    }
}

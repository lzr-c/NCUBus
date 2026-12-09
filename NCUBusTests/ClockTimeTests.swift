import XCTest
@testable import NCUBus

/// ClockTime 是全案處理「HH:mm」時間運算的共用工具，卻完全沒有測試覆蓋
/// 跨午夜的情境——而深夜接駁（末班公車接隔天凌晨的鐵路）正是本次審查
/// 發現多個 bug 的地方，這裡優先把 ClockTime 本身的邊界情況補起來。
final class ClockTimeTests: XCTestCase {
    func testMinutesBetween_sameDay_returnsSimpleDifference() {
        XCTAssertEqual(ClockTime.minutesBetween(from: "08:00", to: "08:45"), 45)
    }

    func testMinutesBetween_crossesMidnight_addsOneDay() {
        // 23:50 出發、隔天 00:10 抵達：實際只過了 20 分鐘，
        // 不應該因為「結束時間看起來比開始時間早」被算成負數。
        XCTAssertEqual(ClockTime.minutesBetween(from: "23:50", to: "00:10"), 20)
    }

    func testMinutesBetween_exactlyMidnight_returnsZeroDuration() {
        XCTAssertEqual(ClockTime.minutesBetween(from: "00:00", to: "00:00"), 0)
    }

    func testDurationText_crossesMidnight_formatsAsHoursAndMinutes() {
        XCTAssertEqual(ClockTime.durationText(from: "23:30", to: "01:15"), "1時45分")
    }

    func testTimeStringFromMinutes_withinDay_formatsAsHHmm() {
        XCTAssertEqual(ClockTime.timeString(fromMinutes: 90), "01:30")
    }

    func testTimeStringFromMinutes_beyond24Hours_wrapsToNextDay() {
        // 推算出來的抵達時間跨過午夜（例如 25 小時 5 分 = 隔天 01:05）。
        XCTAssertEqual(ClockTime.timeString(fromMinutes: 25 * 60 + 5), "01:05")
    }

    func testTimeStringFromMinutes_negative_wrapsToPreviousDay() {
        // -10 分鐘應該折成前一天的 23:50，而不是產生無效字串。
        XCTAssertEqual(ClockTime.timeString(fromMinutes: -10), "23:50")
    }

    func testHourAndMinute_invalidFormat_returnsNil() {
        XCTAssertNil(ClockTime.hourAndMinute(from: "abc"))
        XCTAssertNil(ClockTime.hourAndMinute(from: "12"))
    }
}

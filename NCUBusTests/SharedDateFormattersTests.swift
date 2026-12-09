import XCTest
@testable import NCUBus

/// 防止「時區/曆法固定成 Asia/Taipei」這件事之後被不小心改掉的回歸測試。
/// 全案的平假日判斷、到站倒數、時刻表比對都假設現在是台灣時間，
/// 如果哪天這裡被改回 `Calendar.current` / 裝置預設時區，
/// 使用者只要把手機時區設到別的地方，所有時間運算就會整批算錯，
/// 而且不會有任何錯誤訊息——這個測試就是要在那種修改發生時直接讓建置失敗。
final class SharedDateFormattersTests: XCTestCase {
    func testCalendar_isPinnedToTaipeiTimeZone() {
        XCTAssertEqual(SharedDateFormatters.calendar.timeZone.identifier, "Asia/Taipei")
    }

    func testApiDateFormatter_isPinnedToTaipeiTimeZone() {
        XCTAssertEqual(SharedDateFormatters.apiDate.timeZone?.identifier, "Asia/Taipei")
    }

    func testClockTimeFormatter_isPinnedToTaipeiTimeZone() {
        XCTAssertEqual(SharedDateFormatters.clockTime.timeZone?.identifier, "Asia/Taipei")
    }

    func testClockTimeFormatter_formatsUTCInstantAsTaipeiWallClock() {
        // 2026-01-01T00:30:00Z 是台北時間（UTC+8）當天 08:30，
        // 不是格林威治時間顯示的 00:30——確保真的有套用時區偏移，
        // 而不是剛好因為裝置本身也在 UTC+8 而測試誤判成功。
        let utcInstant = Date(timeIntervalSince1970: 1_767_227_400) // 2026-01-01 00:30:00 UTC
        XCTAssertEqual(SharedDateFormatters.clockTime.string(from: utcInstant), "08:30")
    }
}

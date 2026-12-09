import Foundation
import Combine

/// 使用者可以自己調整的推薦邏輯參數（轉乘緩衝時間、可接受的等待上限），
/// 存在 UserDefaults 裡，調整之後不用重新編譯、下次開啟 App 也會記得。
///
/// 用 ObservableObject + @Published，是因為設定頁改了數值之後，
/// 推薦畫面要能自動重新查詢、顯示新的結果，而不用手動通知彼此。
final class RecommendationSettings: ObservableObject {
    static let shared = RecommendationSettings()

    private enum Keys {
        static let transferBuffer = "recommendationSettings.transferBufferMinutes"
        static let maxConnectionWait = "recommendationSettings.maxConnectionWaitMinutes"
    }

    /// 轉乘至少要留的緩衝時間（分鐘）。太趕的轉乘不會被列進「可行」的選項裡。
    @Published var transferBufferMinutes: Int {
        didSet { UserDefaults.standard.set(transferBufferMinutes, forKey: Keys.transferBuffer) }
    }

    /// 願意接受的轉乘等待上限（分鐘）。超過這個時間才接得上的班次，
    /// 就不會被推薦（例如公車一天只有一兩班，鐵路卻要等好幾個小時才接得上）。
    @Published var maxConnectionWaitMinutes: Int {
        didSet { UserDefaults.standard.set(maxConnectionWaitMinutes, forKey: Keys.maxConnectionWait) }
    }

    /// 允許在測試或 Preview 裡建立獨立的實例，而不是永遠共用 .shared，
    /// 這樣測試才不會互相汙染彼此的 UserDefaults 狀態。
    init(
        transferBufferMinutes: Int? = nil,
        maxConnectionWaitMinutes: Int? = nil,
        userDefaults: UserDefaults = .standard
    ) {
        self.transferBufferMinutes = transferBufferMinutes
            ?? userDefaults.object(forKey: Keys.transferBuffer) as? Int
            ?? 5
        self.maxConnectionWaitMinutes = maxConnectionWaitMinutes
            ?? userDefaults.object(forKey: Keys.maxConnectionWait) as? Int
            ?? 60
    }
}

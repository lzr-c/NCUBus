import Foundation

/// 包住任何一個 MetroTimetableFetching 實作，把「查某一站的時刻表」的結果快取起來。
///
/// 會需要這一層，是因為 MetroTripEstimator 的借資料邏輯（candidateUpstreamStations／
/// candidateDownstreamStations）常常一次行程查詢就要沿線問好幾站的時刻表；
/// 加上即時看板／站到站畫面都有自動輪詢（每 3～20 秒重新整理一次），同一個
/// 車站的時刻表在很短時間內會被重複問很多次。但「時刻表」本質上是一整天固定的
/// 班表（平日／假日班表），不會像即時看板那樣秒秒在變，沒必要每次都重新打一次
/// TDX 的 API——而且真的每次都打，在使用者快速切換好幾個車站測試時，
/// 短時間內會對 TDX 送出大量重複請求，容易觸發對方的流量限制，一旦被限制
/// 就會整個 App、所有捷運路線同時開始失敗（即時看板、時刻表全部打不通），
/// 這比「這一站真的查無資料」的影響大得多，值得特地做一層快取來避免。
///
/// 用 actor 是因為 Swift 6 底下這個型別會同時被畫面的自動輪詢、行程規劃的
/// 平行查詢（async let）從不同執行緒呼叫，需要保證快取字典本身的存取是安全的。
actor MetroStationTimetableCache: MetroTimetableFetching {
    private struct CacheEntry {
        let result: Result<[MetroStationTimetableEntry], Error>
        let cachedAt: Date
    }

    // wrapped／now 標成 nonisolated(unsafe) 是因為它們是 let——只有建構時
    // 設定一次，之後整個 actor 的生命週期都不會再改變，讀取也不涉及跟其他
    // 可變狀態（例如下面的 cache 字典）互動，本來就沒有資料競爭的疑慮。
    // 這裡標了才能在下面那個「同步」的 init 裡直接賦值：專案預設隔離是
    // @MainActor（跟 TDXAuthService 檔案開頭註解提到的設定一樣），這連帶讓
    // actor 自己的同步 init 也被當成跑在主執行緒上，但同步 init 又不能明講
    // nonisolated（語言規定這樣寫是不合法的），兩邊卡住；把這兩個屬性標成
    // nonisolated(unsafe) 直接跳過「這個屬性要哪個隔離域才能寫」的檢查，
    // 對這種「唯讀、建構時就定案」的屬性來說是安全的用法。
    private nonisolated(unsafe) let wrapped: MetroTimetableFetching
    private nonisolated(unsafe) let now: () -> Date

    /// 查到資料的快取存活時間：時刻表整天不太會變，設長一點（10 分鐘）
    /// 就能大幅減少重複請求，又不會久到「今天的資料」跨過午夜還被誤用
    /// （反正使用者不太可能把 App 開著超過 10 分鐘都不離開這個畫面）。
    private let successTTL: TimeInterval
    /// 查詢失敗（例如剛好遇到 TDX 流量限制、暫時性網路錯誤）的快取存活時間
    /// 特地設短一點：一來不想讓「暫時打不通」的狀態卡太久，使用者重新整理
    /// 應該很快就能恢復；二來也用這個短暫的「先別再打」空窗期，讓被限流的
    /// API 有時間喘口氣、恢復正常，而不是每次重試又立刻再送一次請求。
    private let failureTTL: TimeInterval

    private var cache: [String: CacheEntry] = [:]

    init(
        wrapping wrapped: MetroTimetableFetching,
        successTTL: TimeInterval = 600,
        failureTTL: TimeInterval = 20,
        now: @escaping () -> Date = Date.init
    ) {
        self.wrapped = wrapped
        self.successTTL = successTTL
        self.failureTTL = failureTTL
        self.now = now
    }

    func fetchStationTimetable(stationID: String, operatorCode: String) async throws -> [MetroStationTimetableEntry] {
        let key = "\(operatorCode)_\(stationID)"

        if let cached = cache[key] {
            let ttl = { switch cached.result {
                case .success: return successTTL
                case .failure: return failureTTL
            } }()
            if now().timeIntervalSince(cached.cachedAt) < ttl {
                return try cached.result.get()
            }
        }

        do {
            let entries = try await wrapped.fetchStationTimetable(stationID: stationID, operatorCode: operatorCode)
            cache[key] = CacheEntry(result: .success(entries), cachedAt: now())
            return entries
        } catch {
            cache[key] = CacheEntry(result: .failure(error), cachedAt: now())
            throw error
        }
    }
}

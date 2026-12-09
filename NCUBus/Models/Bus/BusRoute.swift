import Foundation

/// 代表一條可以查詢的公車路線。
///
/// 之後要新增路線，只要在下面的 `allRoutes` 裡多加一筆資料即可，
/// 不需要改到 UI（ContentView）或網路請求（BusService）的程式碼——
/// 這就是「開放封閉原則」：新增功能只需要「加」東西，不需要「改」既有程式碼。
struct BusRoute: Identifiable {
    /// 這是 ebus GraphQL API 查詢用的路線代碼（xno），
    /// 不是我們平常講的公車路線編號，要透過 Chrome 開發者工具
    /// 從 ebus.tycg.gov.tw 網站的網路請求裡找出來。
    let id: Int

    /// 顯示在畫面 Picker 上的路線編號文字
    let displayName: String

    /// 這條路線的另一端點名稱（例如「高鐵桃園站」「中壢」），
    /// 用來組成畫面上的方向文字（「中大 → 高鐵桃園站」「中壢 → 中大」），
    /// 不同路線去的地方不一樣，這個文字不能寫死在 ContentView 裡。
    let destinationName: String

    /// 這條路線裡，「中央大學 → 目的地」方向對應的 goBack 值。
    ///
    /// 注意：不同路線的 goBack=1／goBack=2 不一定代表同一個方向！
    /// 172、173 的官方 departure/destination 本來就是「中央大學→高鐵」，
    /// 所以 goBack=1 剛好是我們要的方向；但 172B 的官方路線是
    /// 「中原大學→中央大學」（高鐵只是中間停靠站），
    /// 所以 goBack=2 才是「中央大學→高鐵」的方向。
    /// 每條路線各自標記清楚，畫面邏輯就不用管這個細節。
    let outboundGoBack: Int

    /// 「中央大學 → 高鐵」方向的排班方式。
    let outboundScheduleKind: ScheduleKind

    /// 「高鐵 → 中央大學」（回程）方向的排班方式。
    ///
    /// 之所以跟 outbound 分開設定，是因為像 172B 這種循環路線，
    /// 只有其中一個方向沒有固定班表，另一個方向其實是正常照表發車的，
    /// 如果整條路線共用同一個 scheduleKind，回程也會被誤判成「無固定班表」。
    let returnScheduleKind: ScheduleKind

    init(
        id: Int,
        displayName: String,
        destinationName: String,
        outboundGoBack: Int,
        outboundScheduleKind: ScheduleKind = FixedSchedule(),
        returnScheduleKind: ScheduleKind = FixedSchedule()
    ) {
        self.id = id
        self.displayName = displayName
        self.destinationName = destinationName
        self.outboundGoBack = outboundGoBack
        self.outboundScheduleKind = outboundScheduleKind
        self.returnScheduleKind = returnScheduleKind
    }

    /// 回程（高鐵 → 中央大學）對應的 goBack 值。
    /// goBack 只會是 1 或 2，所以只要跟 outboundGoBack 不一樣就是回程的值。
    var returnGoBack: Int {
        outboundGoBack == 1 ? 2 : 1
    }

    /// 依照現在要查的方向，回傳對應的排班方式。
    /// ContentView 只要呼叫這個方法，不用自己判斷「現在是不是 outbound」。
    func scheduleKind(forGoBack goBack: Int) -> ScheduleKind {
        goBack == outboundGoBack ? outboundScheduleKind : returnScheduleKind
    }
}

// ScheduleKind 是 protocol（不保證能自動比較是否相等），
// 所以 Equatable/Hashable 改成手動實作，只用 id 判斷——
// 反正 id 本來就是每條路線唯一的識別碼，這樣寫也更清楚語意：
// 「兩條路線是不是同一條」，本來就只需要看 id 就夠了。
extension BusRoute: Hashable {
    static func == (lhs: BusRoute, rhs: BusRoute) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

extension BusRoute {
    static let route172 = BusRoute(id: 3221, displayName: "172", destinationName: "高鐵桃園站", outboundGoBack: 1)
    static let route173 = BusRoute(id: 1730, displayName: "173", destinationName: "高鐵桃園站", outboundGoBack: 1)
    // 172B 是循環路線：中央大學→高鐵這個方向是它沒有固定班表的「返程」，
    // 但反過來高鐵→中央大學其實是它照表發車的「往程」，所以兩個方向要分開設定
    static let route172B = BusRoute(
        id: 1722,
        displayName: "172B",
        destinationName: "高鐵桃園站",
        outboundGoBack: 2,
        outboundScheduleKind: LoopSchedule(),
        returnScheduleKind: FixedSchedule()
    )

    // 132、133 都是前往中壢（可轉乘台鐵）的循環路線，跟 172B 同樣的模式：
    // 官方宣稱的方向是「中壢→中央大學」（goBack: 1，有固定班表），
    // 我們 App 需要的「中央大學→中壢」剛好是它沒有固定班表的返程（goBack: 2）。
    // 注意：終點站是「中壢公車站」，不是「中壢火車站」本身，兩地有一小段距離，
    // destinationName 先寫「中壢」，之後真的要接台鐵時刻表時再確認實際轉乘距離。
    static let route132 = BusRoute(
        id: 3220,
        displayName: "132",
        destinationName: "中壢",
        outboundGoBack: 2,
        outboundScheduleKind: LoopSchedule(),
        returnScheduleKind: FixedSchedule()
    )
    static let route133 = BusRoute(
        id: 133,
        displayName: "133",
        destinationName: "中壢",
        outboundGoBack: 2,
        outboundScheduleKind: LoopSchedule(),
        returnScheduleKind: FixedSchedule()
    )

    /// 目前支援查詢的所有路線。
    /// ContentView 的 Picker 會自動依照這個陣列產生選項，
    /// 所以新增路線時只要把它加進這個陣列就好。
    static let allRoutes: [BusRoute] = [
        route172,
        route173,
        route172B,
        route132,
        route133,
    ]
}

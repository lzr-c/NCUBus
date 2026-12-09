import Foundation

/// 代表一個台鐵車站，查詢時刻表用得到的只有「TDX 車站代碼」跟「顯示名稱」。
///
/// 車站代碼可以到 https://tdx.transportdata.tw/api/basic/v2/Rail/TRA/Station
/// 這個 API 查全部車站清單來確認，下面先填入幾個常用站，
/// 用法跟 BusRoute.allRoutes 一樣：以後要加新的起訖站，只要在下面多加一筆。
struct RailStation: Identifiable, Hashable {
    let id: String
    let displayName: String
}

extension RailStation {
    // 下面的代碼是查資料查到的，建議你自己用 curl 打一次 Station API 核對過再放心用：
    // curl -H "Authorization: Bearer <token>" \
    //   "https://tdx.transportdata.tw/api/basic/v2/Rail/TRA/Station?%24format=JSON" | grep -B2 中壢
    static let zhongli = RailStation(id: "1100", displayName: "中壢")
    static let taipei = RailStation(id: "1000", displayName: "台北")
    static let nangang = RailStation(id: "0980", displayName: "南港")

    static let allStations: [RailStation] = [zhongli, taipei, nangang]
}

import Foundation

/// 對應 TDX「/Rail/Metro/LiveBoard/{捷運公司代碼}」回傳陣列裡的每一筆資料。
///
/// 捷運跟公車一樣是「即時到站」為主，沒有台鐵/高鐵那種「查某一天固定時刻表」的 API，
/// 只留畫面上會用到的欄位——完整回應裡還有 SrcUpdateTime、GeoHash 之類的欄位，用不到就不解析。
struct MetroLiveBoardEntry: Decodable, Identifiable {
    let stationID: String
    let tripHeadSign: String
    let destinationStationName: LocalizedName
    /// 距離進站還有幾秒；小於等於 0 代表列車即將到站或已經進站。
    let estimateTime: Int?
    /// 0 = 正常營運，非 0 通常代表誤點、停駛等狀況（TDX 文件對照表會再更細分）。
    let serviceStatus: Int

    // 用「車站代碼 + 目的地 + 到站秒數」組出識別碼——同一個站牌同時間
    // 可能有去程、返程兩筆資料，需要能分辨成兩筆不同的列。
    var id: String { "\(stationID)_\(destinationStationName.zhTw)_\(estimateTime ?? -1)" }

    enum CodingKeys: String, CodingKey {
        case stationID = "StationID"
        case tripHeadSign = "TripHeadSign"
        case destinationStationName = "DestinationStationName"
        case estimateTime = "EstimateTime"
        case serviceStatus = "ServiceStatus"
    }
}

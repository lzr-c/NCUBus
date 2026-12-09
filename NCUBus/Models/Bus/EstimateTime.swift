import Foundation

// MARK: - GraphQL 回應的最外層結構
// 對應 curl 測試時看到的 JSON：{"data":{"route":{...}}}

struct GraphQLResponse: Decodable {
    let data: RouteDataWrapper
}

struct RouteDataWrapper: Decodable {
    let route: RouteInfo
}

struct RouteInfo: Decodable {
    let id: String
    let departure: String
    let destination: String
    let estimateTimes: EstimateTimeConnection
    let stations: StationConnection
}

// MARK: - 到站時間

struct EstimateTimeConnection: Decodable {
    let edges: [EstimateTimeEdge]
}

struct EstimateTimeEdge: Decodable {
    let node: EstimateTimeNode
}

struct EstimateTimeNode: Decodable, Identifiable {
    let id: Int
    let goBack: Int          // 1 = 去程（中央大學→高鐵）, 2 = 返程（高鐵→中央大學）
    let comeTime: String     // 例如 "14:30" 或 "即將進站"
    let isSuspended: Bool
    let isConstruction: Bool
    let isEvent: Bool
    let isOperationDay: Bool
    let etas: [EtaDetail]
}

struct EtaDetail: Decodable {
    let busId: String
    let etaTime: Int   // 倒數分鐘數（不是秒數——ebus 這支 API 的 EstimateTime／etaTime 單位是「分」）
    let isLast: Bool
}

// MARK: - 站牌清單

struct StationConnection: Decodable {
    let edges: [StationEdge]
}

struct StationEdge: Decodable {
    let node: StationNode
}

struct StationNode: Decodable {
    let id: Int
    let name: String
}

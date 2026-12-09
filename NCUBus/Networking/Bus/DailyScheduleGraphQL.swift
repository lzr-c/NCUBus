import Foundation

// MARK: - dailySchedule GraphQL 回應的解碼結構
//
// ebus 這支 GraphQL 查詢比較特別：同一個欄位（xno + date）用兩個不同的別名
// （dailyTimeTable／dailySchedule）各自搭配一個 fragment 去問「你是不是
// DailyTimeTableConnection」「你是不是 DailyHeadwayConnection」——
// 因為呼叫端事先不知道這條路線今天回傳的到底是哪一種，兩種都問一次，
// 哪一種型別對得上，哪邊就會有 edges，另一邊只會剩下 __typename。
//
// 兩種 node 的欄位不重疊，所以用同一個「全部欄位都是 optional」的 node
// 型別接住兩種可能，呼叫端再依照哪些欄位有值來判斷這是哪一種資料。

struct DailyScheduleGraphQLResponse: Decodable {
    let data: DailyScheduleDataWrapper
}

struct DailyScheduleDataWrapper: Decodable {
    let dailyTimeTable: DailyScheduleConnection
    let dailySchedule: DailyScheduleConnection
}

struct DailyScheduleConnection: Decodable {
    let edges: [DailyScheduleEdge]?
}

struct DailyScheduleEdge: Decodable {
    let node: DailyScheduleNode
}

struct DailyScheduleNode: Decodable {
    let goBack: Int
    // 固定時刻表（DailyTimeTableConnection）才有的欄位
    let scheduleTime: String?
    // 班距資訊（DailyHeadwayConnection）才有的欄位
    let peakType: String?
    let startTime: String?
    let endTime: String?
    let upperLimit: Int?
    let lowerLimit: Int?

    enum CodingKeys: String, CodingKey {
        case goBack = "goBack"
        case scheduleTime
        case peakType
        case startTime
        case endTime
        case upperLimit
        case lowerLimit
    }
}

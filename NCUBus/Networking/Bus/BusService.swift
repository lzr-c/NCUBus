import Foundation

enum BusServiceError: Error {
    case invalidURL
    case invalidResponse
    case decodingFailed
}

/// 真正會打網路、連到桃園市政府 ebus GraphQL API 的實作。
final class BusService: BusDataFetching {

    // 桃園公車動態系統的 GraphQL 端點（不需要金鑰）
    private let endpoint = URL(string: "https://ebus.tycg.gov.tw/ebus/graphql")!

    // 跟我們用 curl 測試時完全一樣的查詢字串
    private let queryString = """
    query QUERY_ESTIMATE_TIMES($routeId: Int!, $lang: String!) {
      route(xno: $routeId, lang: $lang) {
        id
        departure
        destination
        estimateTimes {
          edges {
            node {
              id
              goBack
              comeTime
              isSuspended
              isConstruction
              isEvent
              isOperationDay
              etas {
                busId
                etaTime
                isLast
              }
            }
          }
        }
        stations {
          edges {
            node {
              id
              name
            }
          }
        }
      }
    }
    """

    /// 查詢指定路線的即時到站資訊
    func fetchEstimateTimes(for route: BusRoute) async throws -> RouteInfo {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "operationName": "QUERY_ESTIMATE_TIMES",
            "query": queryString,
            "variables": [
                "routeId": route.id,
                "lang": "zh"
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw BusServiceError.invalidResponse
        }

        do {
            let decoded = try JSONDecoder().decode(GraphQLResponse.self, from: data)
            return decoded.data.route
        } catch {
            print("解析失敗: \(error)")
            throw BusServiceError.decodingFailed
        }
    }

    // 跟官網「時刻表」彈出視窗用的是同一支查詢——用瀏覽器開發者工具的
    // Network 分頁，點開時刻表彈窗當下抓到的請求內容，原封不動搬過來。
    private let dailyScheduleQueryString = """
    query QUERY_TIME_TABLE($routeId: Int!, $lang: String!, $date: String) {
      dailyTimeTable: dailySchedule(xno: $routeId, date: $date) {
        ...dailyTimeTableFragment
        __typename
      }
      dailySchedule(xno: $routeId, date: $date) {
        ...headwayFragment
        __typename
      }
      route(xno: $routeId, lang: $lang) {
        isCycled
        name
        description
        departure
        destination
        estimateTimes {
          edges {
            node {
              isOperationDay
              __typename
            }
            __typename
          }
          __typename
        }
        __typename
      }
    }

    fragment dailyTimeTableFragment on DailyScheduleConnection {
      __typename
      ... on DailyTimeTableConnection {
        edges {
          node {
            id
            goBack
            scheduleTime
            __typename
          }
          __typename
        }
        __typename
      }
    }

    fragment headwayFragment on DailyScheduleConnection {
      __typename
      ... on DailyHeadwayConnection {
        edges {
          node {
            id
            goBack
            peakType
            startTime
            endTime
            upperLimit
            lowerLimit
            __typename
          }
          __typename
        }
        __typename
      }
    }
    """

    /// 查一條路線「某一天」的完整班次：固定時刻表路線會拿到 departureTimes，
    /// 循環路線（沒有固定時刻表）會拿到 headwayRanges，兩者互斥。
    func fetchDailySchedule(for route: BusRoute, date: String) async throws -> DailyBusSchedule {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "operationName": "QUERY_TIME_TABLE",
            "query": dailyScheduleQueryString,
            "variables": [
                "routeId": route.id,
                "lang": "zh",
                "date": date
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw BusServiceError.invalidResponse
        }

        do {
            let decoded = try JSONDecoder().decode(DailyScheduleGraphQLResponse.self, from: data)

            // 兩個別名（dailyTimeTable／dailySchedule）问的是同一個欄位、搭配不同 fragment，
            // 只有型別對得上的那個才會有 edges，另一個會是 nil——用「哪邊有資料」
            // 判斷這條路線今天到底是固定時刻表還是班距，不用依賴 __typename 字串。
            let departureTimes = (decoded.data.dailyTimeTable.edges ?? [])
                .compactMap { edge -> DailyBusSchedule.DepartureTime? in
                    guard let time = edge.node.scheduleTime else { return nil }
                    return DailyBusSchedule.DepartureTime(goBack: edge.node.goBack, time: time)
                }

            let headwayRanges = (decoded.data.dailySchedule.edges ?? [])
                .compactMap { edge -> DailyBusSchedule.HeadwayRange? in
                    guard let peakType = edge.node.peakType,
                          let startTime = edge.node.startTime,
                          let endTime = edge.node.endTime,
                          let lowerLimit = edge.node.lowerLimit,
                          let upperLimit = edge.node.upperLimit
                    else { return nil }
                    return DailyBusSchedule.HeadwayRange(
                        goBack: edge.node.goBack,
                        peakType: peakType,
                        startTime: startTime,
                        endTime: endTime,
                        lowerLimitMinutes: lowerLimit,
                        upperLimitMinutes: upperLimit
                    )
                }

            return DailyBusSchedule(departureTimes: departureTimes, headwayRanges: headwayRanges)
        } catch {
            print("時刻表解析失敗: \(error)")
            throw BusServiceError.decodingFailed
        }
    }
}

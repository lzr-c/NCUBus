import Foundation

enum MetroServiceError: Error {
    case invalidURL
    /// 帶著實際的 HTTP 狀態碼，方便除錯時分辨是被限流（429）、認證失效（401）
    /// 還是其他伺服器端錯誤，而不是只知道「不是 200」。
    case invalidResponse(statusCode: Int)
    case decodingFailed
}

/// 真正會打 TDX 捷運即時到站看板 API 的實作。
///
/// 跟 THSRService／TRAService 共用同一個 TDXTokenProviding，
/// 因為捷運跟台鐵、高鐵是同一套 TDX 帳號認證機制，不用另外申請 token。
final class MetroService: MetroDataFetching {
    private let tokenProvider: TDXTokenProviding

    init(tokenProvider: TDXTokenProviding = TDXAuthService.shared) {
        self.tokenProvider = tokenProvider
    }

    /// operatorCode 是捷運公司代碼，台北捷運（不含新北環狀線）是 "TRTC"。
    /// stationIDs 有給值的話用 $filter 只查這幾站，不用每次都把全系統、
    /// 上百個站的看板整包抓下來再自己過濾——資料量小很多，
    /// 網路傳輸、JSON 解碼都會跟著變快。
    func fetchLiveBoard(operatorCode: String, stationIDs: [String]?) async throws -> [MetroLiveBoardEntry] {
        var urlString = "https://tdx.transportdata.tw/api/basic/v2/Rail/Metro/LiveBoard/\(operatorCode)?%24format=JSON"
        if let stationIDs, !stationIDs.isEmpty {
            let filterExpression = stationIDs
                .map { "StationID eq '\($0)'" }
                .joined(separator: " or ")
            guard let encodedFilter = filterExpression.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
                throw MetroServiceError.invalidURL
            }
            urlString += "&%24filter=\(encodedFilter)"
        }

        guard let url = URL(string: urlString) else {
            throw MetroServiceError.invalidURL
        }

        let token = try await tokenProvider.validToken()

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw MetroServiceError.invalidResponse(statusCode: statusCode)
        }

        do {
            return try JSONDecoder().decode([MetroLiveBoardEntry].self, from: data)
        } catch {
            print("捷運即時到站解析失敗: \(error)")
            throw MetroServiceError.decodingFailed
        }
    }
}

extension MetroService: MetroTimetableFetching {
    /// 用 $filter 只跟 TDX 要「這一站」的時刻表，而不是整個捷運公司幾百萬字的資料——
    /// 全部一起抓不但慢，光是解析 JSON 就沒必要地耗電、耗記憶體。
    func fetchStationTimetable(stationID: String, operatorCode: String) async throws -> [MetroStationTimetableEntry] {
        guard let url = URL(
            string: "https://tdx.transportdata.tw/api/basic/v2/Rail/Metro/StationTimeTable/\(operatorCode)?%24filter=StationID%20eq%20%27\(stationID)%27&%24format=JSON"
        ) else {
            throw MetroServiceError.invalidURL
        }

        let token = try await tokenProvider.validToken()

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw MetroServiceError.invalidResponse(statusCode: statusCode)
        }

        do {
            return try JSONDecoder().decode([MetroStationTimetableEntry].self, from: data)
        } catch {
            print("捷運時刻表解析失敗: \(error)")
            throw MetroServiceError.decodingFailed
        }
    }
}

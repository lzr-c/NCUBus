import Foundation

enum TDXTimetableClientError: Error {
    case invalidURL
    case invalidResponse
    case decodingFailed
}

/// TRAService、THSRService 原本各自重複了一份幾乎一模一樣的邏輯：
/// 組 URL、拿 TDX token、帶 Bearer header 打請求、檢查狀態碼、
/// 解碼失敗要印什麼訊息——只有 URL 路徑（TRA/THSR）跟回傳型別不同。
/// 抽成這個共用函式之後，兩邊都只需要負責自己的 URL 字串跟型別，
/// 之後要調整重試、逾時、錯誤處理，也只需要改這一個地方。
enum TDXTimetableClient {
    static func fetchODTimetable<Entry: Decodable>(
        urlString: String,
        tokenProvider: TDXTokenProviding,
        decodingFailureLog: String
    ) async throws -> [Entry] {
        guard let url = URL(string: urlString) else {
            throw TDXTimetableClientError.invalidURL
        }

        let token = try await tokenProvider.validToken()

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw TDXTimetableClientError.invalidResponse
        }

        do {
            return try JSONDecoder().decode([Entry].self, from: data)
        } catch {
            print("\(decodingFailureLog): \(error)")
            throw TDXTimetableClientError.decodingFailed
        }
    }
}

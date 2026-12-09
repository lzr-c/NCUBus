import Foundation

enum TDXAuthError: Error {
    case invalidResponse
    case decodingFailed
}

/// TDX 的 token 申請 API 回傳的 JSON 長這樣：
/// { "access_token": "...", "expires_in": 86400, "token_type": "Bearer", ... }
/// 這裡只留我們用得到的兩個欄位。
// 專案預設把型別隱含標成 @MainActor（Swift 6 的 approachable concurrency 設定），
// 但 TDXAuthService 現在是獨立的 actor，要在它裡面（不是主執行緒）解碼這個型別，
// 所以明確標成 nonisolated，跟哪個 actor 都無關，純粹是一包資料。
nonisolated private struct TDXTokenResponse: Decodable {
    let accessToken: String
    let expiresIn: Int

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case expiresIn = "expires_in"
    }
}

/// 真正會去跟 TDX 要 access token 的實作，並且把 token 快取起來，
/// 快過期前才重新申請，避免每次查時刻表都多打一次認證 API。
///
/// 這是 actor 而不是 class：把 TDXAuthService 改成全 App 共用一份（.shared）
/// 之後，台鐵、高鐵、捷運（捷運那頁還有每 20 秒一次的自動輪詢）
/// 隨時可能「同時」呼叫 validToken()。如果還是普通 class，
/// 好幾個地方可能會在快取都還沒寫回去之前，各自看到「還沒有 token」，
/// 結果同時對 TDX 發出好幾個要新 token 的請求，互相干擾、導致查詢失敗
/// （這正是加上共用快取之後才會出現的資料競爭，之前每個 Service
/// 各自一份快取時不會發生）。actor 保證同一時間只有一個地方能真正
/// 讀寫 cachedToken/expiryDate/inFlightTask，加上下面 inFlightTask 的設計，
/// 讓「已經有一個申請 token 的請求在路上」的呼叫者都改成等同一個結果，
/// 而不是各自再發一個重複的請求。
actor TDXAuthService: TDXTokenProviding {
    static let shared = TDXAuthService()

    private let tokenURL = URL(string: "https://tdx.transportdata.tw/auth/realms/TDXConnect/protocol/openid-connect/token")!

    /// 快過期前留的緩衝秒數——TDX 回傳的 expires_in 到期前這麼多秒，
    /// 就當作已經過期、提早申請新的，避免「剛好卡在過期邊界」的請求失敗。
    private nonisolated static let tokenExpiryBufferSeconds = 60

    private var cachedToken: String?
    private var expiryDate: Date = .distantPast
    /// 目前正在路上、還沒有結果的「申請新 token」工作。
    /// 有這個在跑的時候，後來的呼叫者直接等它的結果，不要自己再發一個新的請求。
    private var inFlightTask: Task<String, Error>?

    /// 拿到一個現在還沒過期的 token。
    /// 如果快取還有效，就直接回傳快取的值；過期了（或還沒申請過）才真的打網路。
    func validToken() async throws -> String {
        if let cachedToken, Date() < expiryDate {
            return cachedToken
        }

        if let inFlightTask {
            return try await inFlightTask.value
        }

        let task = Task { try await self.requestNewToken() }
        inFlightTask = task
        defer { inFlightTask = nil }
        return try await task.value
    }

    private func requestNewToken() async throws -> String {
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let bodyParameters = [
            "grant_type": "client_credentials",
            "client_id": TDXCredentials.clientID,
            "client_secret": TDXCredentials.clientSecret,
        ]
        request.httpBody = bodyParameters
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw TDXAuthError.invalidResponse
        }

        do {
            let decoded = try JSONDecoder().decode(TDXTokenResponse.self, from: data)
            cachedToken = decoded.accessToken
            expiryDate = Date().addingTimeInterval(TimeInterval(decoded.expiresIn - Self.tokenExpiryBufferSeconds))
            return decoded.accessToken
        } catch {
            print("TDX 認證解析失敗: \(error)")
            throw TDXAuthError.decodingFailed
        }
    }
}

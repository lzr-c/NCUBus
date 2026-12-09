import Foundation

/// 負責「拿到一個目前有效的 TDX access token」這件事的抽象介面。
///
/// 跟 BusDataFetching 是同樣的設計理由：呼叫端（TRAService）
/// 不需要知道 token 是怎麼拿到的、有沒有快取、要不要重新申請，
/// 只需要呼叫 `validToken()`，永遠會拿到一個「現在可以用」的 token。
protocol TDXTokenProviding {
    func validToken() async throws -> String
}

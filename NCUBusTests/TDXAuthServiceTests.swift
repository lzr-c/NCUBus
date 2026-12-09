import XCTest
@testable import NCUBus

/// TDXAuthService 是一個 actor，特地用 inFlightTask 讓「同時」呼叫
/// validToken() 的多個地方（台鐵、高鐵、捷運輪詢）共用同一個申請 token
/// 的請求，而不是各自重複打一次認證 API——這正是為了修併發 bug 才寫的
/// 邏輯，卻完全沒有併發測試驗證它真的有效。
///
/// 這裡用一個計數用的 URLProtocol，攔截打到 TDX 認證端點的請求、
/// 回傳固定的假 token，藉此驗證：不管同時發出幾個 validToken() 呼叫，
/// 實際打出去的網路請求都只有一次。
final class TDXAuthServiceTests: XCTestCase {
    override class func setUp() {
        super.setUp()
        URLProtocol.registerClass(TokenRequestCounterProtocol.self)
    }

    override class func tearDown() {
        URLProtocol.unregisterClass(TokenRequestCounterProtocol.self)
        super.tearDown()
    }

    func testValidToken_concurrentCalls_onlyRequestsTokenOnce() async throws {
        TokenRequestCounterProtocol.requestCount = 0
        // 每個測試方法用自己的一份 TDXAuthService 實例（而不是 .shared），
        // 避免測試之間因為共用快取而互相影響。
        let service = TDXAuthService()

        let tokens = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<20 {
                group.addTask { try await service.validToken() }
            }
            var results: [String] = []
            for try await token in group {
                results.append(token)
            }
            return results
        }

        XCTAssertEqual(tokens.count, 20)
        XCTAssertTrue(tokens.allSatisfy { $0 == "test-token" })
        XCTAssertEqual(TokenRequestCounterProtocol.requestCount, 1)
    }

    func testValidToken_subsequentCalls_useCachedToken() async throws {
        TokenRequestCounterProtocol.requestCount = 0
        let service = TDXAuthService()

        _ = try await service.validToken()
        _ = try await service.validToken()
        _ = try await service.validToken()

        XCTAssertEqual(TokenRequestCounterProtocol.requestCount, 1)
    }
}

/// 攔截所有打到 tdx.transportdata.tw 的請求，回傳固定的假 token，
/// 並用一個上鎖保護的計數器記錄實際被呼叫了幾次。
private final class TokenRequestCounterProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _requestCount = 0

    static var requestCount: Int {
        get { lock.lock(); defer { lock.unlock() }; return _requestCount }
        set { lock.lock(); defer { lock.unlock() }; _requestCount = newValue }
    }

    private static let responseBody = Data("""
    {"access_token":"test-token","expires_in":3600,"token_type":"Bearer"}
    """.utf8)

    override nonisolated class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "tdx.transportdata.tw"
    }

    override nonisolated class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override nonisolated func startLoading() {
        Self.requestCount += 1
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.responseBody)
        client?.urlProtocolDidFinishLoading(self)
    }

    override nonisolated func stopLoading() {}
}

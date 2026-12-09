import XCTest
import Foundation
@testable import NCUBus

/// 測試 RecommendationEngine 的核心組合邏輯：
/// 「先找公車、再找對應的鐵路，一小時內接得上才推薦、留轉乘緩衝時間、
/// 同一班公車接得上好幾班鐵路（或反過來）要合併成同一張卡片」。
///
/// 這裡完全不打真的網路：三個資料來源都是假的（Fake），
/// 用 `now` 這個可以注入的時間閉包取代真正的系統時間，
/// 這樣測試結果才不會因為「現在幾點」而每次跑出不一樣的結果。
final class RecommendationEngineTests: XCTestCase {

    // MARK: - Fakes

    private struct FakeBusService: BusDataFetching {
        /// route.id -> 要回傳的資料；沒有放進來的路線視同「今天查不到資料」
        /// （例如 172 今天有開、173 今天沒開，就只放 172 的資料）。
        var routeInfos: [Int: RouteInfo] = [:]

        func fetchEstimateTimes(for route: BusRoute) async throws -> RouteInfo {
            guard let info = routeInfos[route.id] else {
                throw URLError(.badServerResponse)
            }
            return info
        }
    }

    private struct FakeTRAService: TRADataFetching {
        var entries: [TRATimetableEntry] = []

        func fetchTimetable(from origin: RailStation, to destination: RailStation, date: String) async throws -> [TRATimetableEntry] {
            entries
        }
    }

    private struct FakeTHSRService: THSRDataFetching {
        var entries: [THSRTimetableEntry] = []

        func fetchTimetable(from origin: THSRStation, to destination: THSRStation, date: String) async throws -> [THSRTimetableEntry] {
            entries
        }
    }

    // MARK: - 測試資料組裝小工具

    /// 組一個「校內站牌／轉乘站牌」都用固定班表（comeTime）、沒有即時 etas 的
    /// RouteInfo，這是最單純、跟「現在幾點」完全無關的情境。
    private func routeInfo(
        campusComeTime: String,
        hubComeTime: String,
        goBack: Int,
        destinationName: String
    ) -> RouteInfo {
        let campusNode = EstimateTimeNode(
            id: 1, goBack: goBack, comeTime: campusComeTime,
            isSuspended: false, isConstruction: false, isEvent: false,
            isOperationDay: true, etas: []
        )
        let hubNode = EstimateTimeNode(
            id: 2, goBack: goBack, comeTime: hubComeTime,
            isSuspended: false, isConstruction: false, isEvent: false,
            isOperationDay: true, etas: []
        )
        return RouteInfo(
            id: "route",
            departure: "中央大學",
            destination: destinationName,
            estimateTimes: EstimateTimeConnection(edges: [
                EstimateTimeEdge(node: campusNode),
                EstimateTimeEdge(node: hubNode),
            ]),
            stations: StationConnection(edges: [
                StationEdge(node: StationNode(id: 1, name: "中央大學後門")),
                StationEdge(node: StationNode(id: 2, name: destinationName)),
            ])
        )
    }

    private func thsrEntry(trainNo: String, departure: String, arrival: String) -> THSRTimetableEntry {
        THSRTimetableEntry(
            trainInfo: .init(trainNo: trainNo),
            originStopTime: .init(arrivalTime: departure, departureTime: departure),
            destinationStopTime: .init(arrivalTime: arrival, departureTime: arrival)
        )
    }

    private func traEntry(trainNo: String, typeName: String, departure: String, arrival: String) -> TRATimetableEntry {
        TRATimetableEntry(
            trainInfo: .init(trainNo: trainNo, trainTypeName: .init(zhTw: typeName)),
            originStopTime: .init(arrivalTime: departure, departureTime: departure),
            destinationStopTime: .init(arrivalTime: arrival, departureTime: arrival)
        )
    }

    private func fixedNow(hour: Int, minute: Int) -> () -> Date {
        let date = SharedDateFormatters.calendar.date(bySettingHour: hour, minute: minute, second: 0, of: Date())!
        return { date }
    }

    // MARK: - 出發方向（校內 → 台北，高鐵）

    /// 校內出發，172 有開、173 今天沒開（查不到資料）：
    /// 應該只用 172 的班次，配上緩衝時間內接得上的那班高鐵。
    func testRecommend_outbound_pairsSingleBusWithMatchingRail() async throws {
        let bus172 = routeInfo(campusComeTime: "07:00", hubComeTime: "07:20", goBack: BusRoute.route172.outboundGoBack, destinationName: BusRoute.route172.destinationName)

        let engine = RecommendationEngine(
            busService: FakeBusService(routeInfos: [BusRoute.route172.id: bus172]),
            traService: FakeTRAService(),
            thsrService: FakeTHSRService(entries: [
                thsrEntry(trainNo: "0501", departure: "07:30", arrival: "08:00"),
            ]),
            transferBufferMinutes: 5,
            maxConnectionWaitMinutes: 60,
            now: fixedNow(hour: 6, minute: 0)
        )

        let recommendations = try await engine.recommend(from: .campus, to: .taipei, mode: .thsr)

        XCTAssertEqual(recommendations.count, 1)
        let recommendation = try! XCTUnwrap(recommendations.first)
        XCTAssertTrue(recommendation.outbound)
        XCTAssertEqual(recommendation.busLegTitles, ["公車 172"])
        XCTAssertEqual(recommendation.busLegTexts, ["07:00 → 07:20"])
        XCTAssertEqual(recommendation.railLegTitles, ["高鐵 501"])
        XCTAssertEqual(recommendation.railLegTexts, ["07:30 → 08:00"])
    }

    /// 同一班公車如果有兩班高鐵都接得上（例如自強、區間前後腳到站），
    /// 應該合併成同一張卡片的兩個鐵路選項，而不是拆成兩張卡片。
    func testRecommend_outbound_mergesMultipleMatchingRailsIntoOneCard() async throws {
        let bus172 = routeInfo(campusComeTime: "07:00", hubComeTime: "07:20", goBack: BusRoute.route172.outboundGoBack, destinationName: BusRoute.route172.destinationName)

        let engine = RecommendationEngine(
            busService: FakeBusService(routeInfos: [BusRoute.route172.id: bus172]),
            traService: FakeTRAService(),
            thsrService: FakeTHSRService(entries: [
                thsrEntry(trainNo: "0501", departure: "07:40", arrival: "08:10"),
                thsrEntry(trainNo: "0503", departure: "07:30", arrival: "08:00"),
            ]),
            transferBufferMinutes: 5,
            maxConnectionWaitMinutes: 60,
            now: fixedNow(hour: 6, minute: 0)
        )

        let recommendations = try await engine.recommend(from: .campus, to: .taipei, mode: .thsr)

        XCTAssertEqual(recommendations.count, 1)
        let recommendation = try! XCTUnwrap(recommendations.first)
        // 依鐵路發車時間排序，07:30 那班要排在 07:40 前面。
        XCTAssertEqual(recommendation.railLegTitles, ["高鐵 503", "高鐵 501"])
        XCTAssertEqual(recommendation.railLegTexts, ["07:30 → 08:00", "07:40 → 08:10"])
    }

    /// 高鐵班次太晚，超過等待上限（例如公車到站後要等超過 1 小時才有高鐵），
    /// 這種組合不應該被推薦出來。
    func testRecommend_outbound_excludesRailBeyondMaxWait() async throws {
        let bus172 = routeInfo(campusComeTime: "07:00", hubComeTime: "07:20", goBack: BusRoute.route172.outboundGoBack, destinationName: BusRoute.route172.destinationName)

        let engine = RecommendationEngine(
            busService: FakeBusService(routeInfos: [BusRoute.route172.id: bus172]),
            traService: FakeTRAService(),
            thsrService: FakeTHSRService(entries: [
                thsrEntry(trainNo: "0509", departure: "09:00", arrival: "09:30"),
            ]),
            transferBufferMinutes: 5,
            maxConnectionWaitMinutes: 60,
            now: fixedNow(hour: 6, minute: 0)
        )

        let recommendations = try await engine.recommend(from: .campus, to: .taipei, mode: .thsr)

        XCTAssertTrue(recommendations.isEmpty)
    }

    // MARK: - 回程方向（台北 → 校內，台鐵）

    /// 回程方向：先有鐵路抵達中壢，留緩衝時間後才是接得上的那班公車，
    /// 板前後順序（上車站＝轉乘站、下車站＝校內站）跟出發方向相反，
    /// 這個測試就是在驗證這個方向性有沒有算對。
    func testRecommend_inbound_pairsRailWithMatchingBus() async throws {
        let bus132 = routeInfo(campusComeTime: "08:20", hubComeTime: "08:00", goBack: BusRoute.route132.returnGoBack, destinationName: BusRoute.route132.destinationName)

        let engine = RecommendationEngine(
            busService: FakeBusService(routeInfos: [BusRoute.route132.id: bus132]),
            traService: FakeTRAService(entries: [
                traEntry(trainNo: "1234", typeName: "區間", departure: "07:00", arrival: "07:30"),
            ]),
            thsrService: FakeTHSRService(),
            transferBufferMinutes: 5,
            maxConnectionWaitMinutes: 60,
            now: fixedNow(hour: 6, minute: 0)
        )

        let recommendations = try await engine.recommend(from: .taipei, to: .campus, mode: .tra)

        XCTAssertEqual(recommendations.count, 1)
        let recommendation = try! XCTUnwrap(recommendations.first)
        XCTAssertFalse(recommendation.outbound)
        XCTAssertEqual(recommendation.railLegTitles, ["區間 1234"])
        XCTAssertEqual(recommendation.railLegTexts, ["07:00 → 07:30"])
        XCTAssertEqual(recommendation.busLegTitles, ["公車 132"])
        XCTAssertEqual(recommendation.busLegTexts, ["08:00 → 08:20"])
    }

    // MARK: - 邊界情況

    /// 出發地、目的地同時都是校內（或同時都是城市端），沒辦法規劃「公車＋鐵路」
    /// 的轉乘路線，應該直接回傳空陣列，不應該嘗試查資料或當掉。
    func testRecommend_sameCategoryEndpoints_returnsEmpty() async throws {
        let engine = RecommendationEngine(
            busService: FakeBusService(),
            traService: FakeTRAService(),
            thsrService: FakeTHSRService(),
            now: fixedNow(hour: 6, minute: 0)
        )

        let recommendations = try await engine.recommend(from: .campus, to: .campus, mode: .thsr)

        XCTAssertTrue(recommendations.isEmpty)
    }

    /// 所有候選公車路線今天都查不到資料（例如都還沒開始營運或 API 出錯），
    /// 應該回傳空陣列，而不是當掉或回傳奇怪的結果。
    func testRecommend_noBusDataAvailable_returnsEmpty() async throws {
        let engine = RecommendationEngine(
            busService: FakeBusService(routeInfos: [:]),
            traService: FakeTRAService(),
            thsrService: FakeTHSRService(entries: [
                thsrEntry(trainNo: "0501", departure: "07:30", arrival: "08:00"),
            ]),
            now: fixedNow(hour: 6, minute: 0)
        )

        let recommendations = try await engine.recommend(from: .campus, to: .taipei, mode: .thsr)

        XCTAssertTrue(recommendations.isEmpty)
    }
}

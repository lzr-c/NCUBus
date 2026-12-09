import XCTest
@testable import NCUBus

/// MetroTripPlanner 是全案技術含量最高、卻完全沒有測試覆蓋的部分：
/// Dijkstra 找最短路徑、把連續搭車步驟合併成 leg、轉乘秒數的計算，
/// 還有「路徑剛好以轉乘結尾」這種容易寫錯的邊界情況。
/// 這裡用一個小的、跟真實捷運路網無關的合成路網來測試，
/// 這樣測試的意圖清楚、也不會因為之後路網資料更新而跟著變動。
///
/// 合成路網：A - B - C - E - F，B 另外分岔出一條到 D 的支線，
/// C - E 之間是轉乘（isTransfer: true），另外故意加一條 D 直接到 C
/// 但比較慢的邊，用來驗證真的有在挑「花費時間最短」的路徑，而不是
/// 隨便一條可行路徑。
final class MetroTripPlannerTests: XCTestCase {
    private let edges: [MetroTravelEdge] = [
        MetroTravelEdge(from: "A", to: "B", seconds: 100, terminusStationName: "B端", isTransfer: false),
        MetroTravelEdge(from: "B", to: "A", seconds: 100, terminusStationName: "A端", isTransfer: false),
        MetroTravelEdge(from: "B", to: "C", seconds: 100, terminusStationName: "C端", isTransfer: false),
        MetroTravelEdge(from: "C", to: "B", seconds: 100, terminusStationName: "B端", isTransfer: false),
        MetroTravelEdge(from: "B", to: "D", seconds: 50, terminusStationName: "D端", isTransfer: false),
        MetroTravelEdge(from: "D", to: "B", seconds: 50, terminusStationName: "B端", isTransfer: false),
        // D 到 C 還有一條「看起來比較直接」但其實比較慢的邊，
        // 確保 Dijkstra 選的是經過 B 的較快路徑（150 秒），而不是這條（300 秒）。
        MetroTravelEdge(from: "D", to: "C", seconds: 300, terminusStationName: "C端", isTransfer: false),
        MetroTravelEdge(from: "C", to: "D", seconds: 300, terminusStationName: "D端", isTransfer: false),
        MetroTravelEdge(from: "C", to: "E", seconds: 30, terminusStationName: nil, isTransfer: true),
        MetroTravelEdge(from: "E", to: "C", seconds: 30, terminusStationName: nil, isTransfer: true),
        MetroTravelEdge(from: "E", to: "F", seconds: 100, terminusStationName: "F端", isTransfer: false),
        MetroTravelEdge(from: "F", to: "E", seconds: 100, terminusStationName: "E端", isTransfer: false),
    ]

    func testPlan_sameStation_returnsEmptyPlan() {
        let plan = MetroTripPlanner.plan(from: "A", to: "A", graph: edges)
        XCTAssertEqual(plan?.legs.count, 0)
        XCTAssertEqual(plan?.transferSecondsBetweenLegs.count, 0)
    }

    func testPlan_directRoute_isSingleLegWithNoTransfer() throws {
        let plan = try XCTUnwrap(MetroTripPlanner.plan(from: "A", to: "C", graph: edges))
        XCTAssertEqual(plan.legs.count, 1)
        XCTAssertFalse(plan.requiresTransfer)
        XCTAssertEqual(plan.legs[0].boardingStationID, "A")
        XCTAssertEqual(plan.legs[0].alightingStationID, "C")
        XCTAssertEqual(plan.legs[0].rideSeconds, 200)
    }

    func testPlan_throughTransfer_splitsIntoTwoLegs() throws {
        let plan = try XCTUnwrap(MetroTripPlanner.plan(from: "A", to: "F", graph: edges))
        XCTAssertEqual(plan.legs.count, 2)
        XCTAssertEqual(plan.transferSecondsBetweenLegs, [30])
        XCTAssertEqual(plan.legs[0].boardingStationID, "A")
        XCTAssertEqual(plan.legs[0].alightingStationID, "C")
        XCTAssertEqual(plan.legs[1].boardingStationID, "E")
        XCTAssertEqual(plan.legs[1].alightingStationID, "F")
    }

    func testPlan_branchLine_choosesFasterPathOverDirectSlowEdge() throws {
        // D -> C 有兩條路：經過 B 只要 150 秒，或是「直接」但要 300 秒的那條邊。
        // 應該選經過 B 的路徑。
        let plan = try XCTUnwrap(MetroTripPlanner.plan(from: "D", to: "C", graph: edges))
        XCTAssertEqual(plan.legs.count, 1)
        XCTAssertEqual(plan.legs[0].rideSeconds, 150)
        XCTAssertEqual(plan.legs[0].steps.map(\.toStationID), ["B", "C"])
    }

    func testPlan_unreachableStation_returnsNil() {
        // "Z" 完全沒有出現在任何一條邊裡，理論上不連通的情況。
        XCTAssertNil(MetroTripPlanner.plan(from: "A", to: "Z", graph: edges))
    }

    func testPlan_pathEndingOnTransfer_trimsTrailingTransfer() throws {
        // A -> B -> C -> E：最後一步剛好是轉乘（C -> E），終點就是 E，
        // 後面沒有再接著搭車。這種「掛在尾巴、沒有後續 leg」的轉乘
        // 不該被算進 transferSecondsBetweenLegs，也不該讓 requiresTransfer
        // 變成 true——否則畫面會顯示一個沒有意義的轉乘動作。
        let plan = try XCTUnwrap(MetroTripPlanner.plan(from: "A", to: "E", graph: edges))
        XCTAssertEqual(plan.legs.count, 1)
        XCTAssertTrue(plan.transferSecondsBetweenLegs.isEmpty)
        XCTAssertFalse(plan.requiresTransfer)
        XCTAssertEqual(plan.legs[0].alightingStationID, "E")
    }
}

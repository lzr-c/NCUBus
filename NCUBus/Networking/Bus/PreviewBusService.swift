import Foundation

/// 給 SwiftUI Preview（或以後寫測試）用的假資料版本。
///
/// 這個 class 也遵守 BusDataFetching，所以 ContentView 完全不用知道
/// 現在用的到底是「真的打網路」的 BusService，還是這個假資料版本——
/// 這就是多型（Polymorphism）：同一個介面，不同實作可以互相替換。
final class PreviewBusService: BusDataFetching {

    /// 不管查哪條路線，都回傳同一組固定的假資料，方便畫面預覽
    func fetchEstimateTimes(for route: BusRoute) async throws -> RouteInfo {
        RouteInfo(
            id: "\(route.id)",
            departure: "中央大學",
            destination: "高鐵桃園站",
            estimateTimes: EstimateTimeConnection(edges: [
                EstimateTimeEdge(node: EstimateTimeNode(
                    id: 1,
                    goBack: 1,
                    comeTime: "18:05",
                    isSuspended: false,
                    isConstruction: false,
                    isEvent: false,
                    isOperationDay: true,
                    etas: [EtaDetail(busId: "KKA-0000", etaTime: 3, isLast: false)] // 3 分鐘後（假資料）
                )),
                EstimateTimeEdge(node: EstimateTimeNode(
                    id: 2,
                    goBack: 1,
                    comeTime: "18:20",
                    isSuspended: true,
                    isConstruction: false,
                    isEvent: false,
                    isOperationDay: true,
                    etas: []
                )),
            ]),
            stations: StationConnection(edges: [
                StationEdge(node: StationNode(id: 1, name: "中央大學正門（預覽假資料）")),
                StationEdge(node: StationNode(id: 2, name: "高鐵桃園站（預覽假資料）")),
            ])
        )
    }

    /// 固定回傳一組假的固定時刻表，方便預覽「時刻表」畫面。
    func fetchDailySchedule(for route: BusRoute, date: String) async throws -> DailyBusSchedule {
        DailyBusSchedule(
            departureTimes: [
                DailyBusSchedule.DepartureTime(goBack: route.outboundGoBack, time: "08:00"),
                DailyBusSchedule.DepartureTime(goBack: route.outboundGoBack, time: "10:00"),
                DailyBusSchedule.DepartureTime(goBack: route.returnGoBack, time: "08:30"),
                DailyBusSchedule.DepartureTime(goBack: route.returnGoBack, time: "10:30"),
            ],
            headwayRanges: []
        )
    }
}

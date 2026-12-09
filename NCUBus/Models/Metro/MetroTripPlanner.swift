import Foundation

/// 路徑裡的其中一段：可能是「搭一段車」，也可能是「換一條線的轉乘」。
/// 連續好幾段「搭車」如果中間沒有轉乘，其實是同一輛車一路搭下去，
/// 只需要在第一段的起點等一次車；轉乘之後才需要重新等下一班車，
/// 所以 MetroTripPlan 額外提供 `legs`，把這些「搭車段落」先幫忙分組好。
struct MetroTripStep {
    let fromStationID: String
    let toStationID: String
    let seconds: Int
    /// 搭這段車的方向最終會到哪一站——用來對照即時到站看板的「目的地」欄位，
    /// 找出「往這個方向的下一班車」還要等多久。轉乘段（isTransfer）沒有這個資訊。
    let terminusStationName: String?
    let isTransfer: Bool
}

/// 一段連續的「搭車」路程：中間不用換車，只需要在起點等一班車。
struct MetroTripLeg {
    let steps: [MetroTripStep]

    var boardingStationID: String { steps[0].fromStationID }
    var alightingStationID: String { steps.last!.toStationID }
    var terminusStationName: String? { steps[0].terminusStationName }
    var rideSeconds: Int { steps.reduce(0) { $0 + $1.seconds } }
}

/// 起點到終點的完整路徑：幾個「搭車段落」，中間穿插轉乘。
struct MetroTripPlan {
    let legs: [MetroTripLeg]
    /// 轉乘所花的時間（走路、等紅綠燈之類的粗估值），legs 之間各一筆。
    let transferSecondsBetweenLegs: [Int]

    var requiresTransfer: Bool { !transferSecondsBetweenLegs.isEmpty }
}

/// 在整個捷運路網圖（MetroTravelGraph）裡，用 Dijkstra 演算法算出
/// 兩站之間「花費時間最短」的路徑。
///
/// 這是純粹的圖論演算法，不牽涉任何網路請求，所以拆成獨立的型別、
/// 完全可以脫離 UI 單獨測試——跟 RecommendationEngine 裡的
/// groupByConnection（用並查集合併連通元件）是同樣的精神：
/// 圖論邏輯自己一個型別，呼叫端不用管演算法細節。
enum MetroTripPlanner {
    private struct Edge {
        let to: String
        let seconds: Int
        let terminusStationName: String?
        let isTransfer: Bool
    }

    /// 算出從 origin 到 destination 最快的路徑；如果兩站之間根本不連通
    /// （理論上台北捷運路網是一整片連通的，不應該發生），回傳 nil。
    static func plan(from origin: String, to destination: String, graph: [MetroTravelEdge] = MetroTravelGraph.edges) -> MetroTripPlan? {
        if origin == destination {
            return MetroTripPlan(legs: [], transferSecondsBetweenLegs: [])
        }

        var adjacency: [String: [Edge]] = [:]
        for edge in graph {
            adjacency[edge.from, default: []].append(
                Edge(to: edge.to, seconds: edge.seconds, terminusStationName: edge.terminusStationName, isTransfer: edge.isTransfer)
            )
        }

        // 標準 Dijkstra：因為整個路網只有一百多個節點、幾百條邊，
        // 用「每次線性掃描找目前最小值」就已經夠快，不需要另外寫一個 heap。
        // 掃描時直接跳過已拜訪的節點、邊掃邊比較最小值，不用像
        // `distance.filter{...}.min(by:)` 那樣每一輪都先產生一份新的
        // 過濾後陣列——結果完全一樣，但每一輪省下一次多餘的記憶體配置。
        var distance: [String: Int] = [origin: 0]
        var previousEdge: [String: (from: String, edge: Edge)] = [:]
        var visited: Set<String> = []

        while true {
            var current: String?
            var currentDistance = Int.max
            for (node, nodeDistance) in distance where !visited.contains(node) {
                if nodeDistance < currentDistance {
                    current = node
                    currentDistance = nodeDistance
                }
            }

            guard let current else {
                break
            }

            if current == destination { break }
            visited.insert(current)

            for edge in adjacency[current] ?? [] {
                let candidate = distance[current]! + edge.seconds
                if candidate < (distance[edge.to] ?? Int.max) {
                    distance[edge.to] = candidate
                    previousEdge[edge.to] = (current, edge)
                }
            }
        }

        guard distance[destination] != nil else { return nil }

        // 從終點沿著 previousEdge 往回走，重建出完整路徑，再反過來變成正向順序。
        var steps: [MetroTripStep] = []
        var node = destination
        while let (from, edge) = previousEdge[node] {
            steps.append(MetroTripStep(
                fromStationID: from,
                toStationID: node,
                seconds: edge.seconds,
                terminusStationName: edge.terminusStationName,
                isTransfer: edge.isTransfer
            ))
            node = from
        }
        steps.reverse()

        // 把連續的「搭車」步驟合併成一個 leg，遇到轉乘步驟就切開、
        // 並且把轉乘本身的秒數另外記起來（它不屬於任何一個 leg）。
        var legs: [MetroTripLeg] = []
        var transferSeconds: [Int] = []
        var currentLegSteps: [MetroTripStep] = []

        for step in steps {
            if step.isTransfer {
                if !currentLegSteps.isEmpty {
                    legs.append(MetroTripLeg(steps: currentLegSteps))
                    currentLegSteps = []
                }
                transferSeconds.append(step.seconds)
            } else {
                currentLegSteps.append(step)
            }
        }
        if !currentLegSteps.isEmpty {
            legs.append(MetroTripLeg(steps: currentLegSteps))
        }

        // transferSeconds 應該永遠代表「兩個搭車段落之間」的轉乘，數量要是
        // legs.count - 1。但終點如果剛好是另一條線的同名轉乘站（例如兩個
        // 不同代碼、但都叫「台北車站」的節點），路徑最後一步可能剛好是一次
        // 「轉乘」，後面卻沒有再接著搭車——這種掛在尾巴、沒有後續 leg 的
        // 轉乘，不是真的「兩段之間」的轉乘，不該顯示、也不該算進總時間。
        let meaningfulTransferCount = max(0, legs.count - 1)
        let trimmedTransferSeconds = Array(transferSeconds.prefix(meaningfulTransferCount))

        return MetroTripPlan(legs: legs, transferSecondsBetweenLegs: trimmedTransferSeconds)
    }
}

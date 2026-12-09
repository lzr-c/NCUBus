import Foundation

/// 把「校內站牌 ↔ 台北／南港」拆成「公車」+「高鐵或台鐵」兩段分別查詢，
/// 再組合成幾條建議路線。
///
/// 公車班次很少、鐵路班次很多，所以兩個方向都是以「公車」為主軸：
/// 公車顯示確定的 1 班，鐵路顯示這班公車一小時內接得上的最多 2 個選項
/// （同一班公車如果有不只一班鐵路接得上，合併成同一張卡片，
/// 不會同一班公車重複出現好幾次）。
///
/// 高鐵模式優先走 172 接駁到高鐵桃園站，172 今天沒開就改看 173；
/// 台鐵模式優先走 132 接駁到中壢，132 今天沒開就改看 133。
///
/// 只支援查詢「今天」：公車那一段用的 ebus API 沒有日期參數，
/// 只能查到「現在」的即時動態跟固定班表，沒辦法真的查未來某一天的公車班次，
/// 所以推薦功能不開放選日期，避免顯示不準確的公車時間。
struct RecommendationEngine {
    private let busService: BusDataFetching
    private let traService: TRADataFetching
    private let thsrService: THSRDataFetching

    /// 轉乘至少要留的緩衝時間（分鐘），使用者可以在設定頁調整，預設 5 分鐘。
    private let transferBufferMinutes: Int
    /// 願意接受的轉乘等待上限（分鐘），使用者可以在設定頁調整，預設 60 分鐘。
    private let maxConnectionWaitMinutes: Int
    /// 「現在」是幾點——預設用真正的系統時間，但可以在測試裡換成固定時間，
    /// 這樣測試才不會因為「現在幾點」不同而跑出不一樣的結果。
    private let now: () -> Date

    init(
        busService: BusDataFetching = BusService(),
        traService: TRADataFetching = TRAService(),
        thsrService: THSRDataFetching = THSRService(),
        transferBufferMinutes: Int = 5,
        maxConnectionWaitMinutes: Int = 60,
        now: @escaping () -> Date = Date.init
    ) {
        self.busService = busService
        self.traService = traService
        self.thsrService = thsrService
        self.transferBufferMinutes = transferBufferMinutes
        self.maxConnectionWaitMinutes = maxConnectionWaitMinutes
        self.now = now
    }

    /// 換乘用的公車路線：高鐵模式接駁到高鐵桃園站，台鐵模式接駁到中壢。
    /// 給一個順序清單而不是單一路線，是因為 172/132 今天可能剛好沒有營運
    /// （例如假日縮班），這時候應該退而求其次改看 173/133，而不是直接放棄推薦。
    private func candidateBusRoutes(for mode: TransitMode) -> [BusRoute] {
        mode == .thsr ? [.route172, .route173] : [.route132, .route133]
    }

    private func traStation(for point: RecommendationPoint) -> RailStation? {
        switch point {
        case .taipei: return .taipei
        case .nangang: return .nangang
        case .campus: return nil
        }
    }

    private func thsrStation(for point: RecommendationPoint) -> THSRStation? {
        switch point {
        case .taipei: return .taipei
        case .nangang: return .nangang
        case .campus: return nil
        }
    }

    private var todayString: String {
        SharedDateFormatters.apiDate.string(from: now())
    }

    /// 選「中央大學」時，優先用後門的資料；後門那天／那個方向如果查不到，
    /// 才退而求其次改用警衛室的資料。這個順序只在這裡用到，
    /// 所以不需要出現在 RecommendationPoint 裡。
    private let preferredCampusStopNames = ["中央大學後門", "中央大學警衛室"]

    // MARK: - 常數

    /// 同一段銜接（一站的即時倒數、一班公車能接的鐵路班次、卡片裡的公車/鐵路選項）
    /// 最多列出幾筆，太多反而會洗版、增加使用者比較的負擔。
    private static let maxOptionsPerConnection = 2
    /// 最多同時顯示幾張推薦卡片。
    private static let maxRecommendationCards = 5

    /// 算出「校內 → 台北/南港」或「台北/南港 → 校內」的建議路線（最多 5 條）。
    /// 兩邊選點必須一個是校內、一個是台北或南港，否則沒辦法規劃轉乘路線，回傳空陣列。
    func recommend(from origin: RecommendationPoint, to destination: RecommendationPoint, mode: TransitMode) async throws -> [RouteRecommendation] {
        guard origin.isCampus != destination.isCampus else {
            return []
        }

        let outbound = origin.isCampus
        let cityPoint = outbound ? destination : origin

        // 公車、鐵路是兩個互不相依的資料來源，一起平行查，不用先等公車查完
        // 才去查鐵路——這樣整體等待時間大約是兩者較慢的那一個，而不是加總。
        //
        // 172、173（或 132、133）都有開的時候，公車到站時間不一定 172 比較快，
        // 所以不是「先試到哪條就用哪條」，而是把兩條路線今天的班次都收集起來，
        // 依時間排序後由近到遠取用。
        async let busDeparturesRequest = allBusDepartures(outbound: outbound, mode: mode)

        let railLegs: [RailLeg]
        switch mode {
        case .thsr:
            guard let cityStation = thsrStation(for: cityPoint) else { return [] }
            let (railFrom, railTo) = outbound ? (THSRStation.taoyuan, cityStation) : (cityStation, THSRStation.taoyuan)
            let entries = try await thsrService.fetchTimetable(from: railFrom, to: railTo, date: todayString)
            railLegs = entries.map {
                RailLeg(departure: $0.originStopTime.departureTime,
                        arrival: $0.destinationStopTime.arrivalTime,
                        label: "高鐵 \($0.trainInfo.displayTrainNo)")
            }
        case .tra:
            guard let cityStation = traStation(for: cityPoint) else { return [] }
            let (railFrom, railTo) = outbound ? (RailStation.zhongli, cityStation) : (cityStation, RailStation.zhongli)
            let entries = try await traService.fetchTimetable(from: railFrom, to: railTo, date: todayString)
            railLegs = entries.map {
                RailLeg(departure: $0.originStopTime.departureTime,
                        arrival: $0.destinationStopTime.arrivalTime,
                        label: "\($0.trainInfo.displayTypeName) \($0.trainInfo.trainNo)")
            }
        }

        // 鐵路 API 若失敗（網路、TDX 認證、解碼），讓錯誤往外拋，
        // 交給呼叫端（RecommendationView）分辨「真的沒車」跟「查詢失敗」，
        // 不要在這裡吞掉錯誤、一律回傳空陣列。
        return buildRecommendations(outbound: outbound, busDepartures: await busDeparturesRequest, railLegs: railLegs)
    }

    // MARK: - 收集今天的公車班次

    /// 一個站牌、一個時間點：給使用者看的文字（HH:mm 或「即將進站」），
    /// 以及換算成「今天從 00:00 算起的第幾分鐘」，方便排序跟互相比較。
    private struct BusTimePoint {
        let displayText: String
        let absoluteMinutes: Int?
    }

    /// 一班具體的公車：屬於哪條路線、從校內站牌出發的時間點，
    /// 以及（依同一條路線發車先後順序推算出來的）抵達轉乘站的時間點。
    private struct BusDeparture {
        let route: BusRoute
        let departure: BusTimePoint
        let arrival: BusTimePoint
    }

    /// 把 candidateBusRoutes(for:) 裡「今天有營運」的路線，各自查到的公車班次
    /// （每條路線最多取它接下來的幾班）全部收集起來，依時間排序、由近到遠。
    /// 全部路線今天都沒開、或都查不到站牌資料時回傳空陣列。
    private func allBusDepartures(outbound: Bool, mode: TransitMode) async -> [BusDeparture] {
        let routes = candidateBusRoutes(for: mode)

        // 每條候選路線都要各自打一次公車 API，彼此完全獨立，一起平行查
        // 比一條一條依序查快很多。candidateBusRoutes 目前固定回傳兩條路線，
        // 用 async let 讓兩個查詢同時發出去；萬一以後改成別的路線數量，
        // 退回依序查詢，結果還是完全正確，只是少了平行的效能好處。
        let combined: [BusDeparture]
        if routes.count == 2 {
            async let first = departures(for: routes[0], outbound: outbound)
            async let second = departures(for: routes[1], outbound: outbound)
            combined = await first + second
        } else {
            var collected: [BusDeparture] = []
            for route in routes {
                collected.append(contentsOf: await departures(for: route, outbound: outbound))
            }
            combined = collected
        }

        // 依「還要等幾分鐘」排序，查不到明確時間的排最後面。
        return combined.sorted { lhs, rhs in
            switch (lhs.departure.absoluteMinutes, rhs.departure.absoluteMinutes) {
            case let (l?, r?): return l < r
            case (nil, nil): return false
            case (nil, _): return false
            case (_, nil): return true
            }
        }
    }

    /// 單一條路線今天查得到的公車班次；這條路線今天沒開、或查不到站牌資料時回傳空陣列。
    private func departures(for route: BusRoute, outbound: Bool) async -> [BusDeparture] {
        guard let routeInfo = try? await busService.fetchEstimateTimes(for: route) else {
            return []
        }

        var departures: [BusDeparture] = []
        let busGoBack = outbound ? route.outboundGoBack : route.returnGoBack
        let nodesInDirection = routeInfo.estimateTimes.edges
            .map { $0.node }
            .filter { $0.goBack == busGoBack }

        func stationName(_ id: Int) -> String {
            routeInfo.stations.edges.first { $0.node.id == id }?.node.name ?? ""
        }

        // 依優先順序找第一個「查得到資料」的校內站牌，而不是只認死一個站名。
        let campusNode = preferredCampusStopNames
            .compactMap { name in nodesInDirection.first(where: { stationName($0.id) == name }) }
            .first

        guard let campusNode,
              let hubNode = nodesInDirection.first(where: { stationName($0.id).contains(route.destinationName) })
        else {
            return departures
        }

        // 公車今天整天沒有營運（例如假日縮班），這條路線今天就走不通，
        // 與其顯示一條「公車：今日未營運」誤導使用者，不如跳過、改看另一條路線。
        guard campusNode.isOperationDay, hubNode.isOperationDay else {
            return departures
        }

        // 校內出發是「校內站牌上車、轉乘站牌下車」；從台北/南港回校方向剛好相反，
        // 是「轉乘站牌（高鐵桃園站/中壢）上車、校內站牌下車」。
        // 之前沒分方向，回程時把「校內站牌的時間」當成上車時間、
        // 「轉乘站牌的時間」當成下車時間，兩個剛好裝反了，
        // 才會出現「13:38 上車 → 13:20 下車」這種下車比上車還早的怪時間。
        let boardingNode = outbound ? campusNode : hubNode
        let alightingNode = outbound ? hubNode : campusNode

        // 上車站、下車站各自最多取幾個時間點；同一條路線的公車先後順序不會變，
        // 所以上車站第 i 班，大致對應下車站第 i 班先抵達——沒有專門的「行車時間」
        // 資料可以用，這是在即時到站資訊之下最接近的估計方式。
        let boardingPoints = timePoints(node: boardingNode)
        let alightingPoints = timePoints(node: alightingNode)

        for (index, boardingPoint) in boardingPoints.enumerated() {
            let alightingPoint = index < alightingPoints.count ? alightingPoints[index] : alightingPoints.last

            // 上、下車站各自查到的時間點，理論上該同一班車前後腳，下車一定要晚於上車；
            // 但上車站、下車站常常不是在講同一班車——例如上車站看到的是「還沒發車、
            // 只有排定時間」的下一班車，下車站看到的卻是「已經在路上、即時 GPS」
            // 的另一班（更早發車、快到站的）車，兩邊硬湊在一起會出現
            // 「下車比上車還早」這種不合理結果。
            if let alightingPoint,
               let boardingMinutes = boardingPoint.absoluteMinutes,
               let alightingMinutes = alightingPoint.absoluteMinutes,
               alightingMinutes >= boardingMinutes {
                departures.append(BusDeparture(route: route, departure: boardingPoint, arrival: alightingPoint))
                continue
            }

            // 配不出合理先後順序時，不要直接放棄下車時間——同一份資料裡，
            // 還沒被即時 GPS 追蹤到（也就是還顯示排定時間、不是「即將進站」
            // 這種即時倒數格式）的其他站牌之間，仍然屬於同一班車、同一份時刻表，
            // 站與站的時間差可以拿來反推這條路線「現在大概的行車步調」，
            // 再乘上上車站到下車站中間隔了幾站，估算出下車時間。
            if let boardingMinutes = boardingPoint.absoluteMinutes,
               let travelMinutes = estimatedTravelMinutes(
                   boardingNode: boardingNode,
                   alightingNode: alightingNode,
                   nodesInDirection: nodesInDirection
               ) {
                let estimatedAlightingMinutes = boardingMinutes + travelMinutes
                let estimatedAlightingPoint = BusTimePoint(
                    displayText: ClockTime.timeString(fromMinutes: estimatedAlightingMinutes),
                    absoluteMinutes: estimatedAlightingMinutes
                )
                departures.append(BusDeparture(route: route, departure: boardingPoint, arrival: estimatedAlightingPoint))
            } else {
                // 連反推行車步調都做不到（例如同一份資料裡，扣掉即時 GPS 追蹤到的
                // 那幾站，剩下的排定時間彼此都一樣或不足兩站可以比較），
                // 寧可只顯示上車時間，不要顯示猜錯的下車時間。
                departures.append(BusDeparture(route: route, departure: boardingPoint, arrival: BusTimePoint(displayText: "", absoluteMinutes: nil)))
            }
        }

        // 到這裡為止，departures 只有「即時動態」查得到的那幾班（通常是路上
        // 唯一一輛車，最多兩筆）。今天接下來還有的班次，即時動態完全不知道，
        // 但現在已經有「完整時刻表」這支 API 可以查——把它們也加進來，
        // 推薦才不會因為即時動態剛好沒有資料，就只給使用者一個時段的選擇。
        let scheduled = await scheduledDepartures(
            route: route,
            outbound: outbound,
            boardingGoBack: busGoBack,
            alreadyKnown: departures
        )
        departures.append(contentsOf: scheduled)

        return departures
    }

    /// 同一條路線、同一個方向會查到「這一站接下來哪一班車最近」的資料，
    /// 各站彼此獨立判斷——當路線上已經有一班車正在路上時，離那班車近的站
    /// 會顯示它的即時 GPS 倒數（"6分"、"即將進站"），還沒被那班車經過的站
    /// 則會顯示「下一班（更晚的那班）」的排定時間（"HH:mm"）。這裡只留
    /// 「排定時間」格式的站（用 ClockTime.minutes 判斷解析不解析得出來，
    /// 解析不出來就代表是即時倒數格式），因為只有這些站彼此之間才確定是
    /// 同一班車、同一份時刻表，時間差才有意義；即時倒數的站可能屬於
    /// 完全不同的一班車，混進來算會失真。
    ///
    /// 算出「平均每站要花幾分鐘」之後，乘上「上車站到下車站中間隔了幾站」，
    /// 就是這條路線「現在大概的行車步調」推算出來的車程分鐘數。
    /// 資料不夠（能比較的排定時間站不到兩站，或上車站在下車站之後）時回傳 nil，
    /// 呼叫端會維持原本「只顯示上車時間」的做法，不會顯示用猜的下車時間。
    private func estimatedTravelMinutes(
        boardingNode: EstimateTimeNode,
        alightingNode: EstimateTimeNode,
        nodesInDirection: [EstimateTimeNode]
    ) -> Int? {
        let scheduledNodes = nodesInDirection.filter { ClockTime.minutes(from: $0.comeTime) != nil }

        var totalMinutes = 0
        var totalStops = 0
        for (previous, next) in zip(scheduledNodes, scheduledNodes.dropFirst()) {
            guard let previousMinutes = ClockTime.minutes(from: previous.comeTime),
                  let nextMinutes = ClockTime.minutes(from: next.comeTime),
                  nextMinutes >= previousMinutes
            else { continue }
            totalMinutes += nextMinutes - previousMinutes
            totalStops += 1
        }
        guard totalStops > 0 else { return nil }
        let averageMinutesPerStop = Double(totalMinutes) / Double(totalStops)

        guard let boardingIndex = nodesInDirection.firstIndex(where: { $0.id == boardingNode.id }),
              let alightingIndex = nodesInDirection.firstIndex(where: { $0.id == alightingNode.id }),
              alightingIndex > boardingIndex
        else { return nil }

        return Int((Double(alightingIndex - boardingIndex) * averageMinutesPerStop).rounded())
    }

    /// 用完整時刻表補上「即時動態」沒涵蓋到的今天剩餘班次。
    ///
    /// 回程（轉乘站 → 校內）：時刻表上的時間本來就是「從轉乘站發車」的時間，
    /// 推薦邏輯比對的也剛好是這個時間，不需要額外推算什麼，可以直接用。
    ///
    /// 去程（校內 → 轉乘站）：推薦邏輯比對的是「抵達轉乘站」的時間，
    /// 但時刻表只有「從校內發車」的時間，沒有車程資料。這裡用即時動態那幾筆
    /// 「上車→下車」都查得到的資料，反推出這條路線目前大概的車程，
    /// 套用在其他時段上——會有一點誤差（沒算到路況、尖離峰差異），
    /// 但比完全沒有預估、只能顯示「上車時間」有用。如果今天完全沒有即時動態
    /// 資料可以拿來估算車程，寧可不多顯示這些時段，也不要顯示用猜的到站時間。
    private func scheduledDepartures(
        route: BusRoute,
        outbound: Bool,
        boardingGoBack: Int,
        alreadyKnown: [BusDeparture]
    ) async -> [BusDeparture] {
        guard let schedule = try? await busService.fetchDailySchedule(for: route, date: todayString) else {
            return []
        }

        let travelMinutes: Int?
        if outbound {
            travelMinutes = alreadyKnown.lazy.compactMap { departure -> Int? in
                guard let boardMinutes = departure.departure.absoluteMinutes,
                      let alightMinutes = departure.arrival.absoluteMinutes,
                      alightMinutes >= boardMinutes
                else { return nil }
                return alightMinutes - boardMinutes
            }.first
            // 沒有任何一筆可信的「上車→下車」資料能拿來估算車程，
            // 就不要猜，維持現狀只顯示即時動態查得到的那幾班。
            guard travelMinutes != nil else { return [] }
        } else {
            // 回程不需要推算車程，這個值用不到。
            travelMinutes = nil
        }

        let currentTotalMinutes = currentMinutes()
        // 時間差在 2 分鐘以內就視為即時動態已經顯示過的同一班車，不要重複列出來。
        let knownMinutes = alreadyKnown.compactMap { $0.departure.absoluteMinutes }

        return schedule.departureTimes(goBack: boardingGoBack)
            .compactMap { time -> BusDeparture? in
                guard let minutes = ClockTime.minutes(from: time), minutes >= currentTotalMinutes else { return nil }
                guard !knownMinutes.contains(where: { abs($0 - minutes) <= 2 }) else { return nil }

                let boardingPoint = BusTimePoint(displayText: time, absoluteMinutes: minutes)
                let alightingPoint: BusTimePoint
                if outbound, let travelMinutes {
                    let alightingMinutes = minutes + travelMinutes
                    alightingPoint = BusTimePoint(displayText: ClockTime.timeString(fromMinutes: alightingMinutes), absoluteMinutes: alightingMinutes)
                } else {
                    // 回程本來就不需要下車時間就能比對鐵路班次，車程未知，不顯示。
                    alightingPoint = BusTimePoint(displayText: "", absoluteMinutes: nil)
                }
                return BusDeparture(route: route, departure: boardingPoint, arrival: alightingPoint)
            }
    }

    /// 一個站牌可能同時有好幾班公車在路上（etas 陣列），這裡最多取它的頭幾班；
    /// 如果沒有即時資料，退而求其次用固定班表的下一班（comeTime）當作唯一一個時間點。
    private func timePoints(node: EstimateTimeNode) -> [BusTimePoint] {
        if !node.etas.isEmpty {
            // eta.etaTime 的單位是「分」不是「秒」，跟 ContentView 那邊即時看板
            // 用到的是同一個欄位、同一個單位，這裡也要用分鐘而不是秒數去加。
            return node.etas.prefix(Self.maxOptionsPerConnection).map { eta in
                let arrivalDate = now().addingTimeInterval(TimeInterval(eta.etaTime * 60))
                let calendar = SharedDateFormatters.calendar
                let minutes = calendar.component(.hour, from: arrivalDate) * 60 + calendar.component(.minute, from: arrivalDate)
                let displayText = eta.etaTime <= 0 ? "即將進站" : SharedDateFormatters.clockTime.string(from: arrivalDate)
                return BusTimePoint(displayText: displayText, absoluteMinutes: minutes)
            }
        } else if !node.comeTime.isEmpty {
            return [BusTimePoint(displayText: node.comeTime, absoluteMinutes: ClockTime.minutes(from: node.comeTime))]
        } else {
            return []
        }
    }

    private func minutesFromHHmm(_ time: String) -> Int? {
        ClockTime.minutes(from: time)
    }

    private func currentMinutes() -> Int {
        let calendar = SharedDateFormatters.calendar
        let current = now()
        return calendar.component(.hour, from: current) * 60 + calendar.component(.minute, from: current)
    }

    /// 讓 minutes 落在跟 reference 同一個連續時間軸上，處理跨午夜的班次比對。
    ///
    /// buildRecommendations 裡的 deadline 比對原本直接拿「當天 00:00 起算的分鐘數」
    /// 相減比較，深夜／凌晨接駁（例如末班公車 23:50 到站，接上隔天 00:10 的鐵路）
    /// 會因為 00:10 換算成 10、比 1435 小很多，被誤判成「接不上」而漏掉，
    /// 即使實際上是接得上的。這裡在 minutes、minutes+24h、minutes-24h 三個候選值
    /// 裡，取離 reference 最近的一個，讓跨午夜的班次也能正確比較。
    private func normalizedMinutes(_ minutes: Int, near reference: Int) -> Int {
        let candidates = [minutes, minutes + 24 * 60, minutes - 24 * 60]
        return candidates.min { abs($0 - reference) < abs($1 - reference) }!
    }

    // MARK: - 組合邏輯

    private struct RailLeg {
        let departure: String
        let arrival: String
        let label: String
    }

    private func busLegTitle(for departure: BusDeparture) -> String {
        "公車 \(departure.route.displayName)"
    }

    /// 把一班公車格式化成「HH:mm → HH:mm」——跟高鐵/台鐵那一段同樣的格式；
    /// 抵達時間算不出來的話，就只顯示出發時間。
    private func busLegText(for departure: BusDeparture) -> String {
        guard departure.arrival.absoluteMinutes != nil else {
            return departure.departure.displayText
        }
        return "\(departure.departure.displayText) → \(departure.arrival.displayText)"
    }

    /// 一組「公車＋鐵路」互相搭配得上的組合：可能是 1 班公車配好幾班鐵路
    /// （例如自強號、區間車剛好前後腳到，都能接同一班公車），
    /// 也可能是好幾班公車都能接同一班鐵路——這兩種狀況不衝突，可以同時發生，
    /// 所以不是「以公車為主」或「以鐵路為主」二選一，而是用「連通元件」的方式：
    /// 只要兩班車（不管是公車或鐵路）曾經互相搭配得上，就會被歸進同一組，
    /// 一起顯示在同一張卡片裡。
    private struct ConnectionGroup {
        var buses: [BusDeparture] = []
        var rails: [RailLeg] = []
    }

    /// 把「公車→鐵路」的配對關係（用一個或多個 for 迴圈算出來的候選配對）
    /// 合併成幾組連通元件。用簡單的並查集（union-find）實作：
    /// 公車、鐵路各自當一個節點，只要出現在同一筆配對裡就 union 起來，
    /// 最後屬於同一個 root 的公車、鐵路，就是同一組。
    private func groupByConnection(pairs: [(bus: BusDeparture, rail: RailLeg)]) -> [ConnectionGroup] {
        func busKey(_ bus: BusDeparture) -> String {
            "bus_\(bus.route.id)_\(bus.departure.absoluteMinutes.map(String.init) ?? bus.departure.displayText)"
        }
        func railKey(_ rail: RailLeg) -> String {
            "rail_\(rail.label)_\(rail.departure)_\(rail.arrival)"
        }

        var parent: [String: String] = [:]
        func find(_ x: String) -> String {
            var current = x
            while let p = parent[current], p != current { current = p }
            parent[x] = current // 路徑壓縮
            return current
        }
        func union(_ a: String, _ b: String) {
            let rootA = find(a), rootB = find(b)
            if rootA != rootB { parent[rootA] = rootB }
        }

        var busByKey: [String: BusDeparture] = [:]
        var railByKey: [String: RailLeg] = [:]
        var keyOrder: [String] = []

        for pair in pairs {
            let bKey = busKey(pair.bus)
            let rKey = railKey(pair.rail)
            if busByKey[bKey] == nil {
                busByKey[bKey] = pair.bus
                parent[bKey] = bKey
                keyOrder.append(bKey)
            }
            if railByKey[rKey] == nil {
                railByKey[rKey] = pair.rail
                parent[rKey] = rKey
                keyOrder.append(rKey)
            }
            union(bKey, rKey)
        }

        var groupsByRoot: [String: ConnectionGroup] = [:]
        var rootOrder: [String] = []
        for key in keyOrder {
            let root = find(key)
            if groupsByRoot[root] == nil {
                groupsByRoot[root] = ConnectionGroup()
                rootOrder.append(root)
            }
            if let bus = busByKey[key] {
                groupsByRoot[root]!.buses.append(bus)
            }
            if let rail = railByKey[key] {
                groupsByRoot[root]!.rails.append(rail)
            }
        }
        return rootOrder.compactMap { groupsByRoot[$0] }
    }

    /// 校內出發：先搭公車、下車後再接鐵路；從台北/南港回校則相反。
    /// 不管哪個方向，都是先算出「留了轉乘緩衝時間、一小時內」互相搭配得上的
    /// 公車、鐵路配對，再用 groupByConnection 合併成幾組——公車、鐵路都各自
    /// 最多顯示 2 個選項，依時間排序、取最接近的。
    private func buildRecommendations(outbound: Bool, busDepartures: [BusDeparture], railLegs: [RailLeg]) -> [RouteRecommendation] {
        let now = currentMinutes()
        let upcomingRail = railLegs.filter { leg in
            let referenceTime = outbound ? leg.departure : leg.arrival
            guard let minutes = minutesFromHHmm(referenceTime) else { return true }
            return minutes >= now
        }

        var pairs: [(bus: BusDeparture, rail: RailLeg)] = []
        for bus in busDepartures {
            let boardOrAlightMinutes = outbound ? bus.arrival.absoluteMinutes : bus.departure.absoluteMinutes
            guard let referenceMinutes = boardOrAlightMinutes else { continue }

            let matchingRail: [RailLeg]
            if outbound {
                // 公車抵達轉乘站、留了緩衝時間之後，一小時內出發的鐵路。
                let deadline = referenceMinutes + transferBufferMinutes
                matchingRail = upcomingRail
                    .filter { leg in
                        guard let railMinutesRaw = minutesFromHHmm(leg.departure) else { return false }
                        let railMinutes = normalizedMinutes(railMinutesRaw, near: deadline)
                        return railMinutes >= deadline && railMinutes <= deadline + maxConnectionWaitMinutes
                    }
                    .sorted { lhs, rhs in
                        guard let l = minutesFromHHmm(lhs.departure), let r = minutesFromHHmm(rhs.departure) else { return false }
                        return normalizedMinutes(l, near: deadline) < normalizedMinutes(r, near: deadline)
                    }
            } else {
                // 公車發車前留了緩衝時間，一小時內抵達的鐵路。
                let deadline = referenceMinutes - transferBufferMinutes
                matchingRail = upcomingRail
                    .filter { leg in
                        guard let railMinutesRaw = minutesFromHHmm(leg.arrival) else { return false }
                        let railMinutes = normalizedMinutes(railMinutesRaw, near: deadline)
                        return railMinutes <= deadline && railMinutes >= deadline - maxConnectionWaitMinutes
                    }
                    .sorted { lhs, rhs in
                        guard let l = minutesFromHHmm(lhs.arrival), let r = minutesFromHHmm(rhs.arrival) else { return false }
                        return normalizedMinutes(l, near: deadline) > normalizedMinutes(r, near: deadline)
                    }
            }

            for rail in matchingRail.prefix(Self.maxOptionsPerConnection) {
                pairs.append((bus, rail))
            }
        }

        let groups = groupByConnection(pairs: pairs).sorted { lhs, rhs in
            guard let l = lhs.buses.first?.departure.absoluteMinutes,
                  let r = rhs.buses.first?.departure.absoluteMinutes
            else { return false }
            return l < r
        }

        return Array(groups.prefix(Self.maxRecommendationCards)).map { group in
            let busOptions = Array(group.buses.prefix(Self.maxOptionsPerConnection))
            let railOptions = Array(group.rails.prefix(Self.maxOptionsPerConnection)).sorted { lhs, rhs in
                guard let l = minutesFromHHmm(lhs.departure), let r = minutesFromHHmm(rhs.departure) else { return false }
                return l < r
            }
            return RouteRecommendation(
                outbound: outbound,
                busLegTitles: busOptions.map { busLegTitle(for: $0) },
                busLegTexts: busOptions.map { busLegText(for: $0) },
                railLegTitles: railOptions.map { $0.label },
                railLegTexts: railOptions.map { "\($0.departure) → \($0.arrival)" },
                isFeasible: true
            )
        }
    }
}

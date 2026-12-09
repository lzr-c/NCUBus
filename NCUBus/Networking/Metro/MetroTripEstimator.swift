import Foundation

/// 一段「搭車」路程，加上在起點等到往這個方向的下一班車還要等幾秒。
/// 等不到資料（例如已經收班、看板暫時沒有這個方向的資料）時 waitSeconds 是 nil，
/// 呼叫端可以依此顯示「等待時間未知」，而不是硬湊一個不可信的數字。
struct MetroTripLegEstimate {
    let leg: MetroTripLeg
    let waitSeconds: Int?
    /// 用 MetroScheduledTrainService 查到「這班車真正的搭乘秒數」時才有值——
    /// 只有淡水信義線、板南線才查得到（見該型別開頭說明），其他線、或查不到
    /// 符合條件的車次時是 nil，畫面／總時間計算都退回用 leg.rideSeconds
    /// （MetroTravelGraph 裡固定的站對站秒數）估算，兩者不衝突。
    let actualRideSeconds: Int?

    /// 這一段實際要用的搭乘秒數：查得到真正車次時間就用查到的，查不到才退
    /// 回固定估算值——呼叫端（畫面顯示、總時間計算）都應該透過這個屬性，
    /// 不要直接讀 leg.rideSeconds，才不會漏改到其中一個地方。
    var rideSeconds: Int { actualRideSeconds ?? leg.rideSeconds }
}

/// 一趟完整行程（可能中間有轉乘）的估計結果。
struct MetroTripEstimate {
    let legEstimates: [MetroTripLegEstimate]
    let transferSecondsBetweenLegs: [Int]
    let now: Date

    /// 只要有一段等不到看板資料，總時間就沒辦法算得準，寧可不顯示總時間，
    /// 也不要顯示一個看起來很精確、實際上是亂猜的數字。
    var isComplete: Bool {
        !legEstimates.isEmpty && legEstimates.allSatisfy { $0.waitSeconds != nil }
    }

    var totalSeconds: Int? {
        guard isComplete else { return nil }
        let rideAndWait = legEstimates.reduce(0) { $0 + $1.rideSeconds + ($1.waitSeconds ?? 0) }
        let transfers = transferSecondsBetweenLegs.reduce(0, +)
        return rideAndWait + transfers
    }

    var arrivalDate: Date? {
        guard let totalSeconds else { return nil }
        return now.addingTimeInterval(TimeInterval(totalSeconds))
    }

    /// 每一段實際「上車」「下車」的時間點——比起只顯示「等車幾分鐘、
    /// 搭乘幾分鐘」這種相對時間，直接告訴使用者「幾點的車」更直觀：
    /// 規劃行程時，通常是想知道幾點該出門、幾點會到，而不是要自己心算
    /// 「現在＋等待＋搭乘」。
    ///
    /// 只有整趟行程都算得出等待時間（isComplete）才提供時間點：只要有一段
    /// 等不到看板資料，後面每一段的時間點都只是拿「猜的」等待時間往下疊加，
    /// 顯示出一個看起來很精確的時鐘時間反而是假象，不如維持
    /// 「等待時間未知」這種相對時間的顯示方式（跟 totalSeconds／arrivalDate
    /// 要不要顯示的判斷邏輯一致）。
    struct LegTiming {
        let boardingDate: Date
        let alightingDate: Date
    }

    var legTimings: [LegTiming]? {
        guard isComplete else { return nil }

        var timings: [LegTiming] = []
        var current = now
        for (index, legEstimate) in legEstimates.enumerated() {
            if index > 0 {
                current = current.addingTimeInterval(TimeInterval(transferSecondsBetweenLegs[index - 1]))
            }
            let boardingDate = current.addingTimeInterval(TimeInterval(legEstimate.waitSeconds ?? 0))
            let alightingDate = boardingDate.addingTimeInterval(TimeInterval(legEstimate.rideSeconds))
            timings.append(LegTiming(boardingDate: boardingDate, alightingDate: alightingDate))
            current = alightingDate
        }
        return timings
    }
}

/// 把 MetroTripPlanner 算出來的「路徑」，套上即時到站看板的資料，
/// 換算成「大概還要等幾分鐘、幾點會到」。
///
/// 跟 RecommendationEngine 一樣的設計：只認識 MetroDataFetching 這個抽象介面，
/// 並且把「現在幾點」用可注入的 now 閉包取代，方便之後寫測試。
struct MetroTripEstimator {
    private let service: MetroDataFetching
    private let timetableService: MetroTimetableFetching
    private let scheduledTrainService: MetroScheduledTrainService
    private let operatorCode: String
    private let now: () -> Date

    init(
        service: MetroDataFetching = MetroService(),
        timetableService: MetroTimetableFetching = MetroService(),
        scheduledTrainService: MetroScheduledTrainService = MetroScheduledTrainService(),
        operatorCode: String = "TRTC",
        now: @escaping () -> Date = Date.init
    ) {
        self.service = service
        self.timetableService = timetableService
        self.scheduledTrainService = scheduledTrainService
        self.operatorCode = operatorCode
        self.now = now
    }

    /// 查得到等車秒數時，順便用 MetroScheduledTrainService 查「這班車」真正
    /// 的搭乘秒數，取代 leg.rideSeconds 那個固定估算值——只有查得到符合條件
    /// 的真實車次時才有值，查不到（其他線、或今天剩下的班次都到不了下車站）
    /// 就回傳 nil，呼叫端會自動退回固定估算，兩者不衝突。
    ///
    /// afterMinutes 用「現在的分鐘數＋等車秒數」去找車，是因為 waitSeconds
    /// 本身是查看板／時刻表得到的「還要等多久」，加上現在時間才是這班車
    /// 實際的表定發車時間，才能拿去這份時刻表裡比對是哪一班車——如果看板
    /// 的即時秒數跟時刻表本身有落差（例如誤點），比對到的班次會有一點誤差，
    /// 但仍然比完全不管幾點、永遠用同一個固定秒數準確。
    private func actualRideSeconds(for leg: MetroTripLeg, waitSeconds: Int?) -> Int? {
        guard let waitSeconds else { return nil }
        let afterMinutes = currentMinutes() + waitSeconds / 60
        guard let timing = scheduledTrainService.timing(
            boardingStationID: leg.boardingStationID,
            alightingStationID: leg.alightingStationID,
            line: MetroStation.station(withID: leg.boardingStationID)?.line ?? .r,
            afterMinutes: afterMinutes,
            isWeekend: isWeekend()
        ) else {
            return nil
        }
        let rideMinutes = timing.alightingMinutes - timing.boardingMinutes
        return rideMinutes >= 0 ? rideMinutes * 60 : nil
    }

    private func isWeekend() -> Bool {
        let weekday = SharedDateFormatters.calendar.component(.weekday, from: now())
        return weekday == 1 || weekday == 7
    }

    /// 「現在」是當天從 00:00 起算第幾分鐘——跟 MetroScheduledTrainData 裡
    /// 每一站的時間用同一種單位，才能直接比較、找出符合條件的車次。
    private func currentMinutes() -> Int {
        let calendar = SharedDateFormatters.calendar
        let current = now()
        return calendar.component(.hour, from: current) * 60 + calendar.component(.minute, from: current)
    }

    /// 只給「最有可能的一個」估計——內部拿來當作 estimateOptions 完全查不到
    /// 任何候選車次時的退路，一般畫面請改用 estimateOptions。
    func estimate(plan: MetroTripPlan) async -> MetroTripEstimate? {
        guard !plan.legs.isEmpty else { return nil }

        let liveBoard = try? await service.fetchLiveBoard(operatorCode: operatorCode, stationIDs: boardingStationIDs(of: plan))
        var legEstimates: [MetroTripLegEstimate] = []
        for leg in plan.legs {
            let wait = await waitSeconds(for: leg, liveBoard: liveBoard)
            legEstimates.append(MetroTripLegEstimate(leg: leg, waitSeconds: wait, actualRideSeconds: actualRideSeconds(for: leg, waitSeconds: wait)))
        }

        return MetroTripEstimate(
            legEstimates: legEstimates,
            transferSecondsBetweenLegs: plan.transferSecondsBetweenLegs,
            now: now()
        )
    }

    /// 給「時間最近的幾個」選項，而不是只給一個——起點站現在／等一下有好幾班
    /// 車可以搭，使用者可能想比較看看搭下一班還是下下一班，抵達時間差多少。
    ///
    /// 只有第一段（起點那一段）會列出多個候選車次；轉乘之後的每一段
    /// 還是用「最近的那一班」估計，不去猜「因為搭了第一段的第 2、3 班車，
    /// 轉乘之後又會遇到哪一班」這種更複雜的排列組合——路網不大，
    /// 這樣的近似對規劃行程來說已經夠用。
    func estimateOptions(plan: MetroTripPlan, optionCount: Int = 5) async -> [MetroTripEstimate] {
        guard let firstLeg = plan.legs.first else { return [] }

        // 看板、時刻表是兩個互不相依的資料來源，一起平行發出去查，
        // 不用先等看板查完才去查時刻表——這樣「查詢中」的等待時間
        // 大約是兩者較慢的那一個，而不是兩個加起來。
        //
        // 這趟行程實際會用到的看板資料，只有每一段搭車的「起點站」，
        // 用 $filter 把查詢範圍縮小到這幾站就好，不用抓整個系統的看板
        // （轉乘路線頂多兩三段，過濾條件不會很長）。
        async let liveBoardRequest = service.fetchLiveBoard(operatorCode: operatorCode, stationIDs: boardingStationIDs(of: plan))
        async let timetableWaitsRequest = timetableUpcomingSeconds(leg: firstLeg)

        let liveBoard = try? await liveBoardRequest
        let timetableWaits = await timetableWaitsRequest

        let liveWaits = MetroTimetableEstimator.filterDisplayableWaitSeconds((liveBoard ?? [])
            .filter { $0.stationID == firstLeg.boardingStationID && $0.destinationStationName.zhTw == firstLeg.terminusStationName }
            .compactMap { $0.estimateTime })

        // 看板、時刻表常常會重複報出同一班車（只是查到的當下算出來的秒數差一點），
        // 差距在 90 秒以內就視為同一班車，只留比較準的看板那筆。
        let firstLegOptions = Array(mergeNearbyDuplicates(liveWaits + timetableWaits).prefix(optionCount))

        guard !firstLegOptions.isEmpty else {
            if let fallback = await estimate(plan: plan) { return [fallback] }
            return []
        }

        // 第二段以後的等車時間，只看「現在幾點」，跟「起點站選了第幾個候選車次」
        // 完全無關，所以只需要算一次；不然每多一個選項就會把同一段路的
        // 看板／時刻表 API 重複查一次，選項越多、有轉乘的路線就越明顯變慢。
        var remainingLegEstimates: [MetroTripLegEstimate] = []
        for leg in plan.legs.dropFirst() {
            let wait = await waitSeconds(for: leg, liveBoard: liveBoard)
            remainingLegEstimates.append(MetroTripLegEstimate(leg: leg, waitSeconds: wait, actualRideSeconds: actualRideSeconds(for: leg, waitSeconds: wait)))
        }

        return firstLegOptions.map { firstWait in
            // 每個選項的等車秒數不一樣（選項 1、2、3…分別對應不同班車），
            // 所以第一段的真實車次要各自查，不能像 remainingLegEstimates
            // 那樣只算一次。
            let firstLegEstimate = MetroTripLegEstimate(
                leg: firstLeg,
                waitSeconds: firstWait,
                actualRideSeconds: actualRideSeconds(for: firstLeg, waitSeconds: firstWait)
            )
            let legEstimates = [firstLegEstimate] + remainingLegEstimates
            return MetroTripEstimate(
                legEstimates: legEstimates,
                transferSecondsBetweenLegs: plan.transferSecondsBetweenLegs,
                now: now()
            )
        }
    }

    /// 一段的等車秒數：先看即時看板，看板這個方向暫時沒有可信資料時，
    /// 退回時刻表推估——跟第一段（起點站，見 estimateOptions）用的是同一套
    /// 「看板優先、時刻表備援」邏輯，只是第一段要湊出「最近幾個選項」給
    /// 使用者選，所以看板、時刻表兩個來源一開始就合併查；這裡第二段以後
    /// 只需要「一個」等車時間（選哪個第一段選項都一樣，見呼叫端的說明），
    /// 看板查得到就直接用看板的，看板暫時空窗（TDX 資料源偶發性沒有這個
    /// 方向的資料，不是真的收班）才多查一次時刻表當備援。
    ///
    /// 原本這裡查不到看板資料就直接回傳 nil、顯示「等待時間未知」，
    /// 理由是「維持簡單、少打一次 API」；但看板偶發空窗時，起點那一段有
    /// 時刻表備援撐著還能顯示結果，轉乘後的路段卻完全沒有備援、直接顯示
    /// 「等待時間未知」，同一趟行程兩段的可靠度不一致，使用者看到的是
    /// 「有時候轉乘後就是查不到」，體感像是漏洞。改成也套用時刻表備援後，
    /// 只有看板真的查不到時才會多打這一次時刻表 API（看板正常時完全不受
    /// 影響），多轉一趟的行程頂多就多這一兩段偶爾要多查一次，不會讓每趟
    /// 查詢都變慢。
    private func waitSeconds(for leg: MetroTripLeg, liveBoard: [MetroLiveBoardEntry]?) async -> Int? {
        let liveWait = liveBoard?
            .filter({ $0.stationID == leg.boardingStationID && $0.destinationStationName.zhTw == leg.terminusStationName })
            .compactMap({ $0.estimateTime })
            .filter({ MetroTimetableEstimator.filterDisplayableWaitSeconds([$0]) == [$0] })
            .min()

        if let liveWait {
            return liveWait
        }
        return await timetableUpcomingSeconds(leg: leg).min()
    }

    /// 連續幾站都缺這個方向的時刻表資料時，只退一站不夠，要一路往回退到真的
    /// 查得到資料的站為止——這裡設一個上限，避免資料整條線都缺（理論上不該
    /// 發生）時，一路查到線的端點，等待時間拖太久。
    private static let maxUpstreamFallbackHops = 6

    /// 往「行進方向」借資料理論上不需要另外設距離上限——跟 maxUpstreamFallbackHops
    /// 不一樣，往上游借資料沒有天然的終點（最壞情況會一路借到線的端點），
    /// 所以需要一個上限避免搜尋拖太久；但往行進方向借資料，本來就已經被
    /// 「不能借過下車站」這個規則（見 candidateDownstreamStations 裡的
    /// pastAlighting 判斷）限制住了，範圍最大就是「上車站到下車站」這一段，
    /// 不會無限借下去。這裡設一個遠大於全路網任何一條線長度的數字純粹當
    /// 保險絲，防止萬一站序資料有問題導致邏輯一直繞圈；早期版本誤把這個值
    /// 設成 6（適合 maxUpstreamFallbackHops 那種「借越少越好」的情境），
    /// 結果竹圍到台北車站這種中間隔了十幾站的行程，借不到 6 站就先放棄，
    /// 根本借不到台北車站、大安這幾站真正有資料的地方。
    private static let maxDownstreamFallbackHops = 100

    /// 借資料如果一路借到很誇張的秒數（例如借到隔天最早一班車），代表這一段
    /// 近期已經完全沒有班次了，不是「還要等這麼久」這種可信的估計——顯示出來
    /// 只會誤導使用者（例如某些情況會算出 300 分鐘這種數字，其實是借到了
    /// 隔天的班次）。門檻本身、以及濾掉的邏輯抽到 MetroTimetableEstimator
    /// 共用（見那邊 maxDisplayableWaitSeconds 的說明），這裡直接呼叫即可，
    /// 濾掉之後讓借資料邏輯繼續往下一個候選站找，或是最後維持顯示
    /// 「等待時間未知」，而不是顯示一個看起來很精確、實際上沒有意義的大數字。
    private func filterDisplayable(_ secondsList: [Int]) -> [Int] {
        MetroTimetableEstimator.filterDisplayableWaitSeconds(secondsList)
    }

    /// 查這一段搭乘「上車站」的時刻表，列出「現在這個時間點之後」所有往這個方向
    /// 的表定發車時間，換算成「還要等幾秒」，由近到遠排序。上車站自己完全查不到
    /// 合格班次時（例如竹圍、紅樹林南下，TDX 這個方向的時刻表資料整個是空的——
    /// 不是我們的程式漏抓，是資料源頭本來就沒有），先沿著行進方向逐站往回借
    /// （borrow from upstream，加上累積的搭乘秒數）；如果連線的端點都借不到
    /// （例如淡水信義線最北三站——竹圍、紅樹林、淡水——這一段在 TDX 裡整段
    /// 南下資料都是空的，淡水甚至整站都沒有資料），改成反過來往行進方向借
    /// （borrow from downstream，用後面站的時間扣掉搭乘秒數回推）。兩種借法
    /// 都借不到才真的顯示查無資料。
    private func timetableUpcomingSeconds(leg: MetroTripLeg) async -> [Int] {
        for candidate in candidateUpstreamStations(for: leg) {
            let results = await timetableUpcomingSeconds(fromStationID: candidate.stationID, leg: leg, offsetSeconds: candidate.offsetSeconds)
            let displayable = filterDisplayable(results)
            if !displayable.isEmpty {
                return displayable
            }
        }
        for candidate in candidateDownstreamStations(for: leg) {
            // offsetSeconds 用負的：後面站的發車時間要「扣掉」搭乘秒數才是
            // 經過上車站的時間；如果扣完是負的，代表這班車在下車站量到的
            // 那個時間點，其實早就已經經過上車站了（不是還沒到的下一班車），
            // 這種結果不能用，濾掉。
            let results = await timetableUpcomingSeconds(fromStationID: candidate.stationID, leg: leg, offsetSeconds: -candidate.offsetSeconds)
            let displayable = filterDisplayable(results)
            if !displayable.isEmpty {
                return displayable
            }
        }
        return []
    }

    /// 從上車站本身開始（offset 0），沿著這一段的行進方向逐站往回退，列出每一個
    /// 候選車站，以及「從那一站到上車站」沿路累加起來的搭乘秒數——同一班車
    /// 一定會先經過更上游的站、才到上車站，借到的發車時間加上這段累加秒數，
    /// 就是這班車經過上車站的推算時間；這些秒數全部來自 MetroTravelGraph
    /// 既有的站對站行車時間，不是用猜的。退到查不到路網邊、退到線的端點，
    /// 或是超過 maxUpstreamFallbackHops 站都還沒查到資料，就不再繼續退。
    private func candidateUpstreamStations(for leg: MetroTripLeg) -> [(stationID: String, offsetSeconds: Int)] {
        var candidates: [(stationID: String, offsetSeconds: Int)] = [(leg.boardingStationID, 0)]

        guard let boardingStation = MetroStation.station(withID: leg.boardingStationID) else {
            return candidates
        }
        let orderedStations = MetroStation.stations(on: boardingStation.line)
        guard let boardingIndex = orderedStations.firstIndex(where: { $0.id == leg.boardingStationID }),
              let alightingIndex = orderedStations.firstIndex(where: { $0.id == leg.alightingStationID }),
              boardingIndex != alightingIndex
        else {
            return candidates
        }

        let travelingTowardHigherIndex = alightingIndex > boardingIndex
        var cumulativeSeconds = 0
        var currentStationID = leg.boardingStationID
        var currentIndex = boardingIndex

        while candidates.count <= Self.maxUpstreamFallbackHops {
            let upstreamIndex = travelingTowardHigherIndex ? currentIndex - 1 : currentIndex + 1
            guard orderedStations.indices.contains(upstreamIndex) else { break }
            let upstreamStationID = orderedStations[upstreamIndex].id

            guard let hopSeconds = MetroTravelGraph.rideEdge(from: upstreamStationID, to: currentStationID)?.seconds else { break }

            cumulativeSeconds += hopSeconds
            candidates.append((upstreamStationID, cumulativeSeconds))
            currentStationID = upstreamStationID
            currentIndex = upstreamIndex
        }

        return candidates
    }

    /// 跟 candidateUpstreamStations 相反方向：沿著這一段的「行進方向」（往下車站
    /// 前進），列出上車站之後、最多到下車站為止的每一站，以及「從上車站到
    /// 那一站」沿路累加的搭乘秒數。用來處理連往回借都借不到資料的情況
    /// （例如竹圍、紅樹林、淡水這一段，往北一路借到線的端點都還是空的）——
    /// 這時反過來看行進方向前面的站，那一站的發車時間扣掉這段累加秒數，
    /// 就是這班車經過上車站的推算時間。故意不借到超過下車站之後的站：
    /// 再往後借已經超出這一段搭乘的範圍，對這一段行程沒有意義。
    private func candidateDownstreamStations(for leg: MetroTripLeg) -> [(stationID: String, offsetSeconds: Int)] {
        guard let boardingStation = MetroStation.station(withID: leg.boardingStationID) else {
            return []
        }
        let orderedStations = MetroStation.stations(on: boardingStation.line)
        guard let boardingIndex = orderedStations.firstIndex(where: { $0.id == leg.boardingStationID }),
              let alightingIndex = orderedStations.firstIndex(where: { $0.id == leg.alightingStationID }),
              boardingIndex != alightingIndex
        else {
            return []
        }

        let travelingTowardHigherIndex = alightingIndex > boardingIndex
        var candidates: [(stationID: String, offsetSeconds: Int)] = []
        var cumulativeSeconds = 0
        var currentStationID = leg.boardingStationID
        var currentIndex = boardingIndex

        while candidates.count < Self.maxDownstreamFallbackHops {
            let downstreamIndex = travelingTowardHigherIndex ? currentIndex + 1 : currentIndex - 1
            guard orderedStations.indices.contains(downstreamIndex) else { break }
            let pastAlighting = travelingTowardHigherIndex ? downstreamIndex > alightingIndex : downstreamIndex < alightingIndex
            guard !pastAlighting else { break }
            let downstreamStationID = orderedStations[downstreamIndex].id

            guard let hopSeconds = MetroTravelGraph.rideEdge(from: currentStationID, to: downstreamStationID)?.seconds else { break }

            cumulativeSeconds += hopSeconds
            candidates.append((downstreamStationID, cumulativeSeconds))
            currentStationID = downstreamStationID
            currentIndex = downstreamIndex
        }

        return candidates
    }

    /// timetableUpcomingSeconds(leg:) 實際查詢、比對的部分，可以指定「要查哪一站
    /// 的時刻表」——直接查上車站本身時 offsetSeconds 是 0；借用往回（上游）的站時，
    /// offsetSeconds 是正的，把那一站的發車時間「加上」搭乘秒數換算成經過上車站
    /// 的時間；借用往行進方向（下游）的站時，offsetSeconds 是負的，把那一站的
    /// 時間「扣掉」搭乘秒數回推。換算邏輯本身跟 MetroView 的單站看板備援共用，
    /// 寫在 MetroTimetableEstimator 裡，這裡只負責過濾出這一段搭乘的方向。
    private func timetableUpcomingSeconds(fromStationID stationID: String, leg: MetroTripLeg, offsetSeconds: Int) async -> [Int] {
        let entries: [MetroStationTimetableEntry]
        do {
            entries = try await timetableService.fetchStationTimetable(stationID: stationID, operatorCode: operatorCode)
        } catch {
            return []
        }

        let estimates = MetroTimetableEstimator.upcomingEstimates(in: entries, now: now())
        guard leg.terminusStationName != nil else {
            return estimates.map { $0.secondsUntilDeparture + offsetSeconds }
        }

        // 跟即時看板（MetroView.matchesSelectedDirection）用同一套判斷方式：
        // 不管時刻表上寫的目的地站名字面是什麼，只要沿著這一段真正的方向
        // 實際搭下去、有到達（或超過）要下車的那一站，就算數——
        // destinationReachesAlighting 已經是用路網可達性在判斷，順便就
        // 涵蓋了「方向對不對」跟「開得到開不到」這兩件事，不需要再另外
        // 分兩層比對。
        //
        // 舊寫法會先找一筆「目的地站名字面完全一樣」的班次，當作「這個方向
        // 的編號長怎樣」的錨點，找不到就直接放棄；但這個錨點在有些情況下
        // 根本不存在——例如某條線的終點站名跟 MetroTravelGraph 裡寫死的
        // terminusStationName 對不起來時，途中車站看板／時刻表顯示的目的地
        // 就不會有任何一筆資料真的跟那個字面值一樣，舊邏輯在這種情況下永遠
        // 查不到方向、只能顯示等待時間未知。改成直接用可達性判斷後，不管
        // 目的地站名字面是什麼，只要沿線走得到要下車的那一站就算數，就不會
        // 卡在找不到錨點這件事上。
        return estimates
            .filter { destinationReachesAlighting(destinationName: $0.destinationStationName, leg: leg) }
            .map { $0.secondsUntilDeparture + offsetSeconds }
    }

    /// 判斷某個目的地站名，沿著這條路線實際搭下去，是不是至少開到
    /// `leg` 要下車的那一站。找不到站序資料（例如目的地站名跟站名清單
    /// 對不起來）時，寧可保守地當作「到不了」，排除這個候選，也不要在
    /// 不確定的情況下讓使用者誤以為搭得上。
    ///
    /// 原本用「站序陣列位置前後」比較，對中和新蘆線這種有分岔的線是錯的：
    /// 蘆洲支線（O50～O54）在陣列裡雖然排在迴龍（O21）後面，但兩支線上的
    /// 站全部都比幹線上的站位置更後面，單純比大小的話，明明是搭上往迴龍
    /// 的車，卻會被誤判成「有開到蘆洲支線上的某一站」。改成用
    /// MetroTravelGraph.stationDistances 沿著「終點站名等於這一段真正的
    /// 方向」的邊實際走一遍、記錄走了幾站，分岔之後兩支線各自的站距離
    /// 表就不會混在一起，對沒有分岔的線也一樣正確。
    private func destinationReachesAlighting(destinationName: String, leg: MetroTripLeg) -> Bool {
        guard let terminusStationName = leg.terminusStationName,
              let boardingStation = MetroStation.station(withID: leg.boardingStationID)
        else {
            return false
        }

        let distances = MetroTravelGraph.stationDistances(from: leg.boardingStationID, towardTerminusNamed: terminusStationName)
        guard let alightingDistance = distances[leg.alightingStationID],
              let destinationStation = MetroStation.stations(on: boardingStation.line).first(where: { $0.displayName == destinationName }),
              let destinationDistance = distances[destinationStation.id]
        else {
            return false
        }

        return destinationDistance >= alightingDistance
    }

    /// 把很接近的數字合併成一個（保留較小的那個），常用來把「看板」跟「時刻表」
    /// 對同一班車算出來、只差幾秒的兩個估計值合併成一筆，避免重複列出來。
    private func mergeNearbyDuplicates(_ values: [Int], thresholdSeconds: Int = 90) -> [Int] {
        var merged: [Int] = []
        for value in values.sorted() {
            if let last = merged.last, value - last < thresholdSeconds {
                continue
            }
            merged.append(value)
        }
        return merged
    }

    /// 這趟行程每一段搭車會用到的起點站，去重複——這就是查看板時真正需要
    /// 的範圍，其他站的資料對這趟行程來說完全用不到。
    private func boardingStationIDs(of plan: MetroTripPlan) -> [String] {
        var seen = Set<String>()
        return plan.legs.map(\.boardingStationID).filter { seen.insert($0).inserted }
    }
}

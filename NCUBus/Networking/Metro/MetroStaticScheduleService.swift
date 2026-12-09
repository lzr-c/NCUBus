import Foundation

/// 用「土法煉鋼」抄來的固定時刻表（見 MetroStaticScheduleRawData），取代淡水信義線
/// 「往奉天宮」這個方向目前打不通的 TDX 即時／時刻表查詢。
///
/// 背景：信義線東延段（象山→奉天宮，2026-08-30 通車）已經通車，但 TDX
/// StationTimeTable 這個 API 對這一段還沒有同步任何資料——實測象山站（R02）
/// 南下方向完全查不到、奉天宮站（R01）整站查不到，北上（往北投／淡水）
/// 資料倒是正常。這是 TDX 資料源本身還沒更新的問題，不是這個 App 的邏輯
/// 錯誤：台北捷運自己的官網（見畫面右上角「查看更多路線資訊」連結）
/// 資料是對的，只是沒有公開給第三方查詢的 API，只能人工抄。
///
/// 這裡選擇直接把 https://ericyu.org/TaipeiMetroTime/ 上公開的班表整份抄下來，
/// 而不是繼續打 TDX：可擴充性明顯變差（台北捷運調整班距時要重新抄一次，
/// 不會自動更新），但換來的是「往奉天宮」這個方向終於有資料可以顯示，
/// 而不是永遠查無資料。板南線、淡水信義線「往淡水／北投」的 TDX 資料
/// 本身都是正常的，不需要用到這份靜態資料（實際怎麼分派見下面的
/// MetroLineAwareService），這裡抄的板南線、往淡水方向那幾份班表目前
/// 暫時沒用到，但不刪除、留著備用——之後如果哪天板南線或這個方向也
/// 需要頂著用，不用重新抄一次。這一切都只是暫時的：等 TDX 同步好
/// 奉天宮的資料，把 MetroLineAwareService.staticOnlyDestinationNames
/// 清空，就能整段切回真正的 TDX API（MetroService），不需要刪除這個
/// 型別，也不用改動任何呼叫端。
///
/// 注意：ericyu.org 上的班表本身也是用「象山」這個舊終點站名，不是新的
/// 「廣慈/奉天宮」——代表這份抄來的資料其實還是舊的、還沒真的包含
/// 東延段的新班次，只是先讓「往象山」這個方向至少查得到車，跟完全解決
/// 奉天宮的問題是兩回事。等哪天有「往奉天宮」的公開時刻表可以抄，
/// 再另外更新 MetroStaticScheduleRawData。
struct MetroStaticScheduleService: MetroDataFetching, MetroTimetableFetching {
    /// 一個方向（例如「往淡水」）的完整班表：平日一份、假日（週六＋週日合併，
    /// 見下面 init 裡的說明）一份，各自是「車站代碼 → 這一站當天所有發車時間」。
    private struct DirectionSchedule {
        let destinationStationName: String
        let direction: Int
        let weekdayTimes: [String: [String]]
        let weekendTimes: [String: [String]]
    }

    private let schedulesByLine: [MetroLine: [DirectionSchedule]]

    init() {
        /// 把 MetroStaticScheduleRawData 那種「R02:06:00,06:06,...|R03:...」格式
        /// 拆成「車站代碼 → 時間陣列」的字典，方便之後用車站代碼直接查。
        func parseStationTimes(_ raw: String) -> [String: [String]] {
            var result: [String: [String]] = [:]
            for segment in raw.split(separator: "|") {
                let parts = segment.split(separator: ":", maxSplits: 1)
                guard parts.count == 2 else { continue }
                result[String(parts[0])] = parts[1].split(separator: ",").map(String.init)
            }
            return result
        }

        /// R 線的抄錄來源週六、週日是分開兩份班表，但這個 App 的
        /// MetroServiceDay／MetroTimetableEstimator 只分「平日／假日」
        /// 兩種（見 MetroServiceDay.isWeekend 的說明：只看 Saturday
        /// 或 Sunday 其中一個是不是 true，並不會真的分辨今天是週六
        /// 還是週日），所以這裡直接把週六、週日的時間聯集、去重、
        /// 排序，合併成單一份「假日」班表，跟 BL 線（來源本來就只有
        /// 單一份「假日」班表）處理方式一致，不用另外多寫一套邏輯。
        func mergedWeekend(_ saturday: [String: [String]], _ sunday: [String: [String]]) -> [String: [String]] {
            var result = saturday
            for (stationID, times) in sunday {
                result[stationID] = Set(result[stationID] ?? []).union(times).sorted()
            }
            return result
        }

        let rNorthboundWeekday = parseStationTimes(MetroStaticScheduleRawData.rNorthboundWeekday)
        let rNorthboundWeekend = mergedWeekend(
            parseStationTimes(MetroStaticScheduleRawData.rNorthboundSaturday),
            parseStationTimes(MetroStaticScheduleRawData.rNorthboundSunday)
        )
        let rSouthboundWeekday = parseStationTimes(MetroStaticScheduleRawData.rSouthboundWeekday)
        let rSouthboundWeekend = mergedWeekend(
            parseStationTimes(MetroStaticScheduleRawData.rSouthboundSaturday),
            parseStationTimes(MetroStaticScheduleRawData.rSouthboundSunday)
        )

        let blToNangangWeekday = parseStationTimes(MetroStaticScheduleRawData.blToNangangZhanlanguanWeekday)
        let blToNangangWeekend = parseStationTimes(MetroStaticScheduleRawData.blToNangangZhanlanguanHoliday)
        let blToDingpuWeekday = parseStationTimes(MetroStaticScheduleRawData.blToDingpuWeekday)
        let blToDingpuWeekend = parseStationTimes(MetroStaticScheduleRawData.blToDingpuHoliday)

        // direction 這裡只需要「同一站、同一個方向的兩筆資料（平日／假日）
        // 用同一個數字」這個內部一致性，不需要跟 TDX 真正的 Direction 編碼
        // 一致——這個 App 裡唯一會直接比較 direction 數字的地方
        // （MetroTripEstimator 的借資料邏輯）本來就只在同一個 stationID
        // 內部比對，不會跨資料源比較，用 0／1 分辨兩個方向即可。
        schedulesByLine = [
            .r: [
                DirectionSchedule(destinationStationName: "淡水", direction: 0, weekdayTimes: rNorthboundWeekday, weekendTimes: rNorthboundWeekend),
                DirectionSchedule(destinationStationName: "象山", direction: 1, weekdayTimes: rSouthboundWeekday, weekendTimes: rSouthboundWeekend),
            ],
            .bl: [
                DirectionSchedule(destinationStationName: "南港展覽館", direction: 0, weekdayTimes: blToNangangWeekday, weekendTimes: blToNangangWeekend),
                DirectionSchedule(destinationStationName: "頂埔", direction: 1, weekdayTimes: blToDingpuWeekday, weekendTimes: blToDingpuWeekend),
            ],
        ]
    }

    /// 這個資料源沒有「即時看板」可以查——直接回傳空陣列，讓呼叫端
    /// （MetroView.loadLiveBoard）自然照原本「即時看板查無資料 → 退回
    /// 時刻表估算」的既有邏輯運作，不需要另外判斷「這是靜態資料源、
    /// 本來就不會有即時看板」這種特殊狀況。
    func fetchLiveBoard(operatorCode: String, stationIDs: [String]?) async throws -> [MetroLiveBoardEntry] {
        []
    }

    func fetchStationTimetable(stationID: String, operatorCode: String) async throws -> [MetroStationTimetableEntry] {
        guard let line = MetroStation.station(withID: stationID)?.line,
              let directions = schedulesByLine[line] else {
            return []
        }

        var entries: [MetroStationTimetableEntry] = []
        for direction in directions {
            if let times = direction.weekdayTimes[stationID], !times.isEmpty {
                entries.append(makeEntry(stationID: stationID, line: line, direction: direction, times: times, isWeekend: false))
            }
            if let times = direction.weekendTimes[stationID], !times.isEmpty {
                entries.append(makeEntry(stationID: stationID, line: line, direction: direction, times: times, isWeekend: true))
            }
        }
        return entries
    }

    private func makeEntry(
        stationID: String,
        line: MetroLine,
        direction: DirectionSchedule,
        times: [String],
        isWeekend: Bool
    ) -> MetroStationTimetableEntry {
        let slots = times.enumerated().map { index, time in
            MetroTimetableSlot(sequence: index + 1, departureTime: time)
        }
        return MetroStationTimetableEntry(
            routeID: line.rawValue,
            lineID: line.rawValue,
            stationID: stationID,
            direction: direction.direction,
            destinationStationName: LocalizedName(zhTw: direction.destinationStationName),
            timetables: slots,
            serviceDay: MetroServiceDay(
                serviceTag: isWeekend ? "假日" : "平日",
                saturday: isWeekend,
                sunday: isWeekend
            )
        )
    }
}

/// 依「方向」（不是整條路線）把「查即時看板／查時刻表」分派到對的資料來源。
///
/// 一開始的版本是整條線二選一（淡水信義線、板南線都全部走靜態資料），
/// 後來發現太粗糙：板南線、淡水信義線「往淡水／北投」這個方向，TDX 本身
/// 資料完全正常、即時、有考慮誤點，沒有理由捨棄不用；真正查不到資料的
/// 只有淡水信義線「往奉天宮」這個方向（信義線東延段，TDX 還沒同步）。
/// 所以現在改成：只有「往奉天宮」這個方向固定用 MetroStaticScheduleService
/// 抄來的班表頂著用，其餘所有方向（包含板南線全部、淡水信義線往淡水／
/// 北投）都照原樣打真正的 TDX（MetroService）。
///
/// 用這一層 Decorator 包起來，而不是在 MetroView 裡到處判斷「這個方向該
/// 打哪個 API」，是因為呼叫端（MetroView／MetroTripEstimator）只在乎
/// 「有沒有實作 MetroDataFetching／MetroTimetableFetching」這個抽象介面，
/// 不需要知道背後實際上某個方向查的是靜態資料。之後 TDX 同步好奉天宮的
/// 資料，只要把 staticOnlyDestinationNames 清空，就能整段切回純 TDX，
/// 不需要刪掉任何程式碼。
struct MetroLineAwareService: MetroDataFetching, MetroTimetableFetching {
    /// 目前固定用靜態時刻表頂著的目的地站名。MetroStaticScheduleService
    /// 抄來的南下班表本身沿用抄錄來源的舊終點站名「象山」，還沒有真的
    /// 包含奉天宮那一段的新班次，但這是目前唯一查得到、能顯示的資料，
    /// 先頂著用（見 MetroStaticScheduleService 開頭的完整說明）。
    private static let staticOnlyDestinationNames: Set<String> = ["象山"]

    private let staticService: MetroStaticScheduleService
    // 原本真正打 TDX 的實作：保留、沒有刪除。等 TDX 同步好奉天宮之後的資料，
    // 把上面 staticOnlyDestinationNames 清空，就能整段切回純 TDX，
    // 不需要重新寫一份。
    private let liveService: MetroDataFetching
    private let liveTimetableService: MetroTimetableFetching

    init(
        staticService: MetroStaticScheduleService = MetroStaticScheduleService(),
        liveService: MetroDataFetching = MetroService(),
        liveTimetableService: MetroTimetableFetching = MetroStationTimetableCache(wrapping: MetroService())
    ) {
        self.staticService = staticService
        self.liveService = liveService
        self.liveTimetableService = liveTimetableService
    }

    /// 即時看板沒有「只借某個方向」這種概念——TDX 本來就是整站一次回傳
    /// 所有方向的看板資料，「往奉天宮」這個方向目前 TDX 完全查不到，
    /// 也沒辦法、沒必要另外拿靜態時刻表冒充「即時」看板（時刻表推算本來
    /// 就不是即時資料）。直接照原本方式打真正的 TDX，這個方向查不到，
    /// 畫面會自動退到 fetchStationTimetable 的時刻表推估
    /// （見 MetroView.fallbackTimetableEstimates）。
    func fetchLiveBoard(operatorCode: String, stationIDs: [String]?) async throws -> [MetroLiveBoardEntry] {
        try await liveService.fetchLiveBoard(operatorCode: operatorCode, stationIDs: stationIDs)
    }

    /// 時刻表是「同一個車站、所有方向一次回傳」，這裡分方向決定資料來源、
    /// 查完再合併：「往奉天宮」用靜態表，其他方向查真正的 TDX，畫面完全
    /// 不用知道同一站的兩個方向其實來自不同資料源。
    ///
    /// 兩邊都用 try? 各自獨立失敗，不讓其中一邊出錯連累另一邊——例如 TDX
    /// 那次查詢剛好網路不穩掛掉，至少靜態表那一半（往奉天宮）還是查得到，
    /// 不應該整個方法直接拋出、害「往奉天宮」也跟著顯示查無資料。
    func fetchStationTimetable(stationID: String, operatorCode: String) async throws -> [MetroStationTimetableEntry] {
        let staticEntries = (try? await staticService.fetchStationTimetable(stationID: stationID, operatorCode: operatorCode))?
            .filter { Self.staticOnlyDestinationNames.contains($0.destinationStationName.zhTw) } ?? []

        // 防禦性地把「往奉天宮」這個方向的 TDX 結果也濾掉：目前 TDX 本來就
        // 查不到這個方向，理論上不會有重複，但如果哪天 TDX 開始回傳
        // （代表已經同步），這裡先讓靜態資料照舊蓋台，避免中間「TDX 剛
        // 同步、資料還沒驗證過」這段期間顯示到還沒確認正確的資料——等
        // 確認沒問題，再把 staticOnlyDestinationNames 清空即可。
        let liveEntries = (try? await liveTimetableService.fetchStationTimetable(stationID: stationID, operatorCode: operatorCode))?
            .filter { !Self.staticOnlyDestinationNames.contains($0.destinationStationName.zhTw) } ?? []

        return staticEntries + liveEntries
    }
}

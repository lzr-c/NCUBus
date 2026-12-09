import SwiftUI
import UniformTypeIdentifiers

/// 捷運分頁：兩種查詢模式。
/// 「即時看板」：選路線、選車站，看這一站現在有什麼車還要等多久（跟公車那頁邏輯一樣）。
/// 「站到站」：選起點、終點，算出目前搭下去大概還要多久、幾點會到
/// （用 MetroTripPlanner 在整個路網圖裡找最快路徑，再用即時看板估計等車時間）。

/// 即時看板「選方向」用的一個方向選項——這個車站往其中一個方向的
/// 目的地資訊。
///
/// 故意允許「一個方向對應多個終點站」，是因為像中和新蘆線這種真正分岔的線，
/// 使用者選的是「北上」這個方向，底層實際上同時對應蘆洲、迴龍兩個不同的
/// 終點站——使用者不需要知道實際搭到的是哪一支線的車，只要「這是往這個
/// 方向的車」就算數，所以同一個 MetroLineDirection 底下的 terminusStationIDs／
/// terminusStationNames 是「只要符合其中任何一個就算這個方向」，不是
/// 「一定要全部符合」。大多數沒有分岔的線（例如板南線、淡水信義線）
/// 這兩個陣列都只會有一個元素，跟以前單一終點站的行為完全一樣。
private struct MetroLineDirection: Identifiable, Hashable {
    let terminusStationIDs: [String]
    let terminusStationNames: [String]

    var id: String { terminusStationIDs.joined(separator: "_") }
    var label: String { "往" + terminusStationNames.joined(separator: "/") }
}

struct MetroView: View {
    private enum Mode: CaseIterable, Identifiable, Hashable {
        case liveBoard
        case tripPlanner

        var id: Self { self }

        var displayName: String {
            switch self {
            case .liveBoard: return "即時看板"
            case .tripPlanner: return "站到站"
            }
        }
    }

    @State private var mode: Mode = .liveBoard

    // MARK: - 即時看板模式

    @State private var station: MetroStation = MetroStation.defaultStation(on: MetroLine.userSelectableLines.first!)
    @State private var entries: [MetroLiveBoardEntry] = []
    @State private var timetableEstimates: [MetroTimetableEstimator.Estimate] = []
    @State private var timetableServiceStatus: MetroTimetableEstimator.ServiceStatus = .noScheduleData
    @State private var isLoading = false
    @State private var errorMessage: String?
    @ObservedObject private var favorites: FavoriteStationsStore
    @State private var draggedFavorite: MetroStation?
    // 選方向：只看本站自己的資料（看板／時刻表），查不到就直接顯示查無資料，
    // 不會再去借鄰站的資料推算——鄰站借來的資料準確度沒有保證，
    // 拿掉之後畫面反而更誠實：查得到就顯示，查不到就是查不到。
    @State private var selectedDirection: MetroLineDirection?

    // MARK: - 站到站模式

    // 起點/終點開放全部車站可以選——MetroTripPlanner／MetroTripEstimator
    // 本來就是算整個路網，不需要限制選單。這裡只留兩個預設值方便一打開就有東西可看。
    private static let defaultTripStationIDs = ["R26", "BL12"]
    private static var defaultTripStations: [MetroStation] {
        defaultTripStationIDs.compactMap { id in MetroStation.station(withID: id) }
    }

    @State private var tripOriginLine: MetroLine
    @State private var tripOrigin: MetroStation
    @State private var tripDestinationLine: MetroLine
    @State private var tripDestination: MetroStation
    @State private var tripEstimates: [MetroTripEstimate] = []
    @State private var isTripLoading = false
    @State private var tripErrorMessage: String?

    private let operatorCode = "TRTC"
    private let autoRefreshInterval: UInt64 = 20

    private let service: MetroDataFetching
    private let timetableService: MetroTimetableFetching

    init(
        // 預設走 MetroLineAwareService：淡水信義線、板南線用抄來的靜態時刻表，
        // 其他路線繼續真正打 TDX（見 MetroLineAwareService 開頭說明）。
        service: MetroDataFetching = MetroLineAwareService(),
        timetableService: MetroTimetableFetching = MetroLineAwareService(),
        favorites: FavoriteStationsStore = .shared
    ) {
        self.service = service
        self.timetableService = timetableService
        self.favorites = favorites
        let defaults = Self.defaultTripStations
        let originDefault = defaults[0]
        let destinationDefault = defaults.count > 1 ? defaults[1] : defaults[0]
        _tripOrigin = State(initialValue: originDefault)
        _tripOriginLine = State(initialValue: originDefault.line)
        _tripDestination = State(initialValue: destinationDefault)
        _tripDestinationLine = State(initialValue: destinationDefault.line)

        let defaultLiveBoardStation = MetroStation.defaultStation(on: MetroLine.userSelectableLines.first!)
        _selectedDirection = State(initialValue: Self.directionOptions(for: defaultLiveBoardStation).first)
    }

    /// 從 station 衍生出來的「目前路線」——不再另外用一個獨立的 @State 保存，
    /// 避免「路線」跟「車站」兩個狀態各自更新、中間出現不一致的瞬間。
    /// 切換路線時（例如點路線 Picker），set 這裡直接把 station 換成新路線的
    /// 預設站（見 MetroStation.defaultStation），一次完成，不需要再靠
    /// .onChange 事後補救。
    private var line: Binding<MetroLine> {
        Binding(
            get: { station.line },
            set: { newLine in
                guard newLine != station.line else { return }
                station = MetroStation.defaultStation(on: newLine)
            }
        )
    }

    /// 這個車站往兩個方向各自的「方向選項」——中間站通常兩個方向都能選，
    /// 兩端的端點站（例如淡水、象山本身）只有一個方向能選。方向的判斷
    /// 直接看 MetroTravelGraph 裡「這一站往鄰站」那條邊本身的方向
    /// （edge.from/edge.to 的站序前後），terminusStationName 就沿用那條邊
    /// 記錄的目的地站名（例如「象山」），跟 MetroTripEstimator 借資料時
    /// 比對用的名稱完全一致。terminusStationID 則故意用「這條線這個方向
    /// 真正的物理端點站」，不是 edge 記錄的目的地站——這樣借資料的搜尋範圍
    /// 才能涵蓋整條線，不會因為目的地站名只是短開的區間車站就被侷限住。
    private static func directionOptions(for station: MetroStation) -> [MetroLineDirection] {
        let orderedStations = MetroStation.stations(on: station.line)
        guard let stationIndex = orderedStations.firstIndex(where: { $0.id == station.id }) else {
            return []
        }

        var options: [MetroLineDirection] = []
        if stationIndex + 1 < orderedStations.count {
            options.append(contentsOf: directionOptions(for: station, towardNeighbor: orderedStations[stationIndex + 1]))
        }
        if stationIndex - 1 >= 0 {
            options.append(contentsOf: directionOptions(for: station, towardNeighbor: orderedStations[stationIndex - 1]))
        }
        return options
    }

    /// 找出「station 走到 neighbor 這一步」實際存在的每一種終點站名——中和新蘆線
    /// 的共用幹線上（南勢角～大橋頭），這一步本來就會同時有「往迴龍」跟
    /// 「往蘆洲」兩條終點不同的邊（見 MetroTravelGraph 裡刻意重複的邊），
    /// 這種情況要各自產生一個方向選項，不能只挑第一條當作唯一答案——
    /// 這是先前的版本只用 `.first(where:)` 抓邊時漏掉「往蘆洲」選項的原因。
    ///
    /// terminusStationID 直接用「站名剛好等於這條終點站名」的那一站，
    /// 不再沿著 MetroStation.stations(on:) 陣列的位置往下走：那個陣列
    /// 對真正分岔的線（中和新蘆線分成蘆洲、迴龍兩支）沒辦法正確表示分岔，
    /// 蘆洲支線（O50～O54）在陣列裡雖然排在迴龍（O21）後面，物理上卻是從
    /// 大橋頭另外岔出去的，順著陣列位置走永遠只會走到迴龍、走不到蘆洲。
    /// 直接用站名找站，不管線是不是有分岔都能找到正確的端點站。
    private static func directionOptions(for station: MetroStation, towardNeighbor neighbor: MetroStation) -> [MetroLineDirection] {
        let terminusNames = Set(MetroTravelGraph.edges
            .filter { $0.from == station.id && $0.to == neighbor.id && !$0.isTransfer }
            .compactMap(\.terminusStationName))
        guard !terminusNames.isEmpty else { return [] }

        // 這一步找到的每一個終點站名，合併成「同一個方向」的一個選項——
        // 不是每個名字各自產生一個方向（那樣中和新蘆線北上就會變成「往迴龍」
        // 「往蘆洲」兩個選項，使用者說不需要分那麼細）。
        let pairs = terminusNames.sorted().compactMap { name -> (id: String, name: String)? in
            guard let terminusStation = MetroStation.stations(on: station.line).first(where: { $0.displayName == name }) else {
                return nil
            }
            return (terminusStation.id, name)
        }
        guard !pairs.isEmpty else { return [] }

        return [MetroLineDirection(terminusStationIDs: pairs.map(\.id), terminusStationNames: pairs.map(\.name))]
    }

    private var currentDirectionOptions: [MetroLineDirection] {
        Self.directionOptions(for: station)
    }

    /// 判斷某個到站看板／時刻表的目的地站名，是不是落在目前選的方向上——
    /// 只看「這個目的地站是不是跟選定方向搭同一條分支」，不要求目的地站名
    /// 完全一樣（區間車有時候會提早折返，目的地站名會不一樣，但只要方向對，
    /// 對使用者來說就是「這個方向的車」）。
    ///
    /// 原本用「站序陣列位置前後」比較（destinationIndex 跟 stationIndex
    /// 誰比較大），對中和新蘆線這種有分岔的線是錯的：蘆洲支線（O50～O54）
    /// 在陣列裡雖然排在迴龍（O21）後面，但兩支線上的站全部都比幹線上的站
    /// 位置更後面，單純比大小的話，選了「往蘆洲」卻會把「往迴龍」的班次
    /// 也算進來（兩者都符合「位置比較後面」）。改成用
    /// MetroTravelGraph.reachableStationIDs 沿著「終點站名等於目前選的方向」
    /// 的邊實際走一遍，走到哪些站才算數，分岔之後兩支線自然不會混在一起，
    /// 對沒有分岔的線（例如淡水信義線）也一樣正確（就是走到端點站為止）。
    private func matchesSelectedDirection(_ destinationName: String, reachableStationIDsByTerminus: [String: Set<String>]) -> Bool {
        guard let selectedDirection else { return true }
        guard let destinationStation = MetroStation.stations(on: station.line).first(where: { $0.displayName == destinationName }) else {
            return false
        }
        // 選定方向底下可能不只一個終點站名（分岔線），符合任何一個就算數。
        return selectedDirection.terminusStationNames.contains { terminusName in
            (reachableStationIDsByTerminus[terminusName] ?? []).contains(destinationStation.id)
        }
    }

    /// matchesSelectedDirection 要用到的「這個方向沿線走得到哪些站」，選定
    /// 方向、車站都沒變的情況下，每一筆看板／時刻表資料的答案都一樣——先在
    /// 這裡算好一次，filter 迴圈裡直接查表，不用每一筆資料都重新沿著路網
    /// 走一遍（BFS），純粹是效能優化，判斷結果跟原本逐筆重新計算完全相同。
    private var reachableStationIDsByTerminus: [String: Set<String>] {
        guard let selectedDirection else { return [:] }
        return Dictionary(uniqueKeysWithValues: selectedDirection.terminusStationNames.map { terminusName in
            (terminusName, MetroTravelGraph.reachableStationIDs(from: station.id, towardTerminusNamed: terminusName))
        })
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("模式", selection: $mode) {
                    ForEach(Mode.allCases) { mode in
                        // 這兩個字（即時看板／站到站）是切換整個畫面模式的
                        // 主要入口，故意放大一點，跟底下路線／方向那種
                        // 選項比較多、字比較小的分段選擇器做出區隔。
                        Text(mode.displayName)
                            .font(.headline)
                            .tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                switch mode {
                case .liveBoard:
                    liveBoardContent
                case .tripPlanner:
                    tripPlannerContent
                }
            }
            .navigationTitle("捷運")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // 松山新店線、中和新蘆線目前先從選單裡拿掉（見
                // MetroLine.userSelectableLines 的說明），這裡放一個連結，
                // 讓使用者還是能自己連到台北捷運官網查其他路線、或更完整的
                // 即時時刻表。
                ToolbarItem(placement: .navigationBarTrailing) {
                    Link(destination: URL(string: "https://ericyu.org/TaipeiMetroTime/")!) {
                        Label("查看更多路線資訊", systemImage: "link")
                    }
                }
            }
        }
    }

    // MARK: - 即時看板

    @ViewBuilder
    private var liveBoardContent: some View {
        // spacing 統一用 6，跟站到站（metroStationPicker 所在的 VStack）
        // 完全一樣，兩個畫面上下間距才會是同一套標準，不會這邊比較密、
        // 那邊比較鬆——下面每個子元件也因此不用再各自補 .padding(.top)
        // 湊間距，統一交給這個 spacing 決定就好。
        VStack(spacing: 6) {
            favoriteStationsRow(line: line, station: $station)

            lineAndStationRow(line: line, station: $station)

            if !currentDirectionOptions.isEmpty {
                Picker("方向", selection: $selectedDirection) {
                    ForEach(currentDirectionOptions) { direction in
                        Text(direction.label).tag(Optional(direction))
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
            }

            liveBoardResult
        }
        .task(id: station.id) {
            // 換車站時，上一站查到的資料（entries／timetableEstimates）還留著，
            // 沒有先清掉的話，畫面上會用「新選的站」去篩選「舊站的資料」，
            // 篩出空結果，在真正查到新站資料前，會有一瞬間誤閃過
            // 「目前查無到站資訊」，明明資料其實還在路上、不是真的查無資料。
            entries = []
            timetableEstimates = []
            timetableServiceStatus = .noScheduleData
            errorMessage = nil
            if selectedDirection == nil || !currentDirectionOptions.contains(selectedDirection!) {
                selectedDirection = currentDirectionOptions.first
            }
            while !Task.isCancelled {
                await loadLiveBoard()
                // 查詢失敗時（例如短暫的網路問題、切站太快剛好碰上一次真的
                // 查詢失敗），不要傻等一整個 autoRefreshInterval（20 秒）才重試——
                // 使用者會覺得畫面卡住了。失敗時改成幾秒後就自動重試一次，
                // 查詢成功、真的有資料的時候，才維持原本 20 秒的輪詢頻率。
                let retryDelaySeconds: UInt64 = errorMessage != nil ? 3 : autoRefreshInterval
                try? await Task.sleep(nanoseconds: retryDelaySeconds * 1_000_000_000)
            }
        }
        .refreshable { await loadLiveBoard() }
    }

    /// 收藏的車站，用一排小按鈕放在最上面，點了就直接切到那一站
    /// （連同它所在的路線一起切過去），不用先選路線、再選車站兩個步驟。
    /// 「即時看板」「站到站」的起點/終點各自都會用到，所以吃 line/station 的
    /// binding，點哪一組就切哪一組。也支援拖曳排序（onDrag/onDrop）。
    ///
    /// 「把目前這站加入/移除收藏」的星星按鈕放在這一排的最右邊、而且是
    /// ScrollView 外面的固定元素，不是跟收藏站清單一起放進可以左右滑動的
    /// 內容裡——原本星星是放在下面 lineAndStationRow 那一列，現在移過來，
    /// 一來收藏站太多、清單卷動時星星才不會被捲走或被清單擋住，二來星星
    /// 本來就是獨立的「收藏目前這站」動作，跟收藏清單本身不是同一件事，
    /// 拆開來語意也比較清楚。星星按鈕本身不放進 if 判斷式裡，就算目前
    /// 收藏清單是空的也一樣要顯示，不然使用者第一次要收藏任何一站都無從
    /// 點起。
    @ViewBuilder
    private func favoriteStationsRow(line: Binding<MetroLine>, station: Binding<MetroStation>) -> some View {
        HStack(spacing: 8) {
            if !favorites.favoriteStations.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(favorites.favoriteStations) { favorite in
                            favoriteChip(favorite, isSelected: favorite.id == station.wrappedValue.id) {
                                line.wrappedValue = favorite.line
                                station.wrappedValue = favorite
                            }
                            .onDrag {
                                draggedFavorite = favorite
                                return NSItemProvider(object: favorite.id as NSString)
                            }
                            .onDrop(
                                of: [.text],
                                delegate: FavoriteStationDropDelegate(
                                    target: favorite,
                                    favorites: favorites,
                                    draggedFavorite: $draggedFavorite
                                )
                            )
                        }
                    }
                }
            }

            Button {
                favorites.toggle(station.wrappedValue)
            } label: {
                Image(systemName: favorites.isFavorite(station.wrappedValue) ? "star.fill" : "star")
                    .foregroundStyle(favorites.isFavorite(station.wrappedValue) ? Color.yellow : Color.secondary)
            }
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private func favoriteChip(_ favorite: MetroStation, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "star.fill")
                    .font(.caption2)
                Text(favorite.displayName)
                    .font(.footnote)
            }
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule().strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var liveBoardResult: some View {
        if isLoading && entries.isEmpty && timetableEstimates.isEmpty {
            ProgressView("載入中…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            errorView(errorMessage) { Task { await loadLiveBoard() } }
        } else {
            // 先篩出「選定方向」的資料——本站兩個方向的看板／時刻表其實都在
            // entries／timetableEstimates 裡，只是這裡依方向挑出使用者想看的那一半。
            // 同時濾掉不可信的離譜大數字（見 MetroTimetableEstimator.
            // maxDisplayableWaitSeconds 的說明：TDX 即時看板偶爾會回傳異常
            // 的 EstimateTime，例如「還要等 300 分鐘」，濾掉之後如果這個
            // 方向因此沒有看板資料了，畫面會自動退到下面的時刻表推估。
            let reachableIDsByTerminus = reachableStationIDsByTerminus
            let stationEntries = nearestThree(
                entries.filter {
                    $0.stationID == station.id
                        && matchesSelectedDirection($0.destinationStationName.zhTw, reachableStationIDsByTerminus: reachableIDsByTerminus)
                        && isDisplayableLiveBoardEntry($0)
                }
            )
            // 跟即時看板（stationEntries／nearestThree）一樣的順序「先篩方向、
            // 才取最近幾筆」，不要反過來——不然兩個方向的班次會互相搶名額
            // （見 fallbackTimetableEstimates 的說明）。時刻表推估本來就比
            // 即時看板（最近 3 筆）更不準，多列幾筆讓使用者自己抓大概區間，
            // 這裡取最近 5 筆。
            let directedTimetableEstimates = Array(
                timetableEstimates
                    .filter { matchesSelectedDirection($0.destinationStationName, reachableStationIDsByTerminus: reachableIDsByTerminus) }
                    .prefix(5)
            )

            if !stationEntries.isEmpty {
                List(stationEntries) { entry in
                    liveBoardRow(entry)
                }
                .listStyle(.plain)
            } else if !directedTimetableEstimates.isEmpty {
                // 即時看板暫時查無資料（離峰、收班，或資料源當下異常）時的備援：
                // 用車站固定時刻表推算「大概還要等多久」，雖然沒辦法反映誤點、
                // 臨時調度，但比完全沒有資訊好，畫面上會標明這只是推估。
                VStack(spacing: 0) {
                    Text("目前沒有即時到站資料，以下為時刻表推估，僅供參考")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                    List(directedTimetableEstimates) { estimate in
                        timetableEstimateRow(estimate)
                    }
                    .listStyle(.plain)
                }
            } else {
                Text(emptyLiveBoardMessage)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    /// 即時看板、時刻表備援都查無資料時要顯示的訊息：分清楚是「末班車真的已經開走了」
    /// 還是「這個方向本來就沒有時刻表資料可以拿來判斷」，不要一律都說「可能已經收班」——
    /// 像竹圍站南下那樣完全沒有資料的情況，講「收班」反而是誤導使用者。
    private var emptyLiveBoardMessage: String {
        switch timetableServiceStatus {
        case .lastTrainDeparted:
            return "末班車已過"
        case .noScheduleData, .hasUpcoming:
            return "目前查無到站資訊"
        }
    }

    /// EstimateTime 是負數，或大到超過 MetroTimetableEstimator.
    /// maxDisplayableWaitSeconds 這個門檻，都不是可信的「還要等多久」——
    /// 沒有 EstimateTime（nil）則照樣顯示，不受這個檢查影響（nil 有自己
    /// 的顯示方式，見 countdownText）。
    private func isDisplayableLiveBoardEntry(_ entry: MetroLiveBoardEntry) -> Bool {
        guard let estimateTime = entry.estimateTime else { return true }
        return MetroTimetableEstimator.filterDisplayableWaitSeconds([estimateTime]) == [estimateTime]
    }

    /// 依「還要等幾秒」由近到遠排序，只取最近的三筆——看板有時候一次會回傳
    /// 好幾班同方向的車，畫面上不需要全部都列出來，只看最近的三班就夠了。
    private func nearestThree(_ entries: [MetroLiveBoardEntry]) -> [MetroLiveBoardEntry] {
        let sorted = entries.sorted { lhs, rhs in
            switch (lhs.estimateTime, rhs.estimateTime) {
            case let (l?, r?): return l < r
            case (nil, nil): return false
            case (nil, _): return false
            case (_, nil): return true
            }
        }
        return Array(sorted.prefix(3))
    }

    private func liveBoardRow(_ entry: MetroLiveBoardEntry) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.tripHeadSign)
                    .font(.body)
                if entry.serviceStatus != 0 {
                    Text("目前非正常營運狀態")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            countdownText(seconds: entry.estimateTime)
        }
    }

    private func timetableEstimateRow(_ estimate: MetroTimetableEstimator.Estimate) -> some View {
        HStack {
            Text("往\(estimate.destinationStationName)")
                .font(.body)
            Spacer()
            countdownText(seconds: estimate.secondsUntilDeparture)
        }
    }

    private func loadLiveBoard() async {
        if entries.isEmpty {
            isLoading = true
        }
        errorMessage = nil
        do {
            // 只查目前這一站，不用每次把全系統上百站的看板整包抓下來、
            // 解碼完再自己過濾——這樣一次輪詢要傳輸、解析的資料量小很多。
            entries = try await service.fetchLiveBoard(operatorCode: operatorCode, stationIDs: [station.id])
            // 這個 await 回來的當下，使用者可能已經切去別站了（.task(id: station.id)
            // 換了新的 id、把這個查詢取消掉），這種情況下不該再用這筆「舊站」的資料
            // 覆蓋畫面——新站自己的查詢已經在跑了，讓它自己把資料填進來就好。
            guard !Task.isCancelled else { return }
            // 一定會查時刻表當備援，不是只有「看板整個查無資料」才查——現在
            // 同一站的兩個方向可能來自不同資料源（見 MetroLineAwareService：
            // 往奉天宮固定用時刻表、往淡水／北投固定用即時看板），可能發生
            // 「這個方向看板有資料、那個方向看板沒資料」，兩份資料都要拿到，
            // 才能讓 liveBoardResult 依照目前選的方向各自決定要顯示哪一份。
            timetableEstimates = await fallbackTimetableEstimates()
            guard !Task.isCancelled else { return }
        } catch {
            // 快速切換車站時，上一站還沒查完的請求會被 .task(id:) 取消掉——
            // URLSession 這時候丟出來的通常是 URLError(.cancelled)，不是真的
            // 網路失敗，但無論實際是哪種錯誤型別，只要 Task.isCancelled 是 true
            // 就代表這筆查詢已經沒有意義了，不該顯示「資料載入失敗」誤導使用者，
            // 安靜地放棄、讓新站自己的查詢繼續跑就好。
            guard !(error is CancellationError) && !Task.isCancelled else { return }
            timetableEstimates = await fallbackTimetableEstimates()
            guard !Task.isCancelled else { return }
            if entries.isEmpty && timetableEstimates.isEmpty {
                errorMessage = "資料載入失敗，請檢查網路連線後重試。"
            }
        }
        guard !Task.isCancelled else { return }
        isLoading = false
    }

    /// 即時看板查無資料時的備援：用這一站的固定時刻表推算最近幾班車大概還要等多久。
    ///
    /// 這裡故意不在這裡先取「最近幾筆」就回傳——upcomingEstimates 回傳的是
    /// 「這一站兩個方向全部混在一起、依時間排序」的完整清單，如果在這裡就
    /// 先截斷成只留最近幾筆，剛好都被另一個方向的車佔滿名額時，畫面依照
    /// 選定方向篩選之後，這個方向可能只剩 1、2 筆，即使實際上這個方向
    /// 稍晚還有更多班次，也早就被另一個方向擠出去、抓不到了。改成回傳
    /// 完整清單，交給 liveBoardResult 先依方向篩選、篩完之後才各自取最近
    /// 幾筆（見 directedTimetableEstimates 的說明），兩個方向才不會互相排擠。
    private func fallbackTimetableEstimates() async -> [MetroTimetableEstimator.Estimate] {
        guard let stationTimetable = try? await timetableService.fetchStationTimetable(
            stationID: station.id, operatorCode: operatorCode
        ) else {
            timetableServiceStatus = .noScheduleData
            return []
        }
        timetableServiceStatus = MetroTimetableEstimator.serviceStatus(in: stationTimetable)
        return MetroTimetableEstimator.upcomingEstimates(in: stationTimetable)
    }

    // MARK: - 站到站

    @ViewBuilder
    private var tripPlannerContent: some View {
        VStack(spacing: 12) {
            metroStationPicker(line: $tripOriginLine, station: $tripOrigin)

            Button {
                swap(&tripOrigin, &tripDestination)
                swap(&tripOriginLine, &tripDestinationLine)
            } label: {
                Image(systemName: "arrow.down")
                    .font(.body.weight(.semibold))
                    .padding(8)
                    .background(Circle().strokeBorder(Color.secondary.opacity(0.3)))
            }

            metroStationPicker(line: $tripDestinationLine, station: $tripDestination)

            tripResult
        }
        .padding(.top, 8)
        .task(id: "\(tripOrigin.id)-\(tripDestination.id)") {
            while !Task.isCancelled {
                await loadTrip()
                try? await Task.sleep(nanoseconds: autoRefreshInterval * 1_000_000_000)
            }
        }
        .refreshable { await loadTrip() }
    }

    /// 「路線＋車站」那一列的共用元件——即時看板、站到站的起點/終點三個
    /// 地方都呼叫同一份，畫面看起來、量起來才會是同一套標準，不會有些地方
    /// 緊、有些地方鬆。收藏星星已經移到上面 favoriteStationsRow 那一排
    /// （見那裡的說明），這裡不再重複放一顆，車站名稱才能單獨吃滿第三格
    /// 的寬度。
    ///
    /// 版面刻意不用原生 Picker(.segmented)，改成自己刻三個格子（兩個路線
    /// 按鈕＋一個車站格）都套 .frame(maxWidth: .infinity) 放進同一個
    /// HStack：原生 segmented control 的每個選項只會彼此對半分寬度，沒辦法
    /// 讓「車站」那一格也照同一個寬度基準三等分——改成三格用同一種
    /// flexible 版面規則，才能真的做到「板南線／淡水信義線／車站」三格
    /// 等寬。外層再包一層淺灰底、選中的路線格子疊一塊白底，維持原本要的
    /// 「跟原生 segmented control 一樣的灰底樣式」（見前一次調整的說明），
    /// 只是灰底改成自己畫，才能同時滿足「灰底樣式」跟「三等分寬度」這兩個
    /// 原生 segmented control 沒辦法同時做到的需求。
    @ViewBuilder
    private func lineAndStationRow(line: Binding<MetroLine>, station: Binding<MetroStation>) -> some View {
        HStack(spacing: 2) {
            ForEach(MetroLine.userSelectableLines) { candidate in
                Button {
                    line.wrappedValue = candidate
                } label: {
                    Text(candidate.displayName)
                        .font(.footnote.weight(candidate == line.wrappedValue ? .semibold : .regular))
                        .foregroundStyle(candidate == line.wrappedValue ? Color.primary : Color.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        .background {
                            // 選中的路線格子疊一塊白底、帶一點陰影，模仿原生
                            // segmented control「選中的那一格浮在灰底上」的樣子；
                            // 沒選中的格子維持透明，直接看得到外層的灰底。
                            if candidate == line.wrappedValue {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color(.systemBackground))
                                    .shadow(color: .black.opacity(0.15), radius: 1, y: 0.5)
                            }
                        }
                }
                .buttonStyle(.plain)
            }

            // 車站名稱原本用 .title3（跟路線格子的 .footnote 差距太大，
            // 這裡改小一點用 .subheadline，跟路線格子的字級比較接近，
            // 三格放在一起看起來更協調）；收藏星星移到上面
            // favoriteStationsRow 了，這裡不用再放一顆。
            //
            // 這裡故意不加 .minimumScaleFactor：實測發現「台北101/世貿」
            // 這種混雜數字、符號的長站名，套用 minimumScaleFactor 之後，
            // 選中的當下文字會整個顯示錯誤（例如只剩中間「101/世」幾個字，
            // 頭尾都不見），不是正常的縮小或省略號截斷——這是 Menu 的
            // label 在套用 minimumScaleFactor 時的顯示問題，跟路線格子
            // 那邊用在一般 Text 沒事不一樣。改成只留 lineLimit(1)、明確
            // 指定 .truncationMode(.tail)，交給系統標準的「後面接省略號」
            // 截斷方式，雖然太長的站名會被截斷，但至少畫面是正確、可讀的，
            // 不會出現這種頭尾消失的錯誤畫面。
            Menu {
                ForEach(MetroStation.stations(on: line.wrappedValue)) { candidate in
                    Button(candidate.displayName) { station.wrappedValue = candidate }
                }
            } label: {
                // Text 這裡故意不另外加 .frame(maxWidth: .infinity)——外層
                // 已經有一層，這裡再加一次會強迫文字貼齊格子左邊、失去置中
                // 效果；不加的話，短站名時 Text＋箭頭這一小組會維持自然
                // 大小、在外層那格置中，長站名需要截斷時，HStack 本身還是
                // 會把剩餘寬度（扣掉箭頭）proposal 給 Text，lineLimit(1) 加
                // .truncationMode(.tail) 一樣能正常截斷，兩種情況都對。
                //
                // 選短站名再選長站名，會短暫看到被截斷過頭的錯誤畫面、約
                // 一秒後才恢復正常，原因是：短站名的 label 自然寬度比較窄，
                // 換成長站名的當下，這個控制項的框架要從窄變寬，這個「變寬」
                // 的過程被系統當成隱式動畫處理，動畫進行到一半、框架還沒
                // 撐開到最終寬度時，新的長文字就被塞進還沒撐開完的舊框架，
                // 自然截斷得比最終結果更多；等動畫跑完、框架撐開到位，才
                // 顯示出正確結果。反過來長選短因為框架是「縮小」，文字本來
                // 就塞得下，看不出異狀，這就是為什麼只有「先短後長」才會
                // 出現這個問題。用 .animation(nil, value:) 把這個框架大小
                // 變化的動畫關掉，讓它直接跳到最終寬度、不要有中間過渡的
                // 錯誤畫面。
                HStack(spacing: 4) {
                    Text(station.wrappedValue.displayName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                        .layoutPriority(1)
                }
                .foregroundStyle(Color.accentColor)
                .animation(nil, value: station.wrappedValue)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(.systemGray6)))
        .padding(.horizontal)
    }

    /// 一組「選路線＋選車站（藍色站名＋上下箭頭）」的選擇器，起點、終點
    /// 各用一份、各自綁自己的 line/station 狀態，實際版面交給共用的
    /// lineAndStationRow 畫，這裡只補「切路線時順便把車站切到新路線預設站」
    /// 這個站到站專屬的行為——即時看板的 line 是計算屬性、setter 裡自己就有
    /// 這段邏輯（見 line 那個 computed Binding 的說明），站到站的 line 是
    /// 一般的 @State Binding，沒有這種自動行為，所以要在這裡另外補一個
    /// .onChange。
    @ViewBuilder
    private func metroStationPicker(line: Binding<MetroLine>, station: Binding<MetroStation>) -> some View {
        VStack(spacing: 6) {
            favoriteStationsRow(line: line, station: station)

            lineAndStationRow(line: line, station: station)
                .onChange(of: line.wrappedValue) { _, newLine in
                    if station.wrappedValue.line != newLine {
                        station.wrappedValue = MetroStation.defaultStation(on: newLine)
                    }
                }
        }
    }

    @ViewBuilder
    private var tripResult: some View {
        if tripOrigin.id == tripDestination.id {
            Text("起點、終點要選不一樣的車站")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isTripLoading && tripEstimates.isEmpty {
            ProgressView("查詢中…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let tripErrorMessage {
            errorView(tripErrorMessage) { Task { await loadTrip() } }
        } else if tripEstimates.isEmpty {
            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            // 列出時間最近的幾個選項（通常是接下來可以搭的頭幾班車），
            // 每個選項各自是一個 Section，底下再列這個選項實際會搭到哪些車、轉乘幾次。
            List {
                ForEach(Array(tripEstimates.enumerated()), id: \.offset) { optionIndex, estimate in
                    Section("選項 \(optionIndex + 1)：\(optionSummary(estimate))") {
                        ForEach(Array(estimate.legEstimates.enumerated()), id: \.offset) { legIndex, legEstimate in
                            // legTimings 跟 legEstimates 一定是一對一、順序相同（見
                            // MetroTripEstimate.legTimings 的算法），沒有算得出時間點
                            // （某一段等待時間未知）時整個是 nil，legRow 會自己退回
                            // 相對時間的顯示方式。
                            legRow(legEstimate, timing: estimate.legTimings?[legIndex])
                            if legIndex < estimate.transferSecondsBetweenLegs.count {
                                Text("轉乘（約 \(estimate.transferSecondsBetweenLegs[legIndex] / 60) 分鐘）")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
        }
    }

    private func optionSummary(_ estimate: MetroTripEstimate) -> String {
        guard let totalSeconds = estimate.totalSeconds, let arrivalDate = estimate.arrivalDate else {
            return "等待時間未知"
        }
        return "約 \(max(totalSeconds / 60, 1)) 分鐘後抵達（\(SharedDateFormatters.clockTime.string(from: arrivalDate))）"
    }

    /// timing 有值時（算得出這一段的上下車時間點），標題改成「幾點的車」
    /// 為主（例如「11:05 竹圍 → 11:36 台北車站」），比原本純粹「等車／搭乘
    /// 幾分鐘」的相對時間更直觀——使用者規劃行程通常想知道的是幾點要出門、
    /// 幾點會到，不是要自己心算現在時間加上等待、搭乘分鐘數。等車、搭乘
    /// 分鐘數還是留著，改成次要的輔助說明。algorithm 算不出時間點時
    /// （timing 是 nil，通常是這趟行程其他段等不到看板資料），退回原本
    /// 純相對時間的標題，不要顯示不存在的時鐘時間。
    private func legRow(_ legEstimate: MetroTripLegEstimate, timing: MetroTripEstimate.LegTiming?) -> some View {
        let leg = legEstimate.leg
        let boarding = MetroStation.station(withID: leg.boardingStationID)?.displayName ?? leg.boardingStationID
        let alighting = MetroStation.station(withID: leg.alightingStationID)?.displayName ?? leg.alightingStationID

        return VStack(alignment: .leading, spacing: 2) {
            if let timing {
                let boardingTime = SharedDateFormatters.clockTime.string(from: timing.boardingDate)
                let alightingTime = SharedDateFormatters.clockTime.string(from: timing.alightingDate)
                Text("\(boardingTime) \(boarding) → \(alightingTime) \(alighting)")
                    .font(.body)
            } else {
                Text("\(boarding) → \(alighting)")
                    .font(.body)
            }
            HStack(spacing: 8) {
                if let wait = legEstimate.waitSeconds {
                    Text("等車約 \(max(wait / 60, 0)) 分鐘")
                } else {
                    Text("等車時間未知")
                }
                // 優先顯示查到真實車次算出的搭乘分鐘數（legEstimate.rideSeconds），
                // 查不到時 rideSeconds 會自動退回 leg.rideSeconds 這個固定估算值，
                // 這裡不用另外判斷。
                Text("搭乘約 \(max(legEstimate.rideSeconds / 60, 1)) 分鐘")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func loadTrip() async {
        guard tripOrigin.id != tripDestination.id else {
            tripEstimates = []
            return
        }
        if tripEstimates.isEmpty {
            isTripLoading = true
        }
        tripErrorMessage = nil

        guard let plan = MetroTripPlanner.plan(from: tripOrigin.id, to: tripDestination.id) else {
            tripErrorMessage = "找不到這兩站之間的路線。"
            isTripLoading = false
            return
        }

        let estimator = MetroTripEstimator(service: service, timetableService: timetableService, operatorCode: operatorCode)
        tripEstimates = await estimator.estimateOptions(plan: plan)
        isTripLoading = false
    }

    // MARK: - 共用小工具

    @ViewBuilder
    private func errorView(_ message: String, retry: @escaping () -> Void) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
            Text(message)
                .multilineTextAlignment(.center)
            Button("重試", action: retry)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func countdownText(seconds: Int?) -> some View {
        if let seconds {
            let text = seconds <= 30 ? "即將進站" : "\(seconds / 60) 分鐘後"
            Text(text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(seconds <= 60 ? .orange : .primary)
        } else {
            Text("—")
                .foregroundStyle(.secondary)
        }
    }

}

/// 讓收藏車站的一排 chip 可以互相拖曳交換順序：拖著某個車站經過另一個車站上方時，
/// 就把它插到那個車站的位置（實際的順序調整交給 FavoriteStationsStore.move 處理）。
private struct FavoriteStationDropDelegate: DropDelegate {
    let target: MetroStation
    let favorites: FavoriteStationsStore
    @Binding var draggedFavorite: MetroStation?

    func dropEntered(info: DropInfo) {
        guard let draggedFavorite, draggedFavorite.id != target.id else { return }
        let stations = favorites.favoriteStations
        guard
            let from = stations.firstIndex(where: { $0.id == draggedFavorite.id }),
            let to = stations.firstIndex(where: { $0.id == target.id })
        else { return }

        if from != to {
            favorites.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedFavorite = nil
        return true
    }
}

#Preview {
    let preview = PreviewMetroService()
    return MetroView(service: preview, timetableService: preview)
}

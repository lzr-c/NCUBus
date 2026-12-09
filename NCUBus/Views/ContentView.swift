import SwiftUI

struct ContentView: View {
    /// 要查詢的方向：去程（中央大學→目的地）還是回程（目的地→中央大學）。
    /// 這裡故意不把「高鐵」「中壢」這種目的地名稱寫死，
    /// 因為不同路線的目的地不一樣（172/173/172B 是高鐵，132/133 是中壢），
    /// 實際要顯示的文字交給 `label(for:)` 依照目前選的路線動態組出來。
    private enum Direction: CaseIterable, Identifiable, Hashable {
        case outbound
        case inbound

        var id: Self { self }
    }

    /// 路線分類：接高鐵桃園站的（172/173/172B）還是接中壢的（132/133）。
    /// 選這個分類，下面的路線選單只會顯示同分類的路線可以選。
    private enum RouteCategory: CaseIterable, Identifiable, Hashable {
        case thsr
        case tra

        var id: Self { self }

        var displayName: String {
            switch self {
            case .thsr: return "高鐵接駁"
            case .tra: return "台鐵接駁"
            }
        }

        /// 這個分類底下有哪些路線可以選，直接依照 BusRoute.destinationName 判斷，
        /// 不用另外維護一份路線分類表。
        var routes: [BusRoute] {
            BusRoute.allRoutes.filter { route in
                route.destinationName.contains("高鐵") == (self == .thsr)
            }
        }

        static func category(for route: BusRoute) -> RouteCategory {
            route.destinationName.contains("高鐵") ? .thsr : .tra
        }
    }

    /// 把方向轉成畫面上要顯示的文字，例如「中大 → 高鐵桃園站」「中壢 → 中大」
    private func label(for direction: Direction) -> String {
        switch direction {
        case .outbound: return "中大 → \(selectedRoute.destinationName)"
        case .inbound: return "\(selectedRoute.destinationName) → 中大"
        }
    }

    @State private var selectedRoute: BusRoute = BusRoute.allRoutes.first!
    @State private var routeCategory: RouteCategory = RouteCategory.category(for: BusRoute.allRoutes.first!)
    @State private var direction: Direction = .outbound
    @State private var routeInfo: RouteInfo?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var isShowingSchedule = false

    // 每隔幾秒自動重新整理一次。到站時間是動態的，
    // 使用者通常不會想到要自己手動下拉刷新，所以背景定時更新比較實用；
    // 但下面還是保留 .refreshable，讓使用者想要「馬上」更新時也能手動觸發。
    private let autoRefreshInterval: UInt64 = 30

    // 這裡只認識「BusDataFetching」這個抽象介面，不認識 BusService 這個
    // 具體類別。實際要用哪個實作，是從外面「注入」進來的（見下面的 init），
    // 預設值是真正會打網路的 BusService，但呼叫端隨時可以換成別的實作
    // （例如 PreviewBusService）而完全不用改這個檔案裡的任何邏輯。
    private let service: BusDataFetching

    init(service: BusDataFetching = BusService()) {
        self.service = service
    }

    /// 目前這個方向對應的 goBack 值，由 BusRoute 決定，
    /// ContentView 不用管每條路線各自的 outbound/return 到底是 1 還是 2。
    private var currentGoBack: Int {
        direction == .outbound ? selectedRoute.outboundGoBack : selectedRoute.returnGoBack
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("分類", selection: $routeCategory) {
                    ForEach(RouteCategory.allCases) { category in
                        Text(category.displayName).tag(category)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.top)
                // 換分類時，如果目前選的路線不屬於新分類，自動換成新分類的第一條路線，
                // 不然畫面上路線選單會找不到目前選到的那個 tag。
                .onChange(of: routeCategory) { _, newCategory in
                    if RouteCategory.category(for: selectedRoute) != newCategory {
                        selectedRoute = newCategory.routes.first ?? selectedRoute
                    }
                }

                Picker("路線", selection: $selectedRoute) {
                    ForEach(routeCategory.routes) { route in
                        Text(route.displayName).tag(route)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.top, 4)

                Picker("方向", selection: $direction) {
                    ForEach(Direction.allCases) { direction in
                        Text(label(for: direction)).tag(direction)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                content
            }
            .navigationTitle("公車動態")
            // .inline 顯示模式下，標題會置中；預設的大標題（.large）是靠左對齊的。
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        isShowingSchedule = true
                    } label: {
                        Image(systemName: "calendar")
                    }
                }
            }
            .sheet(isPresented: $isShowingSchedule) {
                BusScheduleView(route: selectedRoute, service: service)
            }
            // task(id:) 帶的值只要變了（換路線），就會取消舊的 Task、重新跑一次，
            // 所以自動輪詢也順便會在換路線時重新開始，不用額外處理。
            // 方向切換不用放進 id，因為兩個方向的資料其實在同一次 API 回應裡，
            // 換方向只是換一種篩選方式，不需要重新打網路。
            .task(id: selectedRoute) {
                while !Task.isCancelled {
                    await loadData()
                    try? await Task.sleep(nanoseconds: autoRefreshInterval * 1_000_000_000)
                }
            }
            .refreshable {
                await loadData()
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading && routeInfo == nil {
            ProgressView("載入中…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            VStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.largeTitle)
                Text(errorMessage)
                    .multilineTextAlignment(.center)
                Button("重試") {
                    Task { await loadData() }
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let routeInfo {
            List {
                if let notice = selectedRoute.scheduleKind(forGoBack: currentGoBack).noticeMessage {
                    Section {
                        Text(notice)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    let stops = routeInfo.estimateTimes.edges
                        .map { $0.node }
                        .filter { $0.goBack == currentGoBack }

                    if stops.isEmpty {
                        Text("目前查無班次資料")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(stops) { stop in
                            stopRow(stop, stationName: stationName(for: stop.id))
                        }
                    }
                } header: {
                    Text(label(for: direction))
                }
            }
            .listStyle(.plain)
        } else {
            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func stopRow(_ stop: EstimateTimeNode, stationName: String) -> some View {
        HStack {
            Text(stationName)
                .font(.body)
            Spacer()
            statusView(for: stop)
        }
    }

    // MARK: - Helpers

    private func stationName(for id: Int) -> String {
        routeInfo?.stations.edges.first { $0.node.id == id }?.node.name ?? "未知站牌"
    }

    private func status(for stop: EstimateTimeNode) -> BusStopStatus {
        // 這兩種狀況雖然結果都是「現在等不到車」，但原因不同，
        // 分開顯示可以讓使用者知道要不要換路線、還是明天早點來就好
        if !stop.isOperationDay {
            return .noServiceToday
        }
        if stop.isSuspended {
            return .lastBusGone
        }
        // 有即時倒數資料，優先顯示倒數（這個資訊不管是哪種排班方式都可信）。
        // etaTime 本身單位就是「分」，不是秒，不需要（也不能）再除以 60，
        // 不然像 4、5、6 這種小數字全部會被除成 0，變成「0 分鐘後」。
        if let firstEta = stop.etas.first {
            let text = firstEta.etaTime <= 0 ? "即將進站" : "\(firstEta.etaTime) 分鐘後"
            return .upcoming(text: text, isImminent: firstEta.etaTime <= 1, secondaryText: nil)
        }
        // 沒有即時資料時，交給「這條路線在這個方向」的排班方式決定要顯示什麼
        // （多型：ContentView 不用知道現在到底是固定班表還是循環路線）
        return selectedRoute.scheduleKind(forGoBack: currentGoBack).statusWhenNoLiveData(comeTime: stop.comeTime)
    }

    @ViewBuilder
    private func statusView(for stop: EstimateTimeNode) -> some View {
        switch status(for: stop) {
        case .noServiceToday:
            Text("今日未營運")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        case .lastBusGone:
            Text("末班已駛離")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        case .upcoming(let text, let isImminent, let secondaryText):
            // 主要文字（倒數幾分鐘）用比較粗、比較大的字體，
            // 次要文字（表定時鐘時間，如果有的話）用小一點的灰字放在下面，
            // 這樣兩種資訊都看得到，但一眼就知道該先看哪一個。
            VStack(alignment: .trailing, spacing: 2) {
                Text(text)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isImminent ? .orange : .primary)
                if let secondaryText {
                    Text(secondaryText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        case .noScheduledTime:
            Text("無固定班表")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func loadData() async {
        // 背景自動輪詢時，如果已經有資料了，不用再顯示整頁的「載入中」，
        // 避免每 30 秒畫面就閃一次；只有第一次載入（routeInfo 還是 nil）才顯示。
        if routeInfo == nil {
            isLoading = true
        }
        errorMessage = nil
        do {
            routeInfo = try await service.fetchEstimateTimes(for: selectedRoute)
        } catch {
            // 如果已經有舊資料，自動輪詢失敗就不要把整個畫面換成錯誤訊息，
            // 讓使用者至少還能看到上一次成功抓到的資料，下一輪再重試就好。
            if routeInfo == nil {
                errorMessage = "資料載入失敗，請檢查網路連線後重試。"
            }
        }
        isLoading = false
    }
}

#Preview {
    // Preview 用假資料版本，不用真的打網路就能看到畫面長怎樣，
    // 這就是靠 BusDataFetching 這個抽象介面才做得到的好處。
    ContentView(service: PreviewBusService())
}

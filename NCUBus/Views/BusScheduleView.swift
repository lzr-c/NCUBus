import SwiftUI

/// 查詢單一公車路線「某一天」的完整時刻表，跟 ebus 官網「時刻表」彈出視窗
/// 顯示的內容一樣：左邊去程、右邊返程，各自列出當天所有班次。
///
/// 172B/132/133 這種沒有固定時刻表的循環路線方向，改顯示「班距」
/// （例如「尖峰 07:00-09:00，5~8 分鐘一班」），跟固定時刻表互斥，
/// 兩種畫面共用同一個 DailyBusSchedule 模型，靠內容決定要顯示哪一種。
struct BusScheduleView: View {
    let route: BusRoute

    @State private var selectedDate: Date = Date()
    @State private var schedule: DailyBusSchedule?
    @State private var isLoading = false
    @State private var errorMessage: String?

    private let service: BusDataFetching

    init(route: BusRoute, service: BusDataFetching = BusService()) {
        self.route = route
        self.service = service
    }

    // ebus 這支時刻表 API 跟台鐵/高鐵不一樣，可以查未來日期，
    // 所以沿用跟 TrainScheduleView/THSRScheduleView 一樣的日期選擇範圍。
    private var dateString: String {
        SharedDateFormatters.apiDate.string(from: selectedDate)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                DatePicker(
                    "查詢日期",
                    selection: $selectedDate,
                    in: SelectableDateRange.upcoming,
                    displayedComponents: .date
                )
                .datePickerStyle(.compact)
                .padding()

                content
            }
            .navigationTitle("\(route.displayName) 時刻表")
            .navigationBarTitleDisplayMode(.inline)
            .task(id: dateString) { await loadData() }
            .refreshable { await loadData() }
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            ProgressView("查詢中…")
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
        } else if let schedule {
            HStack(alignment: .top, spacing: 0) {
                directionColumn(title: "去　往\(route.destinationName)", goBack: route.outboundGoBack, schedule: schedule)
                Divider()
                directionColumn(title: "返　往中央大學", goBack: route.returnGoBack, schedule: schedule)
            }
        } else {
            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func directionColumn(title: String, goBack: Int, schedule: DailyBusSchedule) -> some View {
        let times = schedule.departureTimes(goBack: goBack)
        let headways = schedule.headwayRanges(goBack: goBack)
        // 這個方向本來就是循環路線（沒有固定時刻表）的話，「查不到資料」是預期中的事，
        // 不應該跟「這條路線今天真的沒有任何資料」用同一句話帶過，容易誤會成 App 出錯。
        let loopNotice = route.scheduleKind(forGoBack: goBack).noticeMessage

        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.accentColor.opacity(0.15))

            if !times.isEmpty {
                List(Array(times.enumerated()), id: \.offset) { _, time in
                    Text(time)
                        .font(.body)
                }
                .listStyle(.plain)
            } else if !headways.isEmpty {
                List(headways) { headway in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(headway.peakType)
                            .font(.subheadline.weight(.semibold))
                        Text("\(headway.startTime)–\(headway.endTime)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text("約每 \(headway.lowerLimitMinutes)~\(headway.upperLimitMinutes) 分鐘一班")
                            .font(.caption)
                    }
                }
                .listStyle(.plain)
            } else if let loopNotice {
                Text(loopNotice)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Text("今日無班次資料")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func loadData() async {
        isLoading = true
        errorMessage = nil
        do {
            schedule = try await service.fetchDailySchedule(for: route, date: dateString)
        } catch {
            errorMessage = "查詢失敗，請檢查網路連線後重試。"
        }
        isLoading = false
    }
}

#Preview {
    BusScheduleView(route: .route173, service: PreviewBusService())
}

import SwiftUI

/// 查詢台鐵「起訖站」時刻表的畫面，先設定成中壢→台北，
/// 但因為起訖站都是從 RailStation.allStations 選的，之後要換方向、
/// 加其他站，都只需要改資料，不用改這個畫面的邏輯。
struct TrainScheduleView: View {
    @State private var origin: RailStation = .zhongli
    @State private var destination: RailStation = .taipei
    @State private var entries: [TRATimetableEntry] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedDate: Date = Date()

    private let service: TRADataFetching

    init(service: TRADataFetching = TRAService()) {
        self.service = service
    }

    // TDX 的日期格式是 yyyy-MM-dd，用使用者選的日期查詢（預設今天）。
    private var dateString: String {
        SharedDateFormatters.apiDate.string(from: selectedDate)
    }

    /// 選的是不是今天——只有今天才需要把已經開走的班次濾掉，
    /// 查未來日期時，那一整天的班次都還沒發生，全部都要顯示。
    private var isSelectedDateToday: Bool {
        SharedDateFormatters.calendar.isDateInToday(selectedDate)
    }

    // 目前時間的 HH:mm 字串，跟 API 回傳的發車時間格式一樣，
    // 用字串比大小就能判斷「這班車有沒有已經開走」。
    private var currentTimeString: String {
        SharedDateFormatters.clockTime.string(from: Date())
    }

    /// 只留下「現在還搭得到」的班次，並且把已經開走的班次濾掉，
    /// 這樣清單自然就是從最接近現在的時間開始顯示，不用額外排序
    /// （API 回傳本來就是照時間先後排好的）。
    private var upcomingEntries: [TRATimetableEntry] {
        guard isSelectedDateToday else { return entries }
        return entries.filter { $0.originStopTime.departureTime >= currentTimeString }
    }

    /// 每頁最多顯示幾筆班次資料，畫面上用左右滑動分頁瀏覽。
    private static let entriesPerPage = 4

    /// 把還沒開走的班次切成一頁一頁。
    private var pages: [[TRATimetableEntry]] {
        upcomingEntries.chunked(into: Self.entriesPerPage)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Picker("出發站", selection: $origin) {
                        ForEach(RailStation.allStations) { station in
                            Text(station.displayName).tag(station)
                        }
                    }
                    Button {
                        // 點一下箭頭，把出發站跟到達站互換，
                        // 這樣使用者查完一個方向後，不用重新選兩次下拉選單。
                        swap(&origin, &destination)
                    } label: {
                        Image(systemName: "arrow.left.arrow.right")
                    }
                    Picker("到達站", selection: $destination) {
                        ForEach(RailStation.allStations) { station in
                            Text(station.displayName).tag(station)
                        }
                    }
                }
                .padding()

                DatePicker(
                    "查詢日期",
                    selection: $selectedDate,
                    in: SelectableDateRange.upcoming,
                    displayedComponents: .date
                )
                .datePickerStyle(.compact)
                .padding(.horizontal)
                .padding(.bottom, 8)

                content
            }
            .navigationTitle("台鐵時刻表")
            .navigationBarTitleDisplayMode(.inline)
            .task(id: "\(origin.id)-\(destination.id)-\(dateString)") {
                await loadData()
            }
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
        } else if entries.isEmpty {
            Text("查無班次資料")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if upcomingEntries.isEmpty {
            Text(isSelectedDateToday ? "今日剩餘時間已無班次" : "查無班次資料")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            // 每 7 筆一頁，左右滑動切換。每一列改成卡片式設計：
            // 左邊是出發時間、右邊是抵達時間，中間箭頭上方是車種、下方是車次號碼，
            // 模仿高鐵訂票 App 常見的時刻表呈現方式。
            TabView {
                ForEach(pages.indices, id: \.self) { pageIndex in
                    List(pages[pageIndex]) { entry in
                        VStack(spacing: 8) {
                            HStack {
                                Text(entry.originStopTime.departureTime)
                                    .font(.title2.bold())

                                Spacer()

                                VStack(spacing: 2) {
                                    Text(entry.trainInfo.displayTypeName)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Image(systemName: "arrow.right")
                                        .foregroundStyle(.secondary)
                                    Text(entry.trainInfo.trainNo)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Text(entry.destinationStopTime.arrivalTime)
                                    .font(.title2.bold())
                            }

                            Divider()

                            // 行車時間：用小時鐘圖示 + 總花費時間，
                            // 靠左對齊，跟上面時間欄位的排版分開來看很清楚。
                            HStack {
                                Image(systemName: "clock")
                                Text(entry.travelDurationText)
                                Spacer()
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 8)
                        .listRowSeparator(.hidden)
                        .listRowBackground(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color(.secondarySystemBackground))
                                .padding(.vertical, 4)
                        )
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    // 讓每一頁的內容底部多留一點空間，
                    // 避免最後一列卡片被下面的分頁點點蓋住。
                    // 台鐵每張卡片比高鐵多一行「車種」文字，整體比較高，
                    // 所以底部要留的空間也要跟著加大，24 不夠用。
                    .safeAreaInset(edge: .bottom) {
                        Color.clear.frame(height: 44)
                    }
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .automatic))
        }
    }

    private func loadData() async {
        isLoading = true
        errorMessage = nil
        do {
            entries = try await service.fetchTimetable(from: origin, to: destination, date: dateString)
        } catch {
            errorMessage = "查詢失敗，請檢查網路連線或 TDX 帳密後重試。"
        }
        isLoading = false
    }
}

#Preview {
    TrainScheduleView(service: PreviewTRAService())
}

import SwiftUI

/// 查詢高鐵「起訖站」時刻表的畫面，架構跟 TrainScheduleView（台鐵）完全一樣，
/// 預設高鐵桃園 → 台北，因為這是這個 App 原本最主要想解決的需求
/// （中大 → 高鐵桃園站，接下來再轉高鐵到其他地方）。
struct THSRScheduleView: View {
    @State private var origin: THSRStation = .taoyuan
    @State private var destination: THSRStation = .taipei
    @State private var entries: [THSRTimetableEntry] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedDate: Date = Date()

    private let service: THSRDataFetching

    init(service: THSRDataFetching = THSRService()) {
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

    // 目前時間的 HH:mm 字串，用來判斷哪些班次已經開走了。
    private var currentTimeString: String {
        SharedDateFormatters.clockTime.string(from: Date())
    }

    /// 只留下現在還搭得到的班次，清單自然從最接近現在的時間開始。
    private var upcomingEntries: [THSRTimetableEntry] {
        guard isSelectedDateToday else { return entries }
        return entries.filter { $0.originStopTime.departureTime >= currentTimeString }
    }

    /// 每頁最多顯示幾筆班次資料，畫面上左右滑動瀏覽。
    private static let entriesPerPage = 5

    /// 把還沒開走的班次切成一頁一頁。
    private var pages: [[THSRTimetableEntry]] {
        upcomingEntries.chunked(into: Self.entriesPerPage)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Picker("出發站", selection: $origin) {
                        ForEach(THSRStation.allStations) { station in
                            Text(station.displayName).tag(station)
                        }
                    }
                    Button {
                        swap(&origin, &destination)
                    } label: {
                        Image(systemName: "arrow.left.arrow.right")
                    }
                    Picker("到達站", selection: $destination) {
                        ForEach(THSRStation.allStations) { station in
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
            .navigationTitle("高鐵時刻表")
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
            // 每 7 筆一頁，左右滑動切換。跟台鐵一樣改成卡片式設計：
            // 左邊出發時間、右邊抵達時間、中間箭頭下方顯示車次號碼
            // （高鐵沒有車種分類，所以箭頭上方不用另外放文字）。
            TabView {
                ForEach(pages.indices, id: \.self) { pageIndex in
                    List(pages[pageIndex]) { entry in
                        VStack(spacing: 8) {
                            HStack {
                                Text(entry.originStopTime.departureTime)
                                    .font(.title2.bold())

                                Spacer()

                                VStack(spacing: 2) {
                                    Image(systemName: "arrow.right")
                                        .foregroundStyle(.secondary)
                                    Text(entry.trainInfo.displayTrainNo)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Text(entry.destinationStopTime.arrivalTime)
                                    .font(.title2.bold())
                            }

                            Divider()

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
                    .safeAreaInset(edge: .bottom) {
                        Color.clear.frame(height: 24)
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
    THSRScheduleView(service: PreviewTHSRService())
}

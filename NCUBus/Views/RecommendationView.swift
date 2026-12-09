import SwiftUI

/// 推薦路線畫面：選一個校內站牌、一個台北或南港，
/// 再選要接高鐵還是台鐵，App 會把公車跟高鐵/台鐵的時刻表組合起來，
/// 給出幾條建議路線 —— 這就是整個 App 一開始想解決的核心問題。
struct RecommendationView: View {
    @State private var origin: RecommendationPoint = .campus
    @State private var destination: RecommendationPoint = .taipei
    @State private var mode: TransitMode = .thsr
    @State private var recommendations: [RouteRecommendation] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    @ObservedObject private var settings: RecommendationSettings

    private let busService: BusDataFetching
    private let traService: TRADataFetching
    private let thsrService: THSRDataFetching

    init(
        busService: BusDataFetching = BusService(),
        traService: TRADataFetching = TRAService(),
        thsrService: THSRDataFetching = THSRService(),
        settings: RecommendationSettings = .shared
    ) {
        self.busService = busService
        self.traService = traService
        self.thsrService = thsrService
        self.settings = settings
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Picker("出發地", selection: $origin) {
                        ForEach(RecommendationPoint.all) { point in
                            Text(point.displayName).tag(point)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    Button {
                        swap(&origin, &destination)
                    } label: {
                        Image(systemName: "arrow.left.arrow.right")
                    }
                    .frame(width: 32)

                    Picker("目的地", selection: $destination) {
                        ForEach(RecommendationPoint.all) { point in
                            Text(point.displayName).tag(point)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal)
                .padding(.top)

                Picker("轉乘方式", selection: $mode) {
                    ForEach(TransitMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                content
            }
            .navigationTitle("推薦路線")
            .navigationBarTitleDisplayMode(.inline)
            .task(id: "\(origin.id)-\(destination.id)-\(mode.rawValue)-\(settings.transferBufferMinutes)-\(settings.maxConnectionWaitMinutes)") {
                await loadRecommendations()
            }
            .refreshable { await loadRecommendations() }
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
                    Task { await loadRecommendations() }
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if origin.isCampus == destination.isCampus {
            Text("請選一個校內站牌，搭配台北或南港，才能規劃轉乘路線")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if recommendations.isEmpty {
            Text("目前查無可行的建議路線")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(recommendations) { recommendation in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Spacer()
                        ShareLink(item: shareText(for: recommendation)) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    if recommendation.outbound {
                        // 校內出發：先搭確定的那一班公車，下車後再挑鐵路（1～2 個選項）。
                        rows(titles: recommendation.busLegTitles, texts: recommendation.busLegTexts)
                        arrowDivider
                        rows(titles: recommendation.railLegTitles, texts: recommendation.railLegTexts)
                    } else {
                        // 從台北/南港回校：先搭確定的那一班鐵路，下車後再挑公車（1～2 個選項）。
                        rows(titles: recommendation.railLegTitles, texts: recommendation.railLegTexts)
                        arrowDivider
                        rows(titles: recommendation.busLegTitles, texts: recommendation.busLegTexts)
                    }

                    if !recommendation.isFeasible {
                        Label("轉乘時間較緊，建議提早出發", systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.vertical, 6)
            }
            .listStyle(.plain)
        }
    }

    private var arrowDivider: some View {
        Image(systemName: "arrow.down")
            .foregroundStyle(.secondary)
            .font(.caption)
    }

    /// 一段路線可能有 1～2 個選項可以選，各自一行。
    @ViewBuilder
    private func rows(titles: [String], texts: [String]) -> some View {
        ForEach(Array(zip(titles, texts).enumerated()), id: \.offset) { _, pair in
            legRow(title: pair.0, text: pair.1)
        }
    }

    private func legRow(title: String, text: String) -> some View {
        HStack {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Spacer()
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    /// 把一條建議路線整理成一段可以分享出去的文字，
    /// 依照畫面上的順序（校內出發先公車、回程先鐵路）排列，
    /// 這樣分享出去的內容跟畫面看到的一致，不會讓收到的人搞混順序。
    private func shareText(for recommendation: RouteRecommendation) -> String {
        var lines = ["\(origin.displayName) → \(destination.displayName)（\(mode.displayName)）"]

        func appendLegs(titles: [String], texts: [String]) {
            for (title, text) in zip(titles, texts) {
                lines.append("\(title)：\(text)")
            }
        }

        if recommendation.outbound {
            appendLegs(titles: recommendation.busLegTitles, texts: recommendation.busLegTexts)
            appendLegs(titles: recommendation.railLegTitles, texts: recommendation.railLegTexts)
        } else {
            appendLegs(titles: recommendation.railLegTitles, texts: recommendation.railLegTexts)
            appendLegs(titles: recommendation.busLegTitles, texts: recommendation.busLegTexts)
        }

        if !recommendation.isFeasible {
            lines.append("（轉乘時間較緊，建議提早出發）")
        }

        return lines.joined(separator: "\n")
    }

    private func loadRecommendations() async {
        guard origin.isCampus != destination.isCampus else {
            recommendations = []
            return
        }
        isLoading = true
        errorMessage = nil
        let engine = RecommendationEngine(
            busService: busService,
            traService: traService,
            thsrService: thsrService,
            transferBufferMinutes: settings.transferBufferMinutes,
            maxConnectionWaitMinutes: settings.maxConnectionWaitMinutes
        )
        do {
            recommendations = try await engine.recommend(from: origin, to: destination, mode: mode)
        } catch {
            // 跟「今天真的沒有可行路線」（recommendations 為空陣列）分開處理：
            // 這裡是查詢本身失敗（網路、TDX 認證、解碼），要讓使用者看得出
            // 差異，而不是都顯示「查無可行路線」。
            recommendations = []
            errorMessage = "查詢路線時發生問題，請檢查網路連線後重試"
        }
        isLoading = false
    }
}

#Preview {
    RecommendationView()
}

import Foundation

/// 推薦路線畫面裡，出發／目的地下拉選單可以選的地點。
enum RecommendationPoint: Hashable, Identifiable {
    case campus
    case taipei
    case nangang

    var id: String { displayName }

    var displayName: String {
        switch self {
        case .campus: return "中央大學"
        case .taipei: return "台北"
        case .nangang: return "南港"
        }
    }

    /// 是不是校內（另一種就是台北／南港這種城市地點）。
    var isCampus: Bool {
        self == .campus
    }

    static let all: [RecommendationPoint] = [.campus, .taipei, .nangang]
}

import Foundation

/// 推薦路線要接高鐵還是台鐵。
enum TransitMode: String, CaseIterable, Identifiable, Hashable {
    case thsr
    case tra

    var id: Self { self }

    var displayName: String {
        switch self {
        case .thsr: return "高鐵"
        case .tra: return "台鐵"
        }
    }
}

import Foundation
import Combine

/// 使用者標記的「最愛車站」，存在 UserDefaults 裡（存車站 ID 的陣列，順序就是
/// 使用者自己拖曳排好的順序），下次開啟 App 一樣記得，用來讓「即時看板」「站到站」
/// 都可以快速跳到常查的車站，不用每次都重新選路線、選車站。
///
/// 用陣列而不是 Set，是因為收藏清單需要記住「使用者排的順序」，
/// Set 本身沒有順序可言。
final class FavoriteStationsStore: ObservableObject {
    static let shared = FavoriteStationsStore()

    private static let key = "favoriteStations.stationIDs"

    @Published private(set) var stationIDs: [String] {
        didSet { userDefaults.set(stationIDs, forKey: Self.key) }
    }

    private let userDefaults: UserDefaults

    /// 允許在測試或 Preview 裡建立獨立的實例，避免互相汙染彼此的 UserDefaults 狀態
    /// （做法跟 RecommendationSettings 一樣）。
    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        self.stationIDs = userDefaults.stringArray(forKey: Self.key) ?? []
    }

    func isFavorite(_ station: MetroStation) -> Bool {
        stationIDs.contains(station.id)
    }

    /// 還沒收藏就加到最後面，已經收藏就移除。
    func toggle(_ station: MetroStation) {
        if let index = stationIDs.firstIndex(of: station.id) {
            stationIDs.remove(at: index)
        } else {
            stationIDs.append(station.id)
        }
    }

    /// 依照使用者排好的順序回傳目前收藏的車站。
    var favoriteStations: [MetroStation] {
        stationIDs.compactMap { id in MetroStation.station(withID: id) }
    }

    /// 拖曳調整收藏清單的順序，用法跟 List 的 onMove 一樣（一組來源索引搬到目的索引）。
    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        stationIDs.move(fromOffsets: source, toOffset: destination)
    }
}

private extension Array {
    /// 標準函式庫沒有內建這個方法（跟 List 的 onMove 搭配時很常用），
    /// 自己實作：先把要搬的元素拿出來，再插回目的位置。
    mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let itemsToMove = source.map { self[$0] }
        let itemsBeforeDestination = source.filter { $0 < destination }.count
        for index in source.sorted(by: >) {
            remove(at: index)
        }
        insert(contentsOf: itemsToMove, at: destination - itemsBeforeDestination)
    }
}

import Foundation

/// 台北捷運的路線（不含新北捷運環狀線——目前只接 TRTC 台北捷運公司的資料）。
enum MetroLine: String, CaseIterable, Identifiable, Hashable {
    // 刻意把 .r 排在 .bl 正後面（不是照字母或路線編號排序），是因為畫面上
    // 這兩條線本來就常常放在一起選（見 userSelectableLines），讓兩者在
    // allCases 的順序裡本來就相鄰，不用另外維護一份順序不同的清單。
    case bl = "BL"
    case r = "R"
    case br = "BR"
    case g = "G"
    case o = "O"

    var id: Self { self }

    var displayName: String {
        switch self {
        case .bl: return "板南線"
        case .br: return "文湖線"
        case .g: return "松山新店線"
        case .o: return "中和新蘆線"
        case .r: return "淡水信義線"
        }
    }
}

extension MetroLine {
    /// 目前開放使用者在畫面上選的路線清單。
    ///
    /// 只先開淡水信義線、板南線兩條，是因為只有這兩條的即時時刻表目前有
    /// 可靠資料來源可用（見 MetroStaticScheduleService 開頭註解）：
    /// 松山新店線、中和新蘆線的即時看板／時刻表資料還沒有對應的來源，
    /// 硬開放選了也只會一直顯示查無資料，不如先不要讓使用者選得到，
    /// 減少困惑。之後有資料來源了，把這個陣列加回 .g／.o 即可，
    /// 不用改動任何用到這個陣列的畫面程式碼。
    ///
    /// 保留跟 CaseIterable.allCases 一樣的相對順序（.bl 在 .r 前面），
    /// 這樣「預設路線＝第一條路線」這類邏輯（例如即時看板一開始預設站）
    /// 行為不會因為改成這個限縮清單而跟著變。
    static let userSelectableLines: [MetroLine] = [.bl, .r]
}

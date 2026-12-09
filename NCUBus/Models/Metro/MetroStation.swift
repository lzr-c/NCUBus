import Foundation

/// 代表一個台北捷運車站。
///
/// 跟 RailStation／THSRStation 用法一樣：id 是 TDX 的車站代碼，
/// 用來查即時到站看板；line 記錄這站屬於哪條路線，方便「選路線 → 篩選車站」。
///
/// 資料來源：TDX `/Rail/Metro/Station/TRTC`，整理進來的固定清單，
/// 之後臺北捷運公司如果調整站名或新增車站，重新查一次、更新這個陣列即可。
struct MetroStation: Identifiable, Hashable {
    let id: String
    let displayName: String
    let line: MetroLine
}

extension MetroStation {
    static let allStations: [MetroStation] = [
    MetroStation(id: "BL01", displayName: "頂埔", line: .bl),
    MetroStation(id: "BL02", displayName: "永寧", line: .bl),
    MetroStation(id: "BL03", displayName: "土城", line: .bl),
    MetroStation(id: "BL04", displayName: "海山", line: .bl),
    MetroStation(id: "BL05", displayName: "亞東醫院", line: .bl),
    MetroStation(id: "BL06", displayName: "府中", line: .bl),
    MetroStation(id: "BL07", displayName: "板橋", line: .bl),
    MetroStation(id: "BL08", displayName: "新埔", line: .bl),
    MetroStation(id: "BL09", displayName: "江子翠", line: .bl),
    MetroStation(id: "BL10", displayName: "龍山寺", line: .bl),
    MetroStation(id: "BL11", displayName: "西門", line: .bl),
    MetroStation(id: "BL12", displayName: "台北車站", line: .bl),
    MetroStation(id: "BL13", displayName: "善導寺", line: .bl),
    MetroStation(id: "BL14", displayName: "忠孝新生", line: .bl),
    MetroStation(id: "BL15", displayName: "忠孝復興", line: .bl),
    MetroStation(id: "BL16", displayName: "忠孝敦化", line: .bl),
    MetroStation(id: "BL17", displayName: "國父紀念館", line: .bl),
    MetroStation(id: "BL18", displayName: "市政府", line: .bl),
    MetroStation(id: "BL19", displayName: "永春", line: .bl),
    MetroStation(id: "BL20", displayName: "後山埤", line: .bl),
    MetroStation(id: "BL21", displayName: "昆陽", line: .bl),
    MetroStation(id: "BL22", displayName: "南港", line: .bl),
    MetroStation(id: "BL23", displayName: "南港展覽館", line: .bl),
    MetroStation(id: "BR01", displayName: "動物園", line: .br),
    MetroStation(id: "BR02", displayName: "木柵", line: .br),
    MetroStation(id: "BR03", displayName: "萬芳社區", line: .br),
    MetroStation(id: "BR04", displayName: "萬芳醫院", line: .br),
    MetroStation(id: "BR05", displayName: "辛亥", line: .br),
    MetroStation(id: "BR06", displayName: "麟光", line: .br),
    MetroStation(id: "BR07", displayName: "六張犁", line: .br),
    MetroStation(id: "BR08", displayName: "科技大樓", line: .br),
    MetroStation(id: "BR09", displayName: "大安", line: .br),
    MetroStation(id: "BR10", displayName: "忠孝復興", line: .br),
    MetroStation(id: "BR11", displayName: "南京復興", line: .br),
    MetroStation(id: "BR12", displayName: "中山國中", line: .br),
    MetroStation(id: "BR13", displayName: "松山機場", line: .br),
    MetroStation(id: "BR14", displayName: "大直", line: .br),
    MetroStation(id: "BR15", displayName: "劍南路", line: .br),
    MetroStation(id: "BR16", displayName: "西湖", line: .br),
    MetroStation(id: "BR17", displayName: "港墘", line: .br),
    MetroStation(id: "BR18", displayName: "文德", line: .br),
    MetroStation(id: "BR19", displayName: "內湖", line: .br),
    MetroStation(id: "BR20", displayName: "大湖公園", line: .br),
    MetroStation(id: "BR21", displayName: "葫洲", line: .br),
    MetroStation(id: "BR22", displayName: "東湖", line: .br),
    MetroStation(id: "BR23", displayName: "南港軟體園區", line: .br),
    MetroStation(id: "BR24", displayName: "南港展覽館", line: .br),
    MetroStation(id: "G01", displayName: "新店", line: .g),
    MetroStation(id: "G02", displayName: "新店區公所", line: .g),
    MetroStation(id: "G03", displayName: "七張", line: .g),
    MetroStation(id: "G04", displayName: "大坪林", line: .g),
    MetroStation(id: "G05", displayName: "景美", line: .g),
    MetroStation(id: "G06", displayName: "萬隆", line: .g),
    MetroStation(id: "G07", displayName: "公館", line: .g),
    MetroStation(id: "G08", displayName: "台電大樓", line: .g),
    MetroStation(id: "G09", displayName: "古亭", line: .g),
    MetroStation(id: "G10", displayName: "中正紀念堂", line: .g),
    MetroStation(id: "G11", displayName: "小南門", line: .g),
    MetroStation(id: "G12", displayName: "西門", line: .g),
    MetroStation(id: "G13", displayName: "北門", line: .g),
    MetroStation(id: "G14", displayName: "中山", line: .g),
    MetroStation(id: "G15", displayName: "松江南京", line: .g),
    MetroStation(id: "G16", displayName: "南京復興", line: .g),
    MetroStation(id: "G17", displayName: "台北小巨蛋", line: .g),
    MetroStation(id: "G18", displayName: "南京三民", line: .g),
    MetroStation(id: "G19", displayName: "松山", line: .g),
    MetroStation(id: "G03A", displayName: "小碧潭", line: .g),
    MetroStation(id: "O01", displayName: "南勢角", line: .o),
    MetroStation(id: "O02", displayName: "景安", line: .o),
    MetroStation(id: "O03", displayName: "永安市場", line: .o),
    MetroStation(id: "O04", displayName: "頂溪", line: .o),
    MetroStation(id: "O05", displayName: "古亭", line: .o),
    MetroStation(id: "O06", displayName: "東門", line: .o),
    MetroStation(id: "O07", displayName: "忠孝新生", line: .o),
    MetroStation(id: "O08", displayName: "松江南京", line: .o),
    MetroStation(id: "O09", displayName: "行天宮", line: .o),
    MetroStation(id: "O10", displayName: "中山國小", line: .o),
    MetroStation(id: "O11", displayName: "民權西路", line: .o),
    MetroStation(id: "O12", displayName: "大橋頭", line: .o),
    MetroStation(id: "O13", displayName: "台北橋", line: .o),
    MetroStation(id: "O14", displayName: "菜寮", line: .o),
    MetroStation(id: "O15", displayName: "三重", line: .o),
    MetroStation(id: "O16", displayName: "先嗇宮", line: .o),
    MetroStation(id: "O17", displayName: "頭前庄", line: .o),
    MetroStation(id: "O18", displayName: "新莊", line: .o),
    MetroStation(id: "O19", displayName: "輔大", line: .o),
    MetroStation(id: "O20", displayName: "丹鳳", line: .o),
    MetroStation(id: "O21", displayName: "迴龍", line: .o),
    MetroStation(id: "O50", displayName: "三重國小", line: .o),
    MetroStation(id: "O51", displayName: "三和國中", line: .o),
    MetroStation(id: "O52", displayName: "徐匯中學", line: .o),
    MetroStation(id: "O53", displayName: "三民高中", line: .o),
    MetroStation(id: "O54", displayName: "蘆洲", line: .o),
    // 廣慈/奉天宮（R01）先拿掉：信義線東延段雖然已經通車，但這一站在
    // MetroTravelGraph 裡本來就沒有連到任何邊（一直是孤兒站，見
    // MetroStaticScheduleService 開頭說明——TDX 整站查不到資料），選單裡
    // 讓使用者選得到只會一路查無資料，不如先不要顯示；等 TDX／路網圖
    // 真的補齊這一站的資料，再加回來即可。
    MetroStation(id: "R02", displayName: "象山", line: .r),
    MetroStation(id: "R03", displayName: "台北101/世貿", line: .r),
    MetroStation(id: "R04", displayName: "信義安和", line: .r),
    MetroStation(id: "R05", displayName: "大安", line: .r),
    MetroStation(id: "R06", displayName: "大安森林公園", line: .r),
    MetroStation(id: "R07", displayName: "東門", line: .r),
    MetroStation(id: "R08", displayName: "中正紀念堂", line: .r),
    MetroStation(id: "R09", displayName: "台大醫院", line: .r),
    MetroStation(id: "R10", displayName: "台北車站", line: .r),
    MetroStation(id: "R11", displayName: "中山", line: .r),
    MetroStation(id: "R12", displayName: "雙連", line: .r),
    MetroStation(id: "R13", displayName: "民權西路", line: .r),
    MetroStation(id: "R14", displayName: "圓山", line: .r),
    MetroStation(id: "R15", displayName: "劍潭", line: .r),
    MetroStation(id: "R16", displayName: "士林", line: .r),
    MetroStation(id: "R17", displayName: "芝山", line: .r),
    MetroStation(id: "R18", displayName: "明德", line: .r),
    MetroStation(id: "R19", displayName: "石牌", line: .r),
    MetroStation(id: "R20", displayName: "唭哩岸", line: .r),
    MetroStation(id: "R21", displayName: "奇岩", line: .r),
    MetroStation(id: "R22", displayName: "北投", line: .r),
    MetroStation(id: "R23", displayName: "復興崗", line: .r),
    MetroStation(id: "R24", displayName: "忠義", line: .r),
    MetroStation(id: "R25", displayName: "關渡", line: .r),
    MetroStation(id: "R26", displayName: "竹圍", line: .r),
    MetroStation(id: "R27", displayName: "紅樹林", line: .r),
    MetroStation(id: "R28", displayName: "淡水", line: .r),
    MetroStation(id: "R22A", displayName: "新北投", line: .r),
    ]

    /// allStations 依代碼分組好的查找表，給 station(withID:) 用——
    /// allStations 本身固定不會在執行期間變動，只分組一次，之後每次
    /// 用車站代碼查車站都是字典的 O(1) 查找，不用每次都線性掃過整份
    /// 車站清單（呼叫端很多地方會用「上車站代碼」反查是哪個 MetroStation，
    /// 例如 MetroTripEstimator 借鄰站資料時）。
    private static let stationsByID: [String: MetroStation] = Dictionary(uniqueKeysWithValues: allStations.map { ($0.id, $0) })

    /// 用車站代碼查對應的 MetroStation，查不到（代碼打錯字）就回傳 nil。
    static func station(withID stationID: String) -> MetroStation? {
        stationsByID[stationID]
    }

    /// stations(on:) 依路線分組好的查找表，同樣的理由（見 stationsByID 的
    /// 說明）：allStations 固定不變，只分組一次，之後查某條線有哪些站
    /// 都是字典查找，不用每次都重新 filter 一次全部車站。
    private static let stationsByLine: [MetroLine: [MetroStation]] = Dictionary(grouping: allStations, by: \.line)

    static func stations(on line: MetroLine) -> [MetroStation] {
        stationsByLine[line] ?? []
    }

    /// 切換到某條線時，預設要跳到哪一站——不是永遠用陣列裡排第一的站
    /// （那一站對使用者不見得有意義，例如板南線第一站是頂埔，但多數人
    /// 更常從台北車站進出），讓常用的路線各自有一個比較實用的預設值。
    /// 沒有特別指定預設站的路線（例如還沒開放選的松山新店線、中和新蘆線），
    /// 就照舊退回陣列第一站。
    static func defaultStation(on line: MetroLine) -> MetroStation {
        let defaultStationID: String?
        switch line {
        case .r: defaultStationID = "R26"   // 竹圍
        case .bl: defaultStationID = "BL12" // 台北車站
        case .br, .g, .o: defaultStationID = nil
        }

        if let defaultStationID, let match = station(withID: defaultStationID) {
            return match
        }
        // 理論上不會走到這裡（上面的代碼都是真實存在的車站），保險起見還是
        // 退回陣列第一站，避免萬一代碼打錯字就整個當掉。
        return stations(on: line).first!
    }
}

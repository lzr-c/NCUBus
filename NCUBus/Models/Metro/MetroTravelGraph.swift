import Foundation

/// 兩個相鄰車站（或同名轉乘站）之間的一段「邊」，用來組成整個捷運路網的圖。
///
/// - terminusStationName：沿著這個方向搭下去，這條路線最後會到哪一站——
///   跟即時到站看板的 `DestinationStationName`（車頭方向）是同一個概念，
///   拿到路徑之後，可以直接用這個欄位去對照看板上哪一筆資料是「這個方向」的車，
///   不用另外重新判斷方向。
/// - isTransfer：true 代表這不是真的搭車區間，而是「同一個地點、換另一條線」，
///   權重是估計的轉乘時間（走路、等紅綠燈之類），不對應到看板資料。
struct MetroTravelEdge {
    let from: String
    let to: String
    let seconds: Int
    let terminusStationName: String?
    let isTransfer: Bool
}

/// 台北捷運路網圖的邊清單，資料來源是 TDX `/Rail/Metro/S2STravelTime/TRTC`
/// （站對站行車時間）加上依站名自動配對出來的轉乘邊。
///
/// 之所以做成靜態資料而不是每次都重新打 API，是因為行車時間本來就不太會變
/// （班表調整才會變），跟車站清單一樣用同樣的方式（curl 查詢後）整理進來。
enum MetroTravelGraph {
    static let edges: [MetroTravelEdge] = [
    MetroTravelEdge(from: "BL23", to: "BL22", seconds: 112, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL22", to: "BL23", seconds: 112, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL22", to: "BL21", seconds: 133, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL21", to: "BL22", seconds: 133, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL21", to: "BL20", seconds: 132, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL20", to: "BL21", seconds: 132, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL20", to: "BL19", seconds: 105, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL19", to: "BL20", seconds: 105, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL19", to: "BL18", seconds: 112, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL18", to: "BL19", seconds: 112, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL18", to: "BL17", seconds: 105, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL17", to: "BL18", seconds: 105, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL17", to: "BL16", seconds: 99, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL16", to: "BL17", seconds: 99, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL16", to: "BL15", seconds: 93, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL15", to: "BL16", seconds: 93, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL15", to: "BL14", seconds: 130, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL14", to: "BL15", seconds: 130, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL14", to: "BL13", seconds: 121, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL13", to: "BL14", seconds: 121, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL13", to: "BL12", seconds: 91, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL12", to: "BL13", seconds: 91, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL12", to: "BL11", seconds: 162, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL11", to: "BL12", seconds: 162, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL11", to: "BL10", seconds: 145, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL10", to: "BL11", seconds: 145, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL10", to: "BL09", seconds: 221, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL09", to: "BL10", seconds: 221, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL09", to: "BL08", seconds: 105, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL08", to: "BL09", seconds: 105, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL08", to: "BL07", seconds: 135, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL07", to: "BL08", seconds: 135, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL07", to: "BL06", seconds: 95, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL06", to: "BL07", seconds: 95, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL06", to: "BL05", seconds: 130, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL05", to: "BL06", seconds: 130, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL05", to: "BL04", seconds: 168, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL04", to: "BL05", seconds: 168, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL04", to: "BL03", seconds: 132, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL03", to: "BL04", seconds: 132, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL03", to: "BL02", seconds: 121, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL02", to: "BL03", seconds: 121, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL02", to: "BL01", seconds: 208, terminusStationName: "頂埔", isTransfer: false),
    MetroTravelEdge(from: "BL01", to: "BL02", seconds: 208, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL23", to: "BL22", seconds: 112, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL22", to: "BL23", seconds: 112, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL22", to: "BL21", seconds: 133, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL21", to: "BL22", seconds: 133, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL21", to: "BL20", seconds: 132, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL20", to: "BL21", seconds: 132, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL20", to: "BL19", seconds: 105, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL19", to: "BL20", seconds: 105, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL19", to: "BL18", seconds: 112, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL18", to: "BL19", seconds: 112, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL18", to: "BL17", seconds: 105, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL17", to: "BL18", seconds: 105, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL17", to: "BL16", seconds: 99, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL16", to: "BL17", seconds: 99, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL16", to: "BL15", seconds: 93, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL15", to: "BL16", seconds: 93, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL15", to: "BL14", seconds: 130, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL14", to: "BL15", seconds: 130, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL14", to: "BL13", seconds: 121, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL13", to: "BL14", seconds: 121, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL13", to: "BL12", seconds: 91, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL12", to: "BL13", seconds: 91, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL12", to: "BL11", seconds: 162, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL11", to: "BL12", seconds: 162, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL11", to: "BL10", seconds: 145, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL10", to: "BL11", seconds: 145, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL10", to: "BL09", seconds: 221, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL09", to: "BL10", seconds: 221, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL09", to: "BL08", seconds: 105, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL08", to: "BL09", seconds: 105, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL08", to: "BL07", seconds: 135, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL07", to: "BL08", seconds: 135, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL07", to: "BL06", seconds: 95, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL06", to: "BL07", seconds: 95, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BL06", to: "BL05", seconds: 130, terminusStationName: "亞東醫院", isTransfer: false),
    MetroTravelEdge(from: "BL05", to: "BL06", seconds: 130, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR24", to: "BR23", seconds: 78, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR23", to: "BR24", seconds: 78, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR23", to: "BR22", seconds: 110, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR22", to: "BR23", seconds: 110, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR22", to: "BR21", seconds: 103, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR21", to: "BR22", seconds: 103, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR21", to: "BR20", seconds: 146, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR20", to: "BR21", seconds: 146, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR20", to: "BR19", seconds: 96, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR19", to: "BR20", seconds: 96, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR19", to: "BR18", seconds: 103, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR18", to: "BR19", seconds: 103, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR18", to: "BR17", seconds: 97, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR17", to: "BR18", seconds: 97, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR17", to: "BR16", seconds: 90, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR16", to: "BR17", seconds: 90, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR16", to: "BR15", seconds: 135, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR15", to: "BR16", seconds: 135, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR15", to: "BR14", seconds: 128, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR14", to: "BR15", seconds: 128, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR14", to: "BR13", seconds: 197, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR13", to: "BR14", seconds: 197, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR13", to: "BR12", seconds: 167, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR12", to: "BR13", seconds: 167, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR12", to: "BR11", seconds: 91, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR11", to: "BR12", seconds: 91, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR11", to: "BR10", seconds: 116, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR10", to: "BR11", seconds: 116, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR10", to: "BR09", seconds: 112, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR09", to: "BR10", seconds: 112, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR09", to: "BR08", seconds: 99, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR08", to: "BR09", seconds: 99, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR08", to: "BR07", seconds: 147, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR07", to: "BR08", seconds: 147, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR07", to: "BR06", seconds: 97, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR06", to: "BR07", seconds: 97, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR06", to: "BR05", seconds: 149, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR05", to: "BR06", seconds: 149, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR05", to: "BR04", seconds: 131, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR04", to: "BR05", seconds: 131, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR04", to: "BR03", seconds: 124, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR03", to: "BR04", seconds: 124, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR03", to: "BR02", seconds: 72, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR02", to: "BR03", seconds: 72, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "BR02", to: "BR01", seconds: 92, terminusStationName: "動物園", isTransfer: false),
    MetroTravelEdge(from: "BR01", to: "BR02", seconds: 92, terminusStationName: "南港展覽館", isTransfer: false),
    MetroTravelEdge(from: "G19", to: "G18", seconds: 138, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G18", to: "G19", seconds: 138, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G18", to: "G17", seconds: 129, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G17", to: "G18", seconds: 129, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G17", to: "G16", seconds: 111, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G16", to: "G17", seconds: 111, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G16", to: "G15", seconds: 125, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G15", to: "G16", seconds: 125, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G15", to: "G14", seconds: 141, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G14", to: "G15", seconds: 141, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G14", to: "G13", seconds: 151, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G13", to: "G14", seconds: 151, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G13", to: "G12", seconds: 114, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G12", to: "G13", seconds: 114, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G12", to: "G11", seconds: 117, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G11", to: "G12", seconds: 117, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G11", to: "G10", seconds: 103, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G10", to: "G11", seconds: 103, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G10", to: "G09", seconds: 125, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G09", to: "G10", seconds: 125, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G09", to: "G08", seconds: 118, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G08", to: "G09", seconds: 118, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G08", to: "G07", seconds: 109, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G07", to: "G08", seconds: 109, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G07", to: "G06", seconds: 151, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G06", to: "G07", seconds: 151, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G06", to: "G05", seconds: 116, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G05", to: "G06", seconds: 116, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G05", to: "G04", seconds: 119, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G04", to: "G05", seconds: 119, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G04", to: "G03", seconds: 105, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G03", to: "G04", seconds: 105, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G03", to: "G02", seconds: 105, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G02", to: "G03", seconds: 105, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G02", to: "G01", seconds: 136, terminusStationName: "新店", isTransfer: false),
    MetroTravelEdge(from: "G01", to: "G02", seconds: 136, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G19", to: "G18", seconds: 138, terminusStationName: "台電大樓", isTransfer: false),
    MetroTravelEdge(from: "G18", to: "G19", seconds: 138, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G18", to: "G17", seconds: 129, terminusStationName: "台電大樓", isTransfer: false),
    MetroTravelEdge(from: "G17", to: "G18", seconds: 129, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G17", to: "G16", seconds: 111, terminusStationName: "台電大樓", isTransfer: false),
    MetroTravelEdge(from: "G16", to: "G17", seconds: 111, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G16", to: "G15", seconds: 125, terminusStationName: "台電大樓", isTransfer: false),
    MetroTravelEdge(from: "G15", to: "G16", seconds: 125, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G15", to: "G14", seconds: 141, terminusStationName: "台電大樓", isTransfer: false),
    MetroTravelEdge(from: "G14", to: "G15", seconds: 141, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G14", to: "G13", seconds: 151, terminusStationName: "台電大樓", isTransfer: false),
    MetroTravelEdge(from: "G13", to: "G14", seconds: 151, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G13", to: "G12", seconds: 114, terminusStationName: "台電大樓", isTransfer: false),
    MetroTravelEdge(from: "G12", to: "G13", seconds: 114, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G12", to: "G11", seconds: 117, terminusStationName: "台電大樓", isTransfer: false),
    MetroTravelEdge(from: "G11", to: "G12", seconds: 117, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G11", to: "G10", seconds: 103, terminusStationName: "台電大樓", isTransfer: false),
    MetroTravelEdge(from: "G10", to: "G11", seconds: 103, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G10", to: "G09", seconds: 125, terminusStationName: "台電大樓", isTransfer: false),
    MetroTravelEdge(from: "G09", to: "G10", seconds: 125, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G09", to: "G08", seconds: 118, terminusStationName: "台電大樓", isTransfer: false),
    MetroTravelEdge(from: "G08", to: "G09", seconds: 118, terminusStationName: "松山", isTransfer: false),
    MetroTravelEdge(from: "G03", to: "G03A", seconds: 203, terminusStationName: "小碧潭", isTransfer: false),
    MetroTravelEdge(from: "G03A", to: "G03", seconds: 203, terminusStationName: "七張", isTransfer: false),
    MetroTravelEdge(from: "O21", to: "O20", seconds: 168, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O20", to: "O21", seconds: 168, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O20", to: "O19", seconds: 138, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O19", to: "O20", seconds: 138, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O19", to: "O18", seconds: 162, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O18", to: "O19", seconds: 162, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O18", to: "O17", seconds: 119, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O17", to: "O18", seconds: 119, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O17", to: "O16", seconds: 133, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O16", to: "O17", seconds: 133, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O16", to: "O15", seconds: 167, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O15", to: "O16", seconds: 167, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O15", to: "O14", seconds: 109, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O14", to: "O15", seconds: 109, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O14", to: "O13", seconds: 122, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O13", to: "O14", seconds: 122, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O13", to: "O12", seconds: 152, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O12", to: "O13", seconds: 152, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O12", to: "O11", seconds: 98, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O11", to: "O12", seconds: 98, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O11", to: "O10", seconds: 105, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O10", to: "O11", seconds: 105, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O10", to: "O09", seconds: 126, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O09", to: "O10", seconds: 126, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O09", to: "O08", seconds: 108, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O08", to: "O09", seconds: 108, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O08", to: "O07", seconds: 132, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O07", to: "O08", seconds: 132, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O07", to: "O06", seconds: 174, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O06", to: "O07", seconds: 174, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O06", to: "O05", seconds: 241, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O05", to: "O06", seconds: 241, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O05", to: "O04", seconds: 220, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O04", to: "O05", seconds: 220, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O04", to: "O03", seconds: 132, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O03", to: "O04", seconds: 132, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O03", to: "O02", seconds: 119, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O02", to: "O03", seconds: 119, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O02", to: "O01", seconds: 125, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O01", to: "O02", seconds: 125, terminusStationName: "迴龍", isTransfer: false),
    MetroTravelEdge(from: "O54", to: "O53", seconds: 111, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O53", to: "O54", seconds: 111, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O53", to: "O52", seconds: 117, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O52", to: "O53", seconds: 117, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O52", to: "O51", seconds: 107, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O51", to: "O52", seconds: 107, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O51", to: "O50", seconds: 132, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O50", to: "O51", seconds: 132, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O50", to: "O12", seconds: 176, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O12", to: "O50", seconds: 176, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O12", to: "O11", seconds: 98, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O11", to: "O12", seconds: 98, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O11", to: "O10", seconds: 105, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O10", to: "O11", seconds: 105, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O10", to: "O09", seconds: 126, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O09", to: "O10", seconds: 126, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O09", to: "O08", seconds: 108, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O08", to: "O09", seconds: 108, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O08", to: "O07", seconds: 132, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O07", to: "O08", seconds: 132, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O07", to: "O06", seconds: 174, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O06", to: "O07", seconds: 174, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O06", to: "O05", seconds: 241, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O05", to: "O06", seconds: 241, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O05", to: "O04", seconds: 220, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O04", to: "O05", seconds: 220, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O04", to: "O03", seconds: 132, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O03", to: "O04", seconds: 132, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O03", to: "O02", seconds: 119, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O02", to: "O03", seconds: 119, terminusStationName: "蘆洲", isTransfer: false),
    MetroTravelEdge(from: "O02", to: "O01", seconds: 125, terminusStationName: "南勢角", isTransfer: false),
    MetroTravelEdge(from: "O01", to: "O02", seconds: 125, terminusStationName: "蘆洲", isTransfer: false),
    // 淡水信義線南下（往象山方向）的 terminusStationName：象山才是整條線
    // 真正的物理終點站，看板／時刻表上這個方向的目的地實際顯示的就是
    // 「象山」，不是中途站「大安」——「大安」以南、更接近象山端的路段
    // 過去用「大安」永遠比對不到看板資料，就是這個原因。
    MetroTravelEdge(from: "R28", to: "R27", seconds: 175, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R27", to: "R28", seconds: 175, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R27", to: "R26", seconds: 163, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R26", to: "R27", seconds: 163, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R26", to: "R25", seconds: 173, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R25", to: "R26", seconds: 173, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R25", to: "R24", seconds: 105, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R24", to: "R25", seconds: 105, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R24", to: "R23", seconds: 137, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R23", to: "R24", seconds: 137, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R23", to: "R22", seconds: 160, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R22", to: "R23", seconds: 160, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R22", to: "R21", seconds: 119, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R21", to: "R22", seconds: 119, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R21", to: "R20", seconds: 98, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R20", to: "R21", seconds: 98, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R20", to: "R19", seconds: 127, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R19", to: "R20", seconds: 127, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R19", to: "R18", seconds: 89, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R18", to: "R19", seconds: 89, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R18", to: "R17", seconds: 105, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R17", to: "R18", seconds: 105, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R17", to: "R16", seconds: 120, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R16", to: "R17", seconds: 120, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R16", to: "R15", seconds: 121, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R15", to: "R16", seconds: 121, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R15", to: "R14", seconds: 138, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R14", to: "R15", seconds: 138, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R14", to: "R13", seconds: 114, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R13", to: "R14", seconds: 114, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R13", to: "R12", seconds: 94, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R12", to: "R13", seconds: 94, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R12", to: "R11", seconds: 90, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R11", to: "R12", seconds: 90, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R11", to: "R10", seconds: 96, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R10", to: "R11", seconds: 96, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R10", to: "R09", seconds: 102, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R09", to: "R10", seconds: 102, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R09", to: "R08", seconds: 121, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R08", to: "R09", seconds: 121, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R08", to: "R07", seconds: 205, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R07", to: "R08", seconds: 205, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R07", to: "R06", seconds: 106, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R06", to: "R07", seconds: 106, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R06", to: "R05", seconds: 99, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R05", to: "R06", seconds: 99, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R05", to: "R04", seconds: 127, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R04", to: "R05", seconds: 127, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R04", to: "R03", seconds: 120, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R03", to: "R04", seconds: 120, terminusStationName: "淡水", isTransfer: false),
    MetroTravelEdge(from: "R03", to: "R02", seconds: 122, terminusStationName: "象山", isTransfer: false),
    MetroTravelEdge(from: "R02", to: "R03", seconds: 122, terminusStationName: "淡水", isTransfer: false),
    // 注意：淡水信義線北上（往北投／淡水方向）實際上有兩種真正的終點站牌
    // ——有些車只開到北投，有些會一路開到淡水（curl 驗證過 R10、R05 兩站
    // 北上方向的時刻表，"淡水"、"北投" 都真的出現過）。這裡不需要為了兩種
    // 終點站名各補一組重複的邊：MetroTripEstimator 找不到跟這裡填的終點站名
    // 完全相同的班次時，會退而求其次改用「方向編號」去配對同方向的其他班次
    // （北投也算），已經涵蓋了這個情況，不用在圖裡重複列一次一樣的路徑。
    MetroTravelEdge(from: "R22", to: "R22A", seconds: 157, terminusStationName: "新北投", isTransfer: false),
    MetroTravelEdge(from: "R22A", to: "R22", seconds: 157, terminusStationName: "北投", isTransfer: false),
    MetroTravelEdge(from: "BL23", to: "BR24", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "BR24", to: "BL23", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "BL15", to: "BR10", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "BR10", to: "BL15", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "BL14", to: "O07", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "O07", to: "BL14", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "BL12", to: "R10", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "R10", to: "BL12", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "BL11", to: "G12", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "G12", to: "BL11", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "BR11", to: "G16", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "G16", to: "BR11", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "BR09", to: "R05", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "R05", to: "BR09", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "G15", to: "O08", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "O08", to: "G15", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "G14", to: "R11", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "R11", to: "G14", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "G10", to: "R08", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "R08", to: "G10", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "G09", to: "O05", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "O05", to: "G09", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "O11", to: "R13", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "R13", to: "O11", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "O06", to: "R07", seconds: 180, terminusStationName: nil, isTransfer: true),
    MetroTravelEdge(from: "R07", to: "O06", seconds: 180, terminusStationName: nil, isTransfer: true),
    ]

    /// edges 按照出發站分組好的索引：BFS 每一步、或是單純查一條邊，都只
    /// 需要「這一站出發的邊」，不需要每次都把整個 edges 陣列（全路網幾百條
    /// 邊）從頭掃一遍再挑出符合的——尤其 stationDistances／reachableStationIDs
    /// 常常在畫面上每一筆看板資料都被呼叫到，edges 本身在 App 一開始就固定
    /// 不會變，用 static let 只分組一次，之後每次查詢都是字典的 O(1) 查找。
    /// 跟 edges 本身一樣是純資料，不影響 BFS 的走法或結果。
    private static let edgesByOrigin: [String: [MetroTravelEdge]] = Dictionary(grouping: edges, by: \.from)

    /// 查「從某一站到另一站，且不是轉乘」的那一條搭車邊——跟
    /// edgesByOrigin 用同一份分組結果，只是額外挑出目的地、排除轉乘邊，
    /// 給 MetroTripEstimator 借鄰站資料時用（沿線一站一站地找搭乘秒數），
    /// 免得呼叫端自己重新掃一次整個 edges 陣列。
    static func rideEdge(from originID: String, to destinationID: String) -> MetroTravelEdge? {
        (edgesByOrigin[originID] ?? []).first { $0.to == destinationID && !$0.isTransfer }
    }

    /// 從某一站出發，沿著「終點站名剛好等於 terminusName」的邊一路走到底，
    /// 回傳沿途走到（也包含起點本身）的每一站，跟「從起點沿這個方向走了
    /// 幾站」的對照表——不只是「這一站在不在這個方向上」，還要知道「排在
    /// 前面還是後面」，才能判斷「這班車的實際目的地有沒有開到、開過某一站」
    /// （見 MetroTripEstimator.destinationReachesAlighting）。
    ///
    /// 之所以要沿著「終點站名」走，而不是像這個檔案原本、以及 MetroView／
    /// MetroTripEstimator 其他地方那樣直接比較 MetroStation.stations(on:)
    /// 陣列裡的站序位置，是因為像中和新蘆線這種真正的 Y 型分岔線（大橋頭
    /// 之後分成蘆洲、迴龍兩支）沒辦法用一維陣列的「位置前後」正確表示：
    /// 共用幹線（南勢角～大橋頭）上每一段本來就會同時有兩條終點站名不同的邊
    /// （見 O01～O12 那段刻意重複的邊，一條標「迴龍」、一條標「蘆洲」），
    /// 而 O50～O54（蘆洲支線）在陣列裡雖然排在 O21（迴龍）後面，物理上卻是
    /// 從大橋頭分岔出去，根本不是「陣列位置更後面」那麼簡單——單純比較
    /// 陣列位置，兩支線上的站全部都會被誤判成同一側。改成沿著「終點站名
    /// 一致」的邊走，幹線上兩條分支各自的邊都能各自往下走，走到分岔點之後
    /// 只有其中一邊繼續有符合的邊，自然就分岔到對的支線上，不需要另外寫
    /// 分岔判斷邏輯，也能正確套用在真正筆直、沒有分岔的線（這時候「走了
    /// 幾站」就等於單純的站序距離）。
    static func stationDistances(from stationID: String, towardTerminusNamed terminusName: String) -> [String: Int] {
        var distances: [String: Int] = [stationID: 0]
        var frontier = [stationID]
        var hop = 0

        while !frontier.isEmpty {
            hop += 1
            var nextFrontier: [String] = []
            for currentID in frontier {
                let matchingEdges = (edgesByOrigin[currentID] ?? []).filter {
                    !$0.isTransfer && $0.terminusStationName == terminusName
                }
                for edge in matchingEdges where distances[edge.to] == nil {
                    distances[edge.to] = hop
                    nextFrontier.append(edge.to)
                }
            }
            frontier = nextFrontier
        }

        return distances
    }

    /// stationDistances 只在乎「在不在這個方向上」時的簡化版——不需要
    /// 知道走了幾站，只需要知道「這一站算不算在這個方向上」。
    static func reachableStationIDs(from stationID: String, towardTerminusNamed terminusName: String) -> Set<String> {
        Set(stationDistances(from: stationID, towardTerminusNamed: terminusName).keys)
    }
}

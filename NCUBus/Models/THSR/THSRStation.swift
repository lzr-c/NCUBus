import Foundation

/// 代表一個高鐵車站，用法跟 RailStation（台鐵）一模一樣，
/// 但特別獨立成一個型別，因為高鐵、台鐵的車站代碼是兩套不同系統
/// （雖然有些數字剛好長得一樣，例如兩邊都用 "1000" 但意義不同），
/// 分開型別可以避免不小心把台鐵站代碼拿去查高鐵、反過來也一樣。
struct THSRStation: Identifiable, Hashable {
    let id: String
    let displayName: String
}

extension THSRStation {
    // 代碼來源：curl 打 /Rail/THSR/Station 查到、已經核對過的正式清單。
    static let nangang = THSRStation(id: "0990", displayName: "南港")
    static let taipei = THSRStation(id: "1000", displayName: "台北")
    static let banqiao = THSRStation(id: "1010", displayName: "板橋")
    static let taoyuan = THSRStation(id: "1020", displayName: "桃園")
    static let hsinchu = THSRStation(id: "1030", displayName: "新竹")
    static let miaoli = THSRStation(id: "1035", displayName: "苗栗")
    static let taichung = THSRStation(id: "1040", displayName: "台中")
    static let changhua = THSRStation(id: "1043", displayName: "彰化")
    static let yunlin = THSRStation(id: "1047", displayName: "雲林")
    static let chiayi = THSRStation(id: "1050", displayName: "嘉義")
    static let tainan = THSRStation(id: "1060", displayName: "台南")
    static let zuoying = THSRStation(id: "1070", displayName: "左營")

    /// 高鐵頁面的下拉選單只留下這個 App 實際會用到的三站
    /// （桃園、台北、南港），其他站雖然資料還在，但選單不顯示。
    static let allStations: [THSRStation] = [taoyuan, taipei, nangang]
}

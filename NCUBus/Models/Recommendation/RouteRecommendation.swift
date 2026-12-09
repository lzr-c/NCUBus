import Foundation

/// 一條「公車 + 高鐵／台鐵」組合起來的建議路線。
///
/// 公車班次很少、鐵路班次很多，所以不管哪個方向，都是以公車為主軸：
/// busLegTitles/Texts 固定只有 1 筆（確定要搭的公車），
/// railLegTitles/Texts 有 1～2 筆（跟這班公車銜接得上的鐵路選項——
/// 同一班公車如果有不只一班鐵路接得上，合併列在同一張卡片裡）。
/// outbound 只影響畫面上公車、鐵路兩段的上下順序，不影響筆數。
struct RouteRecommendation: Identifiable {
    let id = UUID()

    /// true：校內出發，先搭公車再接鐵路；false：從台北/南港回校，先搭鐵路再接公車。
    /// 畫面要依照這個決定公車那幾行跟鐵路那幾行的上下順序。
    let outbound: Bool

    let busLegTitles: [String]
    let busLegTexts: [String]

    let railLegTitles: [String]
    let railLegTexts: [String]

    /// 轉乘時間是否足夠。目前建構出來的選項都已經先篩選過「留了轉乘緩衝時間」，
    /// 所以一律是 true；保留這個欄位是讓畫面未來要顯示提醒時不用改資料結構。
    let isFeasible: Bool
}

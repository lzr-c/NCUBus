import Foundation

/// 某一站目前的搭車狀態——這是純粹的「領域邏輯」判斷結果，
/// 跟畫面怎麼呈現（字體、顏色）完全無關。
/// ContentView 拿到這個結果後，只負責轉成文字/顏色，不用自己做判斷。
enum BusStopStatus: Equatable {
    case noServiceToday   // 今日整天未營運（例如假日縮班）
    case lastBusGone      // 末班已駛離（只是今天最後一班開走了，不是整天沒車）
    // 等一下有車：text 是主要顯示的倒數文字（例如「12 分鐘後」），
    // secondaryText 是可選的次要資訊（例如表定的「12:45」時鐘時間）。
    // 大部分情況（即時倒數資料）沒有對應的時鐘時間可以顯示，所以預設是 nil。
    case upcoming(text: String, isImminent: Bool, secondaryText: String?)
    case noScheduledTime  // 沒有固定班表，且目前也沒有即時資料
}

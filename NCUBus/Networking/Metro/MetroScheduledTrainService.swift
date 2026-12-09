import Foundation

/// 一班實際的列車：依行進順序，完整列出它停靠的每一站跟時間（分鐘數，從
/// 當天 00:00 起算）——見 MetroScheduledTrainData 開頭說明，這是照抄官方
/// 時刻表的真實資料，不是用固定秒數加出來的預估值。
struct MetroScheduledTrain {
    struct Stop {
        let stationID: String
        let minutesSinceMidnight: Int
    }

    let stops: [Stop]

    /// 這班車有沒有停這一站、幾點——沒有的話代表這班車是短開車次，
    /// 沒有開到（或還沒開到）這一站。
    func minutes(atStationID stationID: String) -> Int? {
        stops.first(where: { $0.stationID == stationID })?.minutesSinceMidnight
    }
}

/// 用抄來的完整列車時刻表（MetroScheduledTrainData），取代 MetroTripEstimator
/// 原本從 MetroTravelGraph 拿固定站對站秒數、用加的去估算搭乘時間的做法。
///
/// 固定秒數的問題是：不管幾點搭、搭哪一班車，同一段路永遠是同一個數字，
/// 沒辦法反映「這班車實際上幾點會到下一站」。這裡改成：知道使用者會在
/// 哪一站上車、大概幾點發車之後，直接去這份真正的時刻表裡找「這班車」，
/// 找到就能直接讀出它到下車站的真正時間——準確度只受限於官方時刻表本身
/// （不是即時資料，遇到誤點、臨時調度不會反映，但比自己拿固定秒數加總準）。
///
/// 只有淡水信義線、板南線才有這份資料（見 MetroScheduledTrainData 開頭
/// 說明），其他線、或者查不到符合條件的車次時，所有查詢都回傳 nil，
/// 呼叫端（MetroTripEstimator）會自動退回原本 MetroTravelGraph 那一套
/// 固定秒數估算，兩者可以並存、不衝突。
struct MetroScheduledTrainService {
    /// 一條線只有兩個方向，用「方向 a／b」對應抄錄來源自己的分類，
    /// 不需要跟 TDX 的 Direction 編號或站名字面掛勾——見
    /// direction(for:) 的說明，用站序前後就能判斷是哪個方向。
    private enum RouteDirection {
        case a
        case b
    }

    private struct DirectionKey: Hashable {
        let line: MetroLine
        let isDirectionA: Bool
    }

    private let weekdayTrains: [DirectionKey: [MetroScheduledTrain]]
    private let weekendTrains: [DirectionKey: [MetroScheduledTrain]]

    /// 把 MetroScheduledTrainData 裡那幾份原始字串（合計超過 600KB）解析成
    /// 真正好查詢的結構，只在整個 App 生命週期做一次——這個型別本身是
    /// struct，呼叫端（MetroTripEstimator 的預設參數）幾乎每次規劃行程
    /// 都會重新建立一個新的 MetroScheduledTrainService()，如果每次建立都
    /// 重新 split／解析一次這麼大量的字串，會讓每次查詢行程都多付出
    /// 沒必要的解析成本。用 static let 讓這份解析結果只算一次、之後每個
    /// 新建立的 MetroScheduledTrainService 實例直接共用同一份，查詢邏輯、
    /// 查出來的資料完全不變，純粹省掉重複解析的開銷。
    private static let parsedWeekdayTrains: [DirectionKey: [MetroScheduledTrain]] = parse(
        rNorthbound: MetroScheduledTrainData.rNorthboundWeekday,
        rSouthbound: MetroScheduledTrainData.rSouthboundWeekday,
        blToNangang: MetroScheduledTrainData.blToNangangWeekday,
        blToDingpu: MetroScheduledTrainData.blToDingpuWeekday
    )
    private static let parsedWeekendTrains: [DirectionKey: [MetroScheduledTrain]] = {
        // 假日（週六、週日）在 R 線的抄錄來源裡分開兩份班表，但這個 App 只分
        // 「平日／假日」，跟 MetroStaticScheduleService 同樣的理由（見那裡的
        // 說明），直接把週六、週日的車次合併成一份「假日」清單，不用另外
        // 多寫一套邏輯區分兩者。
        [
            DirectionKey(line: .r, isDirectionA: true):
                parseTrains(MetroScheduledTrainData.rNorthboundSaturday) + parseTrains(MetroScheduledTrainData.rNorthboundSunday),
            DirectionKey(line: .r, isDirectionA: false):
                parseTrains(MetroScheduledTrainData.rSouthboundSaturday) + parseTrains(MetroScheduledTrainData.rSouthboundSunday),
            DirectionKey(line: .bl, isDirectionA: true): parseTrains(MetroScheduledTrainData.blToNangangHoliday),
            DirectionKey(line: .bl, isDirectionA: false): parseTrains(MetroScheduledTrainData.blToDingpuHoliday),
        ]
    }()

    private static func parse(
        rNorthbound: String,
        rSouthbound: String,
        blToNangang: String,
        blToDingpu: String
    ) -> [DirectionKey: [MetroScheduledTrain]] {
        [
            DirectionKey(line: .r, isDirectionA: true): parseTrains(rNorthbound),
            DirectionKey(line: .r, isDirectionA: false): parseTrains(rSouthbound),
            DirectionKey(line: .bl, isDirectionA: true): parseTrains(blToNangang),
            DirectionKey(line: .bl, isDirectionA: false): parseTrains(blToDingpu),
        ]
    }

    /// 把抄錄格式（用 "|" 分隔每一班車、"," 分隔每一站、":" 分隔站代碼跟
    /// 時間）轉成 MetroScheduledTrain 陣列——純字串解析，不牽涉任何狀態，
    /// 抽成 static 函式方便上面兩個 static let 共用同一套解析邏輯。
    private static func parseTrains(_ raw: String) -> [MetroScheduledTrain] {
        raw.split(separator: "|").map { trainString in
            let stops = trainString.split(separator: ",").compactMap { stopString -> MetroScheduledTrain.Stop? in
                let parts = stopString.split(separator: ":", maxSplits: 1)
                guard parts.count == 2, let minutes = ClockTime.minutes(from: String(parts[1])) else { return nil }
                return MetroScheduledTrain.Stop(stationID: String(parts[0]), minutesSinceMidnight: minutes)
            }
            return MetroScheduledTrain(stops: stops)
        }
    }

    init() {
        weekdayTrains = Self.parsedWeekdayTrains
        weekendTrains = Self.parsedWeekendTrains
    }

    /// 判斷一段搭乘（上車站→下車站）屬於哪個方向：直接比較兩站在
    /// MetroStation.stations(on:) 陣列裡的先後順序——這個陣列本來就是照
    /// 實際地理站序排列的（見 MetroStation.swift），站代碼遞增的方向對應
    /// 抄錄來源的「a」方向（往淡水／往南港展覽館），遞減對應「b」方向
    /// （往象山／往頂埔）。不需要像 MetroLineAwareService／
    /// destinationReachesAlighting 那樣比對站名或用路網可達性，因為這裡
    /// 一開始就知道確切的上車站、下車站是誰，比對站序前後最直接。
    private func direction(boardingStationID: String, alightingStationID: String, line: MetroLine) -> RouteDirection? {
        let orderedStations = MetroStation.stations(on: line)
        guard let boardingIndex = orderedStations.firstIndex(where: { $0.id == boardingStationID }),
              let alightingIndex = orderedStations.firstIndex(where: { $0.id == alightingStationID }),
              boardingIndex != alightingIndex
        else {
            return nil
        }
        return alightingIndex > boardingIndex ? .a : .b
    }

    /// 給定一段搭乘、跟「至少要幾分鐘以後發車才算數」，找出使用者實際上
    /// 會搭到的那一班車（第一班「上車站發車時間 >= afterMinutes，而且真的
    /// 有開到下車站」的車），回傳它在上車站、下車站的真正時間（分鐘數）。
    /// 找不到（這條線沒有資料、或今天剩下的班次裡沒有一班開得到下車站）
    /// 就回傳 nil。
    func timing(
        boardingStationID: String,
        alightingStationID: String,
        line: MetroLine,
        afterMinutes: Int,
        isWeekend: Bool
    ) -> (boardingMinutes: Int, alightingMinutes: Int)? {
        guard let direction = direction(boardingStationID: boardingStationID, alightingStationID: alightingStationID, line: line)
        else {
            return nil
        }

        let key = DirectionKey(line: line, isDirectionA: direction == .a)
        guard let trains = (isWeekend ? weekendTrains : weekdayTrains)[key] else {
            return nil
        }

        return trains
            .compactMap { train -> (boardingMinutes: Int, alightingMinutes: Int)? in
                guard let boardingMinutes = train.minutes(atStationID: boardingStationID),
                      boardingMinutes >= afterMinutes,
                      let alightingMinutes = train.minutes(atStationID: alightingStationID)
                else {
                    return nil
                }
                return (boardingMinutes, alightingMinutes)
            }
            .min { $0.boardingMinutes < $1.boardingMinutes }
    }
}

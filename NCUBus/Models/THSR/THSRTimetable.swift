import Foundation

/// 對應 TDX「/Rail/THSR/DailyTimetable/OD/{起站}/to/{迄站}/{日期}」
/// 回傳陣列裡的每一筆資料。
///
/// 跟台鐵的 TRATimetableEntry 幾乎一樣，差別是高鐵沒有「車種」這個欄位
/// （自強、區間那種分類），因為高鐵列車只有一種型式，
/// 所以這裡不需要 TrainTypeName。
struct THSRTimetableEntry: Decodable, Identifiable {
    let trainInfo: TrainInfo
    let originStopTime: StopTime
    let destinationStopTime: StopTime

    var id: String { trainInfo.trainNo }

    enum CodingKeys: String, CodingKey {
        case trainInfo = "DailyTrainInfo"
        case originStopTime = "OriginStopTime"
        case destinationStopTime = "DestinationStopTime"
    }

    struct TrainInfo: Decodable {
        let trainNo: String

        enum CodingKeys: String, CodingKey {
            case trainNo = "TrainNo"
        }

        /// 高鐵車次號碼原始資料常常帶前導 0（例如 "0502"），
        /// 畫面上不需要看到這個 0，去掉開頭的 0 只留真正的號碼（502）。
        /// 如果整串都是 0（理論上不會發生），至少留一個 0，避免顯示空字串。
        var displayTrainNo: String {
            let trimmed = trainNo.drop(while: { $0 == "0" })
            return trimmed.isEmpty ? "0" : String(trimmed)
        }
    }

    struct StopTime: Decodable {
        let arrivalTime: String
        let departureTime: String

        enum CodingKeys: String, CodingKey {
            case arrivalTime = "ArrivalTime"
            case departureTime = "DepartureTime"
        }
    }

    /// 從上車到下車總共花了多久，交給共用的 ClockTime 處理
    /// （原本這裡跟 TRATimetableEntry 各自重複實作了一份一模一樣的邏輯）。
    var travelDurationText: String {
        ClockTime.durationText(from: originStopTime.departureTime, to: destinationStopTime.arrivalTime)
    }
}

import Foundation

/// TDX 很多欄位是「多語言物件」，例如 {"Zh_tw": "自強", "En": "Tze-Chiang"}，
/// 這裡只取中文，其他語言先不管。
struct LocalizedName: Decodable {
    let zhTw: String

    enum CodingKeys: String, CodingKey {
        case zhTw = "Zh_tw"
    }
}

/// 對應 TDX「/Rail/TRA/DailyTimetable/OD/{起站}/to/{迄站}/{日期}」
/// 回傳陣列裡的每一筆資料。只留畫面上會用到的欄位，
/// TDX 實際回傳的欄位比這個多很多，用不到的先不解析。
struct TRATimetableEntry: Decodable, Identifiable {
    let trainInfo: TrainInfo
    let originStopTime: StopTime
    let destinationStopTime: StopTime

    // 用車次號碼當作 Identifiable 需要的 id，同一天同車次不會重複。
    var id: String { trainInfo.trainNo }

    enum CodingKeys: String, CodingKey {
        case trainInfo = "DailyTrainInfo"
        case originStopTime = "OriginStopTime"
        case destinationStopTime = "DestinationStopTime"
    }

    struct TrainInfo: Decodable {
        let trainNo: String
        let trainTypeName: LocalizedName

        enum CodingKeys: String, CodingKey {
            case trainNo = "TrainNo"
            case trainTypeName = "TrainTypeName"
        }

        /// TDX 原始車種名稱常常帶一堆補充說明，例如
        /// 「自強(3000)(EMU3000 型電車)」「自強(推拉式自強號且無自行車車廂)」，
        /// 畫面上不需要看到這些細節。規則很單純：
        /// 括號裡如果整段都是數字（像「3000」），就保留、直接接在後面（自強3000）；
        /// 其他括號內容（車廂型號、有無自行車車廂等說明）就整段捨棄。
        var displayTypeName: String {
            var base = ""
            var digitsSuffix = ""
            var characters = Substring(trainTypeName.zhTw)

            while let openParen = characters.firstIndex(of: "（") ?? characters.firstIndex(of: "(") {
                base += characters[characters.startIndex..<openParen]

                let closeChar: Character = characters[openParen] == "（" ? "）" : ")"
                guard let closeParen = characters[openParen...].firstIndex(of: closeChar) else {
                    // 沒有對應的右括號，代表格式不如預期，直接把剩下文字當作一般文字處理即可
                    break
                }

                let inner = characters[characters.index(after: openParen)..<closeParen]
                if !inner.isEmpty, inner.allSatisfy({ $0.isNumber }) {
                    digitsSuffix += inner
                }

                characters = characters[characters.index(after: closeParen)...]
            }

            base += characters
            return base + digitsSuffix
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

    /// 從上車時間到下車時間，總共花了多久，例如「0時16分」。
    /// 實際的字串解析、跨午夜處理都交給共用的 ClockTime（原本這裡跟
    /// THSRTimetableEntry 各自重複實作了一份一模一樣的邏輯）。
    var travelDurationText: String {
        ClockTime.durationText(from: originStopTime.departureTime, to: destinationStopTime.arrivalTime)
    }
}

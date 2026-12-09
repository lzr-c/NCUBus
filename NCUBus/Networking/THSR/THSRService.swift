import Foundation

/// 真正會打 TDX 高鐵 OD（起訖站）時刻表 API 的實作。
///
/// 跟 TRAService 幾乎一模一樣，共用同一個 TDXTokenProviding（同一份 token 快取），
/// 因為高鐵、台鐵這兩個 API 用的是同一套 TDX 帳號認證機制，
/// 不需要為了高鐵另外申請一次 token；實際的請求/解碼流程也共用
/// 同一套 TDXTimetableClient，這裡只負責自己的 URL 路徑跟回傳型別。
final class THSRService: THSRDataFetching {
    private let tokenProvider: TDXTokenProviding

    init(tokenProvider: TDXTokenProviding = TDXAuthService.shared) {
        self.tokenProvider = tokenProvider
    }

    func fetchTimetable(from origin: THSRStation, to destination: THSRStation, date: String) async throws -> [THSRTimetableEntry] {
        try await TDXTimetableClient.fetchODTimetable(
            urlString: "https://tdx.transportdata.tw/api/basic/v2/Rail/THSR/DailyTimetable/OD/\(origin.id)/to/\(destination.id)/\(date)?%24format=JSON",
            tokenProvider: tokenProvider,
            decodingFailureLog: "高鐵時刻表解析失敗"
        )
    }
}

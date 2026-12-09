//
//  TraService.swift
//  NCUBus
//
//  Created by 李宗仁 on 2026/9/12.
//

import Foundation

/// 真正會打 TDX 台鐵 OD（起訖站）時刻表 API 的實作。
///
/// 跟 BusService 打 ebus GraphQL 的差別：TDX 需要先用 TDXTokenProviding
/// 拿到 access token，放進 Authorization header 才能查詢。
/// 這裡一樣用「依賴注入」的方式拿到 token 提供者，
/// 而不是自己在裡面 new 一個 TDXAuthService——這樣以後要測試、
/// 或是換一種取得 token 的方式，完全不用改這個檔案。
///
/// 實際的請求/解碼流程跟 THSRService 共用同一套 TDXTimetableClient，
/// 這裡只負責自己的 URL 路徑跟回傳型別。
final class TRAService: TRADataFetching {
    private let tokenProvider: TDXTokenProviding

    init(tokenProvider: TDXTokenProviding = TDXAuthService.shared) {
        self.tokenProvider = tokenProvider
    }

    func fetchTimetable(from origin: RailStation, to destination: RailStation, date: String) async throws -> [TRATimetableEntry] {
        try await TDXTimetableClient.fetchODTimetable(
            urlString: "https://tdx.transportdata.tw/api/basic/v2/Rail/TRA/DailyTimetable/OD/\(origin.id)/to/\(destination.id)/\(date)?%24format=JSON",
            tokenProvider: tokenProvider,
            decodingFailureLog: "台鐵時刻表解析失敗"
        )
    }
}

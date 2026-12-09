import SwiftUI

/// 設定頁：把推薦邏輯裡原本寫死的兩個參數（轉乘緩衝時間、等待上限）
/// 開放給使用者自己調整。改動會直接存進 UserDefaults，
/// 下次開啟 App 也會記得，不用重新編譯。
struct SettingsView: View {
    @ObservedObject private var settings = RecommendationSettings.shared

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $settings.transferBufferMinutes, in: 0...30, step: 1) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("轉乘緩衝時間")
                            Text("\(settings.transferBufferMinutes) 分鐘")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("轉乘緩衝")
                } footer: {
                    Text("公車預計抵達（或發車）之後，至少要留這麼多分鐘才會列入推薦，避免時間抓太緊、下車跑不上車。")
                }

                Section {
                    Stepper(value: $settings.maxConnectionWaitMinutes, in: 10...180, step: 5) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("等待上限")
                            Text("\(settings.maxConnectionWaitMinutes) 分鐘")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("轉乘等待上限")
                } footer: {
                    Text("超過這個時間才接得上的班次不會被推薦，避免建議「等超級久」的組合。")
                }

                Section {
                    Button("恢復預設值") {
                        settings.transferBufferMinutes = 5
                        settings.maxConnectionWaitMinutes = 60
                    }
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

#Preview {
    SettingsView()
}

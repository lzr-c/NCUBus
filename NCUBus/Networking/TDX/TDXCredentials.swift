import Foundation

/// TDX 的帳號密鑰。
///
/// 這個檔案本身不再放真正的機密字串，而是轉呼叫 `TDXSecrets`
/// （見 `TDXSecrets.swift`，已加進 .gitignore、不會被提交進版本控制）。
/// `TDXSecrets.swift.example` 是給新環境用的範本：把它複製一份、
/// 改檔名成 `TDXSecrets.swift`，填入你自己申請到的 Client ID / Client Secret
/// 即可（Xcode 專案用的是 file system synchronized group，這個資料夾底下
/// 新增的檔案會自動加入編譯目標，不需要另外在 Xcode 裡手動加檔案）。
nonisolated enum TDXCredentials {
    static let clientID = TDXSecrets.clientID
    static let clientSecret = TDXSecrets.clientSecret
}

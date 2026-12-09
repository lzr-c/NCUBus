import Foundation

/// 把陣列切成固定大小的小陣列，例如 [1,2,3,4,5,6,7,8,9] 切成一組 7 個，
/// 會變成 [[1...7], [8,9]]。
/// 時刻表用這個把很長的一串班次切成一頁一頁，搭配左右滑動的分頁畫面使用。
extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0 else { return [self] }
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}

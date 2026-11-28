import Foundation

extension Array where Element: Sendable {
    /// 同時実行数を制限した並列 map。入力と同じ順序で (入力, 結果) の組を返す。
    /// 個々の失敗は Result として返し、キャンセルのみ throw する。
    ///
    /// 「常に最大 N 件を実行中に保つ」スライディングウィンドウは TaskGroup の命令的な操作でしか表現できないため、
    /// この関数の内部だけは手続き的に書いている（外から見ると純粋な map として使える）。
    ///
    /// - Parameter onProgress: (完了した件数, 全件数) を、開始時と 1 件終わるごとに通知する。
    func concurrentMap<T: Sendable>(
        maximumConcurrency: Int,
        onProgress: @escaping @Sendable (_ completed: Int, _ total: Int) -> Void = { _, _ in },
        _ transform: @escaping @Sendable (Element) async throws -> T
    ) async throws -> [(Element, Swift.Result<T, Error>)] {
        onProgress(0, count)

        let results = try await withThrowingTaskGroup(of: (Int, Swift.Result<T, Error>).self) { group in
            var pending = self.indices.makeIterator()
            func addNext() {
                guard let index = pending.next() else { return }
                let element = self[index]
                group.addTask {
                    do { return (index, .success(try await transform(element))) }
                    catch { return (index, .failure(error)) }
                }
            }
            (0..<Swift.min(maximumConcurrency, count)).forEach { _ in addNext() }

            var collected: [Int: Swift.Result<T, Error>] = [:]
            while let (index, result) = try await group.next() {
                try Task.checkCancellation()
                collected[index] = result
                onProgress(collected.count, count)
                addNext()
            }
            return collected
        }
        return indices.map { (self[$0], results[$0]!) }
    }
}

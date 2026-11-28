import Foundation

/// 取り込み → 解析 → グルーピング を一括で行う。
///
/// 自動補正の推定（RAW の現像が必要で重い）はここでは行わない。取り込み後すぐに操作できるよう、
/// アプリ側が `AutoToneService` で裏で少しずつ計算する。
///
/// 各段は「全写真に並列で関数を適用し（`concurrentMap`）、成功した結果だけを集める」という同じ形をしている。
public struct ImportPipeline: Sendable {
    public enum Stage: String, Sendable {
        case readingMetadata
        case analyzing
        case grouping
    }

    public struct ProgressUpdate: Sendable {
        public let stage: Stage
        public let completed: Int
        public let total: Int
    }

    public struct Result: Sendable {
        public let catalog: Catalog
        /// 読み込めなかったファイルと理由。
        public let failures: [URL: String]
    }

    public typealias ProgressHandler = @Sendable (ProgressUpdate) -> Void

    public let metadataReader: any MetadataReading
    public let analyzer: any ImageAnalyzing
    public let grouper: CatalogGrouper
    /// 同時に処理する枚数。iPad ではメモリを考慮して小さめにする。
    public let maximumConcurrency: Int

    public init(
        metadataReader: any MetadataReading,
        analyzer: any ImageAnalyzing,
        grouper: CatalogGrouper = .init(),
        maximumConcurrency: Int = 4
    ) {
        self.metadataReader = metadataReader
        self.analyzer = analyzer
        self.grouper = grouper
        self.maximumConcurrency = max(1, maximumConcurrency)
    }

    public func run(
        files: [URL],
        bookmark: @escaping @Sendable (URL) -> Data? = { _ in nil },
        progress: @escaping ProgressHandler = { _ in }
    ) async throws -> Result {
        let (reader, analyzer) = (metadataReader, self.analyzer)

        // 1. メタデータ（読めなかったファイルは failures へ）
        let read = try await files.concurrentMap(maximumConcurrency: maximumConcurrency, onProgress: Self.report(.readingMetadata, to: progress)) { url in
            PhotoAsset(fileURL: url, bookmarkData: bookmark(url), metadata: try reader.readMetadata(at: url))
        }
        let assets = read.compactMap { $0.1.success }

        // 2. 画像解析（失敗しても写真自体はカタログに残す）
        let analyses = successes(
            try await assets.concurrentMap(maximumConcurrency: maximumConcurrency, onProgress: Self.report(.analyzing, to: progress)) {
                try await analyzer.analyze($0)
            },
            keyedBy: \.id
        )

        // 3. グルーピング
        progress(.init(stage: .grouping, completed: 0, total: 1))
        let scenes = grouper.group(assets, analyses: analyses)
        progress(.init(stage: .grouping, completed: 1, total: 1))

        return Result(
            catalog: Catalog(
                assets: Dictionary(uniqueKeysWithValues: assets.map { ($0.id, $0) }),
                analyses: analyses,
                scenes: scenes
            ),
            failures: failures(read, keyedBy: { $0 }).mapValues { String(describing: $0) }
        )
    }

    /// `concurrentMap` の (完了, 全件) の通知を、段階付きの進捗に変換する。
    private static func report(_ stage: Stage, to progress: @escaping ProgressHandler) -> @Sendable (Int, Int) -> Void {
        { completed, total in progress(ProgressUpdate(stage: stage, completed: completed, total: total)) }
    }
}

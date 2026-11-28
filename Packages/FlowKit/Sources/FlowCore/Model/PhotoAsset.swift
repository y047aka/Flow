import Foundation

/// 取り込まれた 1 枚の写真（RAW ファイル）。
public struct PhotoAsset: Identifiable, Codable, Hashable, Sendable {
    public typealias ID = UUID

    public let id: ID
    /// 取り込み元ファイルの URL（セッション中に有効な URL）。
    public let fileURL: URL
    /// 次回起動時にファイルへ再アクセスするための（セキュリティスコープ付き）ブックマーク。
    public let bookmarkData: Data?
    public let metadata: CaptureMetadata

    public init(id: ID = UUID(), fileURL: URL, bookmarkData: Data? = nil, metadata: CaptureMetadata) {
        self.id = id
        self.fileURL = fileURL
        self.bookmarkData = bookmarkData
        self.metadata = metadata
    }

    public var fileName: String { fileURL.lastPathComponent }

    /// 撮影日時。EXIF が無い場合は nil。
    public var captureDate: Date? { metadata.captureDate }

    /// 撮影順の比較: 撮影日時 → ファイル名の順（同一秒の連写をファイル名順で安定させる）。
    /// `sorted(by: PhotoAsset.chronologicalOrder)` のように使う。
    public static func chronologicalOrder(_ a: PhotoAsset, _ b: PhotoAsset) -> Bool {
        switch (a.captureDate, b.captureDate) {
        case let (da?, db?) where da != db: da < db
        default: a.fileName < b.fileName
        }
    }
}

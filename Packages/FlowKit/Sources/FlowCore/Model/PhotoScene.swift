import Foundation

/// 撮影時刻の連続性で区切られた「シーン」。
public struct PhotoScene: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let startDate: Date?
    public let endDate: Date?
    public let groups: [SimilarGroup]

    public init(id: UUID = UUID(), startDate: Date?, endDate: Date?, groups: [SimilarGroup]) {
        self.id = id
        self.startDate = startDate
        self.endDate = endDate
        self.groups = groups
    }

    public var assetIDs: [PhotoAsset.ID] { groups.flatMap(\.assetIDs) }
}

/// 連写・構図違いなど、似たショットのまとまり。
public struct SimilarGroup: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    /// 撮影順に並んだメンバー。
    public let assetIDs: [PhotoAsset.ID]
    /// 自動選定されたベストショット。
    public let bestAssetID: PhotoAsset.ID?

    public init(id: UUID = UUID(), assetIDs: [PhotoAsset.ID], bestAssetID: PhotoAsset.ID? = nil) {
        self.id = id
        self.assetIDs = assetIDs
        self.bestAssetID = bestAssetID
    }
}

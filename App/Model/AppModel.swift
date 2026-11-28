import FlowApple
import FlowCore
import Foundation
import Observation

/// アプリ全体の状態。カタログ（取り込んだ写真・解析結果・設定）を持ち、UI からの操作を受ける。
///
/// 機能ごとに次のファイルへ分けている:
/// - AppModel+Library.swift   … シーンの開閉・プリセット・グループ分けの設定
/// - AppModel+Import.swift    … フォルダの取り込み
/// - AppModel+AutoTone.swift  … 自動補正の裏での計算
/// - AppModel+Export.swift    … ベストショットの書き出し
@MainActor
@Observable
final class AppModel {
    var catalog: Catalog?
    /// 折り畳まれているシーン。既定はすべて開いた状態で、新しいシーンも開いた状態で現れる。
    var collapsedSceneIDs: Set<PhotoScene.ID> = []
    var activity: Activity?
    var failures: [URL: String] = [:]
    var errorMessage: String?
    var exportOptions = ExportOptions()

    /// 開いている写真。自動補正を最優先で計算する（一時停止中は計算しない）。
    var focusedAssetID: PhotoAsset.ID? {
        didSet {
            if let id = focusedAssetID, id != oldValue, !isAutoTonePaused { _ = autoToneTask(for: id) }
        }
    }

    /// ユーザーが自動補正の計算を一時停止しているか。保存しないので、起動し直すと再開する。
    /// 書き換えは AppModel+AutoTone.swift の pauseAutoTone / resumeAutoTone からのみ行う。
    var isAutoTonePaused = false

    let developer: CoreImageRAWDeveloper
    let thumbnails = ThumbnailProvider()

    @ObservationIgnored private var accessedFolders: [URL] = []
    private let store: CatalogStore
    let autoTone: AutoToneService
    /// 自動補正を裏で順に計算するワーカー。
    @ObservationIgnored var autoToneWorkers: [Task<Void, Never>] = []
    /// 計算中の写真ごとのタスク。同じ写真を二重に計算しないため、また完了を待てるようにするため。
    @ObservationIgnored var autoToneTasks: [PhotoAsset.ID: Task<Void, Never>] = [:]
    /// 保存していない自動補正の件数。カタログ全体を書き直すので、毎回ではなくまとめて保存する。
    @ObservationIgnored var unsavedAutoToneCount = 0
    static let autoToneSaveInterval = 20

    struct Activity {
        var title: String
        var completed: Int
        var total: Int
        var fraction: Double { total > 0 ? Double(completed) / Double(total) : 0 }
    }

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        store = CatalogStore(fileURL: support.appendingPathComponent("Flow/catalog.json"))
        // init 内では全プロパティの初期化前に self.developer を読めないので、ローカル変数経由で渡す。
        let developer = CoreImageRAWDeveloper()
        self.developer = developer
        autoTone = .apple(developer: developer)
        do {
            // 保存済みのシーンは古いロジックで作られている場合があるので、読み込み時に現在のロジックで組み直す（数ミリ秒）。
            catalog = try store.load().map { $0.regrouped(with: $0.grouping) }
            // 以前のバージョンが保存した項目（廃止した正解データなど）はカタログの型に無いので読み込まれない。
            // 読み込んだ内容で保存し直して、ファイルからも消す。
            if catalog != nil { save() }
            if let bookmark = catalog?.sourceFolderBookmark { restoreAccess(bookmark) }
        } catch {
            errorMessage = "カタログを読み込めませんでした: \(error.localizedDescription)"
        }
        // 前回計算しきれなかった自動補正の続き
        startAutoTone()
    }

    var isBusy: Bool { activity != nil }

    // MARK: - 永続化とファイルアクセス

    func save() {
        guard let catalog else { return }
        unsavedAutoToneCount = 0
        do { try store.save(catalog) } catch { errorMessage = "カタログを保存できませんでした: \(error.localizedDescription)" }
    }

    func startAccessing(_ url: URL) {
        if url.startAccessingSecurityScopedResource() { accessedFolders.append(url) }
    }

    private func restoreAccess(_ bookmark: Data) {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: Self.bookmarkResolutionOptions,
                                 relativeTo: nil, bookmarkDataIsStale: &stale) else { return }
        startAccessing(url)
    }

    #if os(macOS)
    static let bookmarkCreationOptions: URL.BookmarkCreationOptions = [.withSecurityScope]
    private static let bookmarkResolutionOptions: URL.BookmarkResolutionOptions = [.withSecurityScope]
    #else
    static let bookmarkCreationOptions: URL.BookmarkCreationOptions = []
    private static let bookmarkResolutionOptions: URL.BookmarkResolutionOptions = []
    #endif
}

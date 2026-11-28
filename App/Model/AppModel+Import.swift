import FlowApple
import FlowCore
import Foundation

extension AppModel {
    // MARK: - 取り込み

    func importFolder(_ folder: URL) async {
        guard !isBusy else { return }
        startAccessing(folder)
        stopAutoTone()
        activity = Activity(title: "ファイルを検索中", completed: 0, total: 0)
        defer {
            activity = nil
            startAutoTone()
        }

        do {
            let files = try RawFileScanner().scan(folder)
            guard !files.isEmpty else {
                errorMessage = "フォルダに RAW ファイルが見つかりませんでした。"
                return
            }
            let pipeline = ImportPipeline.apple()
            let result = try await pipeline.run(files: files, progress: { update in
                Task { @MainActor in
                    self.activity = Activity(title: update.stage.localizedTitle, completed: update.completed, total: update.total)
                }
            })
            let catalog = result.catalog
                .regrouped(with: groupingSettings)
                .with(presetID: self.catalog?.presetID ?? result.catalog.presetID)
                .with(sourceFolderBookmark: try? folder.bookmarkData(options: Self.bookmarkCreationOptions))
            self.catalog = catalog
            failures = result.failures
            collapsedSceneIDs = []
            save()
        } catch is CancellationError {
            // ユーザーによるキャンセル
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension ImportPipeline.Stage {
    var localizedTitle: String {
        switch self {
        case .readingMetadata: "撮影情報を読み込み中"
        case .analyzing: "写真を解析中"
        case .grouping: "グループ分け中"
        }
    }
}

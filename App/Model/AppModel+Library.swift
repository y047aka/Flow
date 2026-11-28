import FlowApple
import FlowCore
import Foundation

extension AppModel {
    // MARK: - シーンの開閉

    func isExpanded(_ sceneID: PhotoScene.ID) -> Bool {
        !collapsedSceneIDs.contains(sceneID)
    }

    func toggleScene(_ sceneID: PhotoScene.ID) {
        collapsedSceneIDs.formSymmetricDifference([sceneID])
    }

    // MARK: - プリセット

    func setPreset(_ id: DevelopPreset.ID) {
        catalog = catalog?.with(presetID: id)
        save()
    }

    // MARK: - グルーピング

    var groupingSettings: GroupingSettings { catalog?.grouping ?? .default }

    /// 現在の設定を変換してグルーピングし直す（解析はやり直さないので即時）。保存はしない。
    ///
    /// 新しい設定は「呼び出し時点の最新の設定」から作る。UI 側が描画時点の古い設定を持っていても、
    /// 他の項目を巻き戻してしまうことがない。
    func updateGrouping(_ transform: (GroupingSettings) -> GroupingSettings) {
        guard let catalog else { return }
        let settings = transform(catalog.grouping)
        guard settings != catalog.grouping else { return }
        // シーンの ID は先頭の写真から決まるので、組み直しても開閉状態はそのまま保たれる。
        self.catalog = catalog.regrouped(with: settings)
    }

    /// 現在のグルーピング設定を保存する（スライダー操作の終わりなどに呼ぶ）。
    func commitGrouping() {
        save()
    }
}

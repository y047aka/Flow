import FlowApple
import FlowCore
import Foundation

extension AppModel {
    // MARK: - 自動補正（裏で計算）

    /// 自動補正の計算が残っているときの進捗。すべて済んでいれば nil。
    var autoToneProgress: (completed: Int, total: Int)? {
        guard let progress = catalog?.autoToneProgress, progress.completed < progress.total else { return nil }
        return progress
    }

    /// 自動補正の計算を一時停止する。計算中の 1 枚は最後まで計算して結果を残す。
    /// 書き出しは補正なしで書き出さないよう、停止中でも対象の写真だけはその場で計算する。
    func pauseAutoTone() {
        isAutoTonePaused = true
        stopAutoTone()
    }

    func resumeAutoTone() {
        isAutoTonePaused = false
        startAutoTone()
    }

    /// 未計算の写真の自動補正を、優先順（開いている写真 → ベストショット → 残り）に裏で計算し始める。
    /// 一時停止中は何もしない（取り込みや書き出しの後に呼ばれても再開しない）。
    func startAutoTone() {
        stopAutoTone()
        guard !isAutoTonePaused, catalog?.autoTonePriority().isEmpty == false else { return }
        autoToneWorkers = (0..<AutoToneService.backgroundConcurrency).map { _ in
            Task(priority: .utility) { await self.runAutoToneWorker() }
        }
    }

    /// 裏の計算を止める（計算中の 1 枚は最後まで計算して結果を残す）。
    func stopAutoTone() {
        autoToneWorkers.forEach { $0.cancel() }
        autoToneWorkers = []
        flushAutoTone()
    }

    /// 写真の自動補正が済むまで待つ（未計算なら今すぐ計算する）。
    func ensureAutoTone(for id: PhotoAsset.ID) async {
        await autoToneTask(for: id)?.value
    }

    /// 1 枚ずつ、その時点で最も優先度の高い未計算の写真を計算する。
    /// 毎回優先順を求め直すので、途中で開いた写真やグループの組み直しがすぐに反映される。
    private func runAutoToneWorker() async {
        while !Task.isCancelled, let id = nextAutoToneCandidate() {
            await ensureAutoTone(for: id)
        }
        if !Task.isCancelled { flushAutoTone() }
    }

    private func nextAutoToneCandidate() -> PhotoAsset.ID? {
        catalog?.autoTonePriority(focusedOn: focusedAssetID).first { autoToneTasks[$0] == nil }
    }

    /// 写真の自動補正を計算するタスク。計算中ならそのタスク、計算済み・対象外なら nil。
    func autoToneTask(for id: PhotoAsset.ID) -> Task<Void, Never>? {
        if let running = autoToneTasks[id] { return running }
        guard let asset = catalog?.assets[id], catalog?.autoRecipes[id] == nil else { return nil }
        let service = autoTone
        let task = Task {
            // 失敗した写真（OS が未対応の RAW など）は撮って出しを記録し、計算を繰り返さない。
            let recipe = (try? await service.recipe(for: asset)) ?? DevelopRecipe()
            self.finishAutoTone(recipe, for: id)
        }
        autoToneTasks[id] = task
        return task
    }

    private func finishAutoTone(_ recipe: DevelopRecipe, for id: PhotoAsset.ID) {
        autoToneTasks[id] = nil
        // 計算中に別のフォルダを取り込んだ場合、新しいカタログには無い写真なので無視される。
        catalog = catalog?.with(autoRecipe: recipe, for: id)
        unsavedAutoToneCount += 1
        if unsavedAutoToneCount >= Self.autoToneSaveInterval { flushAutoTone() }
    }

    private func flushAutoTone() {
        if unsavedAutoToneCount > 0 { save() }
    }
}

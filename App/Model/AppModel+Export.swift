import FlowApple
import FlowCore
import Foundation

extension AppModel {
    // MARK: - 書き出し

    /// 書き出し 1 件分の内容（何を・どこへ）。レシピは自動補正を待ってから決める。
    struct ExportJob {
        let asset: PhotoAsset
        let destination: URL
    }

    /// 各グループのベストショットの書き出し内容を決める（副作用の無い純粋な関数）。
    static func exportJobs(for catalog: Catalog, to folder: URL, options: ExportOptions) -> [ExportJob] {
        catalog.bestAssets.map { asset in
            ExportJob(
                asset: asset,
                destination: folder
                    .appendingPathComponent(asset.fileURL.deletingPathExtension().lastPathComponent)
                    .appendingPathExtension(options.format.fileExtension)
            )
        }
    }

    /// 各グループのベストショットを書き出す。
    func exportBestShots(to folder: URL) async {
        guard let catalog, !isBusy else { return }
        startAccessing(folder)
        // フル解像度の現像はメモリを大きく使うので、裏の自動補正は止めておく。
        stopAutoTone()
        let options = exportOptions
        let jobs = Self.exportJobs(for: catalog, to: folder, options: options)
        activity = Activity(title: "書き出し中", completed: 0, total: jobs.count)
        defer {
            activity = nil
            startAutoTone()
        }

        // ファイル書き込みという副作用を、フル解像度の現像がメモリを大きく使うので 1 枚ずつ順に実行する。
        for (index, job) in jobs.enumerated() where !Task.isCancelled {
            // 自動補正が未計算なら、その場で計算してから書き出す。
            await ensureAutoTone(for: job.asset.id)
            let recipe = (self.catalog ?? catalog).recipe(for: job.asset.id)
            do {
                try await developer.export(job.asset, recipe: recipe, options: options, to: job.destination)
            } catch {
                failures[job.asset.fileURL] = error.localizedDescription
            }
            activity?.completed = index + 1
        }
    }
}

import FlowCore
import SwiftUI

// 写真（RAW の埋め込みプレビュー）を表示する共通の部品。読み込みは AppModel.thumbnails がキャッシュする。

/// 埋め込みプレビューの正方形サムネイル。
struct AssetThumbnail: View {
    @Environment(AppModel.self) private var model
    let asset: PhotoAsset
    let size: CGFloat
    @State private var image: CGImage?

    var body: some View {
        Rectangle()
            .fill(.quaternary)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                }
            }
            .frame(width: size, height: size)
            .clipped()
            .task(id: asset.id) {
                image = await model.thumbnails.thumbnail(for: asset.fileURL)
            }
    }
}

/// 埋め込みプレビューを縦横比を保って表示する。
struct AssetPreviewImage: View {
    @Environment(AppModel.self) private var model
    let asset: PhotoAsset
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: asset.id) {
            image = await model.thumbnails.thumbnail(for: asset.fileURL)
        }
    }
}

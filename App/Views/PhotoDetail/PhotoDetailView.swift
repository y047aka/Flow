import FlowCore
import SwiftUI

/// 写真の詳細画面: 類似グループの写真を、現在のプリセットで現像した大きなプレビューとフィルムストリップで表示する。
/// 写真の周囲の余白に撮影情報を添え、右側にプリセット・自動補正・スコアをまとめた開閉可能な情報パネルを表示する。
struct PhotoDetailView: View {
    @Environment(AppModel.self) private var model
    let group: SimilarGroup
    @State private var selectedID: PhotoAsset.ID?
    /// 情報パネルの開閉（この端末の表示の好みとして覚えておく）。
    @AppStorage("photoInspectorPresented") private var isInspectorPresented = true

    /// 写真の周囲の余白。Mac は画面が広いので大きめにする（iPad は実機で確認してから調整する）。
    #if os(macOS)
    private static let margin: CGFloat = 72
    #else
    private static let margin: CGFloat = 24
    #endif
    /// 上下の余白には撮影情報の行が入るので、最低限この高さを確保する。
    private static let verticalMargin = max(margin, PhotoCaption.reservedHeight)

    var body: some View {
        let currentID = selectedID ?? group.bestAssetID ?? group.assetIDs.first
        let hasFilmstrip = group.assetIDs.count > 1
        VStack(spacing: 0) {
            if let catalog = model.catalog, let id = currentID, let asset = catalog.assets[id] {
                DevelopedPreview(asset: asset, recipe: catalog.recipe(for: id))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // 複数枚のグループでは、下のフィルムストリップが下側の余白を兼ねる（撮影情報の行の分だけ空ける）。
                    .padding(.horizontal, Self.margin)
                    .padding(.top, Self.verticalMargin)
                    .padding(.bottom, hasFilmstrip ? PhotoCaption.reservedHeight : Self.verticalMargin)
            }
            if hasFilmstrip {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(group.assetIDs, id: \.self) { id in
                            if let asset = model.catalog?.assets[id] {
                                AssetThumbnail(asset: asset, size: 72)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 6)
                                            .strokeBorder(id == currentID ? Color.accentColor : .clear, lineWidth: 3)
                                    }
                                    .onTapGesture { selectedID = id }
                            }
                        }
                    }
                    .padding(.horizontal, Self.margin)
                    .padding(.vertical, 16)
                }
                // 余白の一部として見えるよう、背景は付けない
                .scrollIndicators(.hidden)
            }
        }
        .navigationTitle("\(group.assetIDs.count) 枚の類似ショット")
        .inspector(isPresented: $isInspectorPresented) {
            if let id = currentID, let asset = model.catalog?.assets[id] {
                PhotoInspectorView(asset: asset, group: group)
                    .inspectorColumnWidth(min: 260, ideal: 300, max: 420)
            }
        }
        .toolbar {
            ToolbarItem {
                Button { isInspectorPresented.toggle() } label: {
                    Label(isInspectorPresented ? "情報パネルを閉じる" : "情報パネルを開く", systemImage: "sidebar.trailing")
                }
                .help("プリセット・自動補正・スコア・撮影情報のパネルを開閉します")
            }
        }
        // 開いている写真の自動補正を最優先で計算させる。計算が済むとレシピが変わり、プレビューが再現像される。
        .task(id: currentID) { model.focusedAssetID = currentID }
        .onDisappear { model.focusedAssetID = nil }
    }
}

/// CIRAWFilter で実際に現像したプレビュー。プリセット変更で再現像される。
private struct DevelopedPreview: View {
    @Environment(AppModel.self) private var model
    @Environment(\.displayScale) private var displayScale
    let asset: PhotoAsset
    let recipe: DevelopRecipe
    @State private var image: CGImage?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let image {
                    // scaledToFit した Image の枠は写真の表示範囲そのものなので、撮影情報を写真の端に揃えて余白に置ける。
                    Image(decorative: image, scale: 1).resizable().scaledToFit()
                        .overlay(alignment: .top) {
                            PhotoCaption.top(for: asset)
                                .alignmentGuide(.top) { $0[.bottom] + PhotoCaption.gap }
                        }
                        .overlay(alignment: .bottom) {
                            PhotoCaption.bottom(for: asset)
                                .alignmentGuide(.bottom) { $0[.top] - PhotoCaption.gap }
                        }
                } else {
                    ProgressView()
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .task(id: RenderKey(assetID: asset.id, recipe: recipe)) {
                let pixels = Int(max(proxy.size.width, proxy.size.height) * displayScale)
                let developer = model.developer
                let url = asset.fileURL
                let recipe = recipe
                // 現像は重いのでメインスレッド外で行う。
                image = try? await Task.detached(priority: .userInitiated) {
                    try developer.renderPreview(url: url, recipe: recipe, maximumPixelSize: max(pixels, 1024))
                }.value
            }
        }
    }

    private struct RenderKey: Equatable {
        var assetID: PhotoAsset.ID
        var recipe: DevelopRecipe
    }
}

// MARK: - 撮影情報のキャプション

/// 写真の上下の余白に置く撮影情報。展示写真のキャプションのように、小さく字間を広げて控えめに添える。
private struct PhotoCaption: View {
    let leading: [String]
    let trailing: [String]
    let emphasizesFirst: Bool

    /// 写真の端からキャプションまでの間隔。
    static let gap: CGFloat = 12
    /// キャプション 1 行と間隔を含めて、余白に必要な高さ。
    static let reservedHeight: CGFloat = 40

    /// 上: カメラ・レンズ / 撮影日時
    static func top(for asset: PhotoAsset) -> PhotoCaption {
        let m = asset.metadata
        return PhotoCaption(
            leading: [m.cameraModel, m.lensModel].compactMap { $0 },
            trailing: [m.captureDate?.formatted(date: .numeric, time: .shortened)].compactMap { $0 },
            emphasizesFirst: m.cameraModel != nil
        )
    }

    /// 下: 焦点距離・絞り・シャッター速度・ISO / ファイル名・画素数
    static func bottom(for asset: PhotoAsset) -> PhotoCaption {
        let m = asset.metadata
        let exposure: [String?] = [
            m.focalLength.map { "\(Int($0.rounded()))mm" },
            m.fNumber.map { "f/\($0.formatted(.number.precision(.fractionLength(0...1))))" },
            m.exposureTime.map { $0 >= 1 ? "\($0.formatted())s" : "1/\(Int((1 / $0).rounded()))s" },
            m.iso.map { "ISO \($0)" },
        ]
        let size = m.pixelWidth.flatMap { w in m.pixelHeight.map { h in "\(w)×\(h)" } }
        return PhotoCaption(
            leading: exposure.compactMap { $0 },
            trailing: [asset.fileName, size].compactMap { $0 },
            emphasizesFirst: false
        )
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            items(leading, emphasizesFirst: emphasizesFirst)
            Spacer(minLength: 16)
            items(trailing, emphasizesFirst: false)
        }
        .font(.system(size: 11, weight: .regular))
        .tracking(1.2)
        .monospacedDigit()
        .lineLimit(1)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
    }

    private func items(_ texts: [String], emphasizesFirst: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            ForEach(Array(texts.enumerated()), id: \.offset) { index, text in
                if index == 0 && emphasizesFirst {
                    // カメラ名は大文字・やや太字にしてアクセントにする
                    Text(text).textCase(.uppercase).fontWeight(.semibold).foregroundStyle(.primary)
                } else {
                    Text(text)
                }
            }
        }
    }
}

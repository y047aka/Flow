# Flow

デジタル一眼の RAW を数百枚まとめて取り込み、**自動で整理・グループ分け・ベストショット選定・クセのない現像**を行う macOS / iPad アプリ。
細かな現像パラメータの GUI は持たず、ユーザーが選ぶのはプリセットだけ。

## 必要環境

- macOS 15 以降 + Xcode 16 以降
- 実行対象: macOS 15+ / iPadOS 18+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)（Xcode プロジェクト生成用）

## セットアップ

```bash
brew install xcodegen
```

```bash
xcodegen generate
```

```bash
open Flow.xcodeproj
```

スキーム `Flow` を選び、実行先を「My Mac」または iPad シミュレータ / 実機にして実行する。
実機で動かす場合は `project.yml` の `PRODUCT_BUNDLE_IDENTIFIER` と `DEVELOPMENT_TEAM` を自分のものに変更する。

`Flow.xcodeproj` は生成物なのでコミットしない（`.gitignore` 済み）。設定変更は `project.yml` に対して行い、再生成する。

### コアロジックのテスト

`FlowCore` は Foundation のみに依存するので、Xcode なしでも（Linux でも）テストできる。

```bash
swift test --package-path Packages/FlowKit
```

## 構成

```
Flow/
├── project.yml                     XcodeGen 設定（macOS + iPad の単一マルチプラットフォームターゲット）
├── App/                            SwiftUI アプリ（UI と状態管理のみ）
│   ├── FlowApp.swift
│   ├── Model/
│   │   ├── AppModel.swift          状態・起動時の読み込み・保存・ファイルアクセス
│   │   ├── AppModel+Library.swift  シーンの開閉・プリセット・グループ分けの設定
│   │   ├── AppModel+Import.swift   フォルダの取り込み
│   │   ├── AppModel+AutoTone.swift 自動補正の裏での計算（一時停止・再開）
│   │   └── AppModel+Export.swift   ベストショットの書き出し
│   ├── Services/
│   │   └── ThumbnailProvider.swift サムネイルの読み込みとキャッシュ
│   └── Views/
│       ├── Root/                   ContentView（ナビゲーション・ツールバー・進捗表示）
│       ├── Library/                一覧（シーンごとに折り畳めるグリッド）
│       ├── PhotoDetail/            写真の詳細画面・情報パネル
│       ├── Grouping/               グループ分けの設定・判定の確認
│       └── Components/             共通部品（サムネイル・プレビュー画像）
└── Packages/FlowKit/               ロジック本体（Swift Package）
    ├── Sources/FlowCore/           プラットフォーム非依存
    │   ├── Model/                  PhotoAsset, CaptureMetadata, ImageAnalysis, FeatureVector, PhotoScene, Catalog
    │   ├── Grouping/               シーン分割・類似グループ・ベストショット選定・判定の記録（PhotoLink）
    │   ├── Develop/                現像レシピ・プリセット・自動補正・書き出し設定
    │   ├── Import/                 取り込みパイプライン（ImportPipeline）・RAW ファイルの列挙
    │   ├── Persistence/            カタログの保存（CatalogStore）
    │   ├── Services/               プラットフォーム固有処理のプロトコル
    │   └── Support/                汎用ヘルパー（関数型の小道具・並列 map・clamped）
    ├── Sources/FlowApple/          Apple 専用実装
    │   ├── AppleFactories.swift    FlowCore のサービスを Apple 版の実装で組み立てる
    │   ├── Metadata/               EXIF / GPS（ImageIO）・RAW 埋め込みプレビューの抽出
    │   ├── Analysis/               Vision による解析・シャープネス計算
    │   └── Develop/                CIRAWFilter による現像と書き出し
    └── Tests/FlowCoreTests/        ソースと同じフォルダ構成（TestSupport/ にダミー実装）
```

### 層の分け方

- **FlowCore** は `MetadataReading` / `ImageAnalyzing` / `ToneMeasuring` / `PhotoExporting` プロトコルと、それらを使うアルゴリズムだけを持つ。
- **FlowApple** がそのプロトコルを ImageIO / Vision / Core Image で実装する。
- Windows 版を作るときは FlowCore をそのまま使い、プロトコルを LibRaw・ONNX Runtime などで実装し直す。

### コーディング方針（関数型のコア＋命令型の外殻）

- **値は不変**：モデル（`PhotoAsset`、`Catalog`、`DevelopRecipe` など）のプロパティは `let`。
  変更は `catalog.with(presetID:)` や `catalog.regrouped(by:)` のように、新しい値を返す関数で表す。
- **ロジックは純粋関数**：グループ分けやスコア計算は `map` / `filter` / `reduce` と、
  `Support/Sequence+Functional.swift` の汎用ヘルパー（`chunked(by:)`、`grouped(while:)`、`cumulativeSums()` など）で書く。
- **現像は関数の合成**：レシピから `CIImage -> CIImage` の調整関数の列を作り、`reduce` で順に適用する。
- **手続き的に書く箇所（理由付き）**：
  - UI 状態とファイル入出力（`AppModel`）：副作用の実行そのもの。書き出し内容の決定（`exportJobs`）は純粋関数に分けてある。
  - `CIRAWFilter` の設定：API がプロパティを書き換える形のため、1 つの関数に閉じ込めた。
  - `concurrentMap` の内部：同時実行数を制限するスライディングウィンドウは、TaskGroup の手続き的な操作でしか書けない。
  - `GrayscaleBuffer.laplacianVariance`：画素ごとの最も重いループなので性能を優先した。

## 処理の流れ

```
フォルダ選択
 └ RawFileScanner          RAW ファイルを再帰的に列挙
    └ ImportPipeline
       1. メタデータ        ImageIO で EXIF（撮影日時・サブ秒・タイムゾーン・GPS・レンズ）
       2. 画像解析          埋め込みプレビュー（1024px）に Vision を適用
                             - FeaturePrint（類似度、revision 2 で固定）: 画像全体 + 2×2 の領域ごと
                             - Aesthetics スコア / isUtility
                             - 顔の写り品質（目つむり・ブレ）
                             - ラプラシアン分散によるシャープネス
       3. グルーピング      SceneSegmenter → SimilarityClusterer → BestShotSelector
                             シーン: 撮影日ごと（朝4時切替）
                             類似グループ: カメラ（シリアル番号、無ければ機種）ごとに撮影順に走査し、
                                     ①1秒以内の連写 ②見た目の距離が閾値以下 なら同じグループ（撮影間隔は問わない）
                                     見た目の距離 = 0.5 × 全体の距離 + 0.5 × 領域ごとの距離の平均（設定でオフにできる）
 └ 取り込み完了（ここで操作できるようになる）
 └ 自動補正（裏で計算）     中立現像の縮小画像のヒストグラムから露出・ハイライト・シャドウのみ穏やかに補正
                             優先順: 開いている写真 → 各グループのベストショット → 残り
                             未計算の写真は撮って出しで表示し、書き出し時は計算を待ってから書き出す
                             ツールバーから一時停止／再開できる（停止中も書き出す写真だけはその場で計算）
 └ Catalog（JSON 保存）    元 RAW + 非破壊レシピ。プリセットは表示時・書き出し時に重ねる
```

- 重い解析は RAW のフルデコードを避け、埋め込みプレビューで行う。
- RAW のデコードは、プレビュー表示（表示サイズに縮小）、裏での自動補正（512px の低品質モード）、書き出しのときだけ行う。
- 最終的な現像結果は「自動推定レシピ」に「プリセット」を重ねたもの（`Catalog.recipe(for:)`）。プリセットを替えても再解析は不要。

## 調整が必要な値

ツールバーの「グループ分け」から、次の値をスライダーで調整できます（解析をやり直さず即時反映、カタログに保存）。

| 値 | 初期値 |
|---|---|
| 似たショットとみなす特徴ベクトル距離（小さいほど厳しい） | 0.38 |
| 領域ごとにも比べる（2×2） | オン |

コードでのみ変更できる値:

| 値 | 場所 | 初期値 |
|---|---|---|
| 見た目の距離で領域ごとの距離を混ぜる割合 | `GroupingSettings.tileWeight` | 0.5 |
| 連写とみなす撮影間隔 | `SimilarityClusterer.Configuration.burstInterval` | 1 秒 |
| 1 日の始まりの時刻 | `SceneSegmenter.Configuration.dayStartHour` | 4 時 |
| ベストショットの重み | `BestShotSelector.Weights` | 美しさ 1.0 / シャープネス 1.0 / 顔 1.5 |
| 自動露出の強さ・上限 | `AutoToneEstimator.Configuration` | 60% / ±1EV |
| シャープネスの正規化 | `GrayscaleBuffer.normalizedSharpness(halfPoint:)` | 300 |

## 写真の詳細画面

グループを開くと、現在のプリセットで RAW を現像したプレビューと、グループ内の写真のフィルムストリップを表示する。
写真の上下の余白に撮影情報を添える（上: カメラ・レンズ／撮影日時、下: 焦点距離・絞り・シャッター速度・ISO／ファイル名・画素数）。
右側の情報パネル（ツールバーのボタンで開閉）に、次の内容をまとめている。

- プリセット（すべての写真に共通。プレビューと書き出しに反映）
- この写真の自動補正（露出・ハイライト・シャドウの補正値、または計算中・一時停止中）
- スコア（総合スコア、グループ内の順位、美しさ、シャープネス、顔の数と写り）

## 判定の確認

ツールバーの「判定の確認」で、グループ分けの判定を閲覧できます（閲覧のみで、データは何も記録しません）。

- 同じカメラで続けて撮った 2 枚ごとに、判定の結果と理由（連写の間隔・見た目の距離と閾値）が並ぶ
- サムネイルを押すと 2 枚を大きく並べて比べられる

## 今後の作業

- [ ] 書き出しファイルへの EXIF / GPS コピー
- [ ] コントラスト調整を知覚的なトーンカーブに置き換え
- [ ] シャープネスを主要被写体（顔・注目領域）の切り抜きで測る
- [ ] `ImageCaptureCore` によるカメラ・SD カードからの直接取り込み
- [ ] 取り込みの途中経過の保存と再開、キャンセル UI
- [ ] グループの手動修正（分割・統合・ベスト変更）
- [ ] 類似判定に顔の比較を加える（同じ構図・別の人を区別する）
- [ ] カタログが大きくなったら SQLite（GRDB など）へ移行
- [ ] OS が未対応のカメラ機種向けの案内（DNG 変換）

import Foundation
@testable import FlowCore

// テストで使う、プラットフォーム固有処理のダミー実装。

/// ファイル名から撮影時刻を決めるダミー実装（"<秒>_<角度>.raw"）。
struct FakeMetadataReader: MetadataReading {
    func readMetadata(at url: URL) throws -> CaptureMetadata {
        let parts = url.deletingPathExtension().lastPathComponent.split(separator: "_")
        guard let seconds = Double(parts[0]) else { throw URLError(.cannotDecodeContentData) }
        return CaptureMetadata(captureDate: baseDate.addingTimeInterval(seconds))
    }
}

struct FakeAnalyzer: ImageAnalyzing {
    func analyze(_ asset: PhotoAsset) async throws -> ImageAnalysis {
        let parts = asset.fileURL.deletingPathExtension().lastPathComponent.split(separator: "_")
        return ImageAnalysis(featureVector: vector(angle: Float(parts[1])!), sharpness: Float(parts[1])!)
    }
}

struct FakeToneMeasurer: ToneMeasuring {
    func luminanceHistogram(for asset: PhotoAsset) async throws -> LuminanceHistogram {
        LuminanceHistogram(samples: [Float](repeating: 0.2, count: 100))
    }
}

final class LockedArray<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [T] = []
    func append(_ value: T) { lock.lock(); storage.append(value); lock.unlock() }
    var values: [T] { lock.lock(); defer { lock.unlock() }; return storage }
}

import AVFoundation
import UIKit

enum ThumbnailGenerator {
    static func generate(for url: URL, count: Int = 8) async -> [UIImage] {
        let asset = AVURLAsset(url: url)
        let durationSeconds: Double
        do {
            let duration = try await asset.load(.duration)
            durationSeconds = max(0.1, duration.seconds)
        } catch {
            return []
        }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 140, height: 140)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)

        let safeCount = max(2, min(count, 12))
        var results: [UIImage] = []
        results.reserveCapacity(safeCount)

        for idx in 0..<safeCount {
            let fraction = Double(idx) / Double(safeCount)
            let time = CMTime(seconds: durationSeconds * fraction, preferredTimescale: 600)
            if let cgImage = try? generator.copyCGImage(at: time, actualTime: nil) {
                results.append(UIImage(cgImage: cgImage))
            }
        }
        return results
    }
}

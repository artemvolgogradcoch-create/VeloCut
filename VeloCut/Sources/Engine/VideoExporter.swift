import AVFoundation
import Foundation
import Photos

enum ExportError: LocalizedError {
    case failedToCreateSession
    case exportCancelled
    case exportFailed(String)
    case photoPermissionDenied
    case saveToPhotosFailed(String)

    var errorDescription: String? {
        switch self {
        case .failedToCreateSession:
            return "Не удалось инициализировать экспорт видео."
        case .exportCancelled:
            return "Экспорт отменён."
        case .exportFailed(let msg):
            return "Ошибка рендера: \(msg)"
        case .photoPermissionDenied:
            return "Нет доступа к «Фото». Разрешите доступ в Настройках iPhone."
        case .saveToPhotosFailed(let msg):
            return "Не удалось сохранить в Галерею: \(msg)"
        }
    }
}

final class VideoExporter {
    private var activeSession: AVAssetExportSession?

    func cancel() {
        activeSession?.cancelExport()
        activeSession = nil
    }

    func exportAndSave(
        built: BuiltComposition,
        settings: ExportSettings,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws -> URL {
        let preset = settings.resolution == .p1080
            ? AVAssetExportPresetHighestQuality
            : AVAssetExportPreset1280x720

        guard let session = AVAssetExportSession(asset: built.composition, presetName: preset) else {
            throw ExportError.failedToCreateSession
        }
        activeSession = session

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("VeloCut_\(UUID().uuidString).mp4")
        try? FileManager.default.removeItem(at: outputURL)

        session.outputURL = outputURL
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        session.videoComposition = built.videoComposition
        session.audioMix = built.audioMix

        let progressTask = Task {
            while !Task.isCancelled {
                let raw = Double(session.progress)
                let scaled = min(0.92, 0.08 + raw * 0.84)
                let stage: String
                if raw < 0.25 {
                    stage = "Подготовка дорожек и 3D-камеры…"
                } else if raw < 0.70 {
                    stage = "Рендер 3D-эффектов и цветокора…"
                } else {
                    stage = "Кодирование MP4 (\(settings.resolution.rawValue))…"
                }
                onProgress(scaled, stage)
                try? await Task.sleep(nanoseconds: 120_000_000)
            }
        }

        await session.export()
        progressTask.cancel()
        activeSession = nil

        switch session.status {
        case .completed:
            onProgress(0.95, "Сохранение в Галерею Фото…")
            try await saveToPhotoLibrary(url: outputURL)
            onProgress(1.0, "Готово! Сохранено в Фото")
            return outputURL
        case .cancelled:
            throw ExportError.exportCancelled
        default:
            let message = session.error?.localizedDescription ?? "Неизвестная ошибка экспорта"
            throw ExportError.exportFailed(message)
        }
    }

    private func saveToPhotoLibrary(url: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw ExportError.photoPermissionDenied
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }) { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: ExportError.saveToPhotosFailed(error?.localizedDescription ?? "Ошибка PHPhotoLibrary"))
                }
            }
        }
    }
}

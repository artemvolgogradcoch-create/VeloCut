import AVFoundation
import Foundation
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Transferable Movie Wrapper for PhotosPicker

struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let copyURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("VeloCutImport_\(UUID().uuidString).\(ext)")
            if FileManager.default.fileExists(atPath: copyURL.path) {
                try? FileManager.default.removeItem(at: copyURL)
            }
            try FileManager.default.copyItem(at: received.file, to: copyURL)
            return Self(url: copyURL)
        }
    }
}

// MARK: - Main Editor ViewModel

@MainActor
final class EditorViewModel: ObservableObject {
    // Timeline state
    @Published var clips: [VideoClip] = []
    @Published var audioTrack: AudioTrack?
    @Published var effects: [VideoEffect] = []
    @Published var textOverlays: [TextOverlay] = []

    // Look & Canvas
    @Published var filterPreset: FilterPreset = .none
    @Published var colorAdjustments: ColorAdjustments = ColorAdjustments()
    @Published var aspectRatio: AspectRatioPreset = .vertical9x16
    @Published var exportSettings: ExportSettings = ExportSettings()

    // Selection & Tool UI
    @Published var selectedTab: EditorToolTab = .edit
    @Published var selectedClipID: UUID?
    @Published var selectedEffectID: UUID?
    @Published var selectedTextID: UUID?

    // Playback
    let player = AVPlayer()
    @Published var isPlaying: Bool = false
    @Published var currentTime: Double = 0.0
    @Published var totalDuration: Double = 0.0

    // Background Island / Live Activity Status
    @Published var liveTask: LiveTaskStatus = LiveTaskStatus()
    @Published var isExportSheetPresented: Bool = false
    @Published var isExporting: Bool = false
    @Published var exportErrorMessage: String?
    @Published var exportFinishedSuccess: Bool = false

    // Undo / Redo
    @Published private(set) var undoStack: [EditorSnapshot] = []
    @Published private(set) var redoStack: [EditorSnapshot] = []

    private var timeObserverToken: Any?
    private var endObserver: NSObjectProtocol?
    private var rebuildTask: Task<Void, Never>?
    private var exportTask: Task<Void, Never>?
    private let exporter = VideoExporter()

    init() {
        setupPlayerObservers()
    }

    deinit {
        if let token = timeObserverToken {
            player.removeTimeObserver(token)
        }
        if let obs = endObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    // MARK: - Computed Helpers

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var selectedClipIndex: Int? {
        guard let id = selectedClipID else { return clips.isEmpty ? nil : 0 }
        return clips.firstIndex(where: { $0.id == id }) ?? (clips.isEmpty ? nil : 0)
    }

    var selectedClip: VideoClip? {
        guard let idx = selectedClipIndex, clips.indices.contains(idx) else { return nil }
        return clips[idx]
    }

    var selectedEffectIndex: Int? {
        guard let id = selectedEffectID else { return nil }
        return effects.firstIndex(where: { $0.id == id })
    }

    var selectedTextIndex: Int? {
        guard let id = selectedTextID else { return nil }
        return textOverlays.firstIndex(where: { $0.id == id })
    }

    // MARK: - Player Observers

    private func setupPlayerObservers() {
        let interval = CMTime(seconds: 0.03, preferredTimescale: 600)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self = self else { return }
            Task { @MainActor in
                if self.isPlaying {
                    self.currentTime = min(max(0, time.seconds), self.totalDuration)
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            Task { @MainActor in
                self.isPlaying = false
                self.seek(to: 0)
            }
        }
    }

    // MARK: - Haptics

    func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        let gen = UIImpactFeedbackGenerator(style: style)
        gen.prepare()
        gen.impactOccurred()
    }

    func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        let gen = UINotificationFeedbackGenerator()
        gen.prepare()
        gen.notificationOccurred(type)
    }

    // MARK: - Snapshots (Undo / Redo)

    private func currentSnapshot() -> EditorSnapshot {
        EditorSnapshot(
            clips: clips,
            audioTrack: audioTrack,
            effects: effects,
            textOverlays: textOverlays,
            filterPreset: filterPreset,
            colorAdjustments: colorAdjustments,
            aspectRatio: aspectRatio
        )
    }

    func pushUndo() {
        undoStack.append(currentSnapshot())
        if undoStack.count > 25 {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(currentSnapshot())
        applySnapshot(previous)
        impact(.medium)
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(currentSnapshot())
        applySnapshot(next)
        impact(.medium)
    }

    private func applySnapshot(_ snapshot: EditorSnapshot) {
        clips = snapshot.clips
        audioTrack = snapshot.audioTrack
        effects = snapshot.effects
        textOverlays = snapshot.textOverlays
        filterPreset = snapshot.filterPreset
        colorAdjustments = snapshot.colorAdjustments
        aspectRatio = snapshot.aspectRatio
        if let sel = selectedClipID, !clips.contains(where: { $0.id == sel }) {
            selectedClipID = clips.first?.id
        }
        scheduleRebuild(immediate: true)
    }

    // MARK: - Media Import

    func importVideos(from items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }

        Task {
            pushUndo()
            setLiveStatus(active: true, progress: 0.05, stage: "Импорт клипов…", detail: "0 из \(items.count)")

            for (index, item) in items.enumerated() {
                let stepBase = Double(index) / Double(items.count)
                setLiveStatus(
                    active: true,
                    progress: max(0.08, stepBase),
                    stage: "Загрузка видео \(index + 1)/\(items.count)…",
                    detail: "Чтение из Фото"
                )

                do {
                    if let movie = try await item.loadTransferable(type: PickedMovie.self) {
                        let asset = AVURLAsset(url: movie.url)
                        let duration = try await asset.load(.duration)
                        let sec = max(0.2, duration.seconds)

                        setLiveStatus(
                            active: true,
                            progress: min(0.92, stepBase + 0.5 / Double(items.count)),
                            stage: "Генерация раскадровки…",
                            detail: String(format: "%.1f сек", sec)
                        )
                        let thumbs = await ThumbnailGenerator.generate(for: movie.url, count: 8)
                        let clip = VideoClip(sourceURL: movie.url, assetDuration: sec, thumbnails: thumbs)
                        clips.append(clip)
                        if selectedClipID == nil {
                            selectedClipID = clip.id
                        }
                    }
                } catch {
                    continue
                }
            }

            scheduleRebuild(immediate: true)
            setLiveStatus(active: true, progress: 1.0, stage: "Клипы добавлены", detail: "На таймлайне: \(clips.count)", finished: true)
            notify(.success)
            dismissLiveStatusAfterDelay(seconds: 2.0)
        }
    }

    func importAudio(url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }

        let ext = url.pathExtension.isEmpty ? "m4a" : url.pathExtension
        let copyURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("VeloCutAudio_\(UUID().uuidString).\(ext)")
        do {
            if FileManager.default.fileExists(atPath: copyURL.path) {
                try FileManager.default.removeItem(at: copyURL)
            }
            try FileManager.default.copyItem(at: url, to: copyURL)
        } catch {
            return
        }

        Task {
            pushUndo()
            let asset = AVURLAsset(url: copyURL)
            let duration = (try? await asset.load(.duration).seconds) ?? 30.0
            let title = url.deletingPathExtension().lastPathComponent
            audioTrack = AudioTrack(title: title, sourceURL: copyURL, duration: max(0.5, duration))
            scheduleRebuild(immediate: true)
            notify(.success)
        }
    }

    func removeAudioTrack() {
        guard audioTrack != nil else { return }
        pushUndo()
        audioTrack = nil
        scheduleRebuild(immediate: true)
        impact(.medium)
    }

    // MARK: - Playback Controls

    func togglePlayPause() {
        guard !clips.isEmpty else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            if currentTime >= totalDuration - 0.05 {
                seek(to: 0)
            }
            player.play()
            isPlaying = true
        }
        impact(.light)
    }

    func pauseIfPlaying() {
        if isPlaying {
            player.pause()
            isPlaying = false
        }
    }

    func seek(to seconds: Double) {
        let clamped = min(max(0, seconds), max(0, totalDuration))
        currentTime = clamped
        let target = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    // MARK: - Clip Operations

    func splitAtPlayhead() {
        guard !clips.isEmpty else { return }
        var accumulated = 0.0

        for idx in clips.indices {
            let clip = clips[idx]
            let clipEnd = accumulated + clip.effectiveDuration
            if currentTime > accumulated + 0.12 && currentTime < clipEnd - 0.12 {
                pushUndo()
                let offsetInTimeline = currentTime - accumulated
                let splitSourcePoint = clip.trimStart + offsetInTimeline * clip.speed

                var firstHalf = clip
                firstHalf.trimEnd = splitSourcePoint

                let secondHalf = VideoClip(
                    sourceURL: clip.sourceURL,
                    assetDuration: clip.assetDuration,
                    trimStart: splitSourcePoint,
                    trimEnd: clip.trimEnd,
                    speed: clip.speed,
                    volume: clip.volume,
                    isMuted: clip.isMuted,
                    transition: .none,
                    thumbnails: clip.thumbnails
                )

                clips[idx] = firstHalf
                clips.insert(secondHalf, at: idx + 1)
                selectedClipID = secondHalf.id
                scheduleRebuild(immediate: true)
                impact(.heavy)
                return
            }
            accumulated = clipEnd
        }
        notify(.warning)
    }

    func duplicateSelectedClip() {
        guard let idx = selectedClipIndex, clips.indices.contains(idx) else { return }
        pushUndo()
        let src = clips[idx]
        let copy = VideoClip(
            sourceURL: src.sourceURL,
            assetDuration: src.assetDuration,
            trimStart: src.trimStart,
            trimEnd: src.trimEnd,
            speed: src.speed,
            volume: src.volume,
            isMuted: src.isMuted,
            transition: src.transition,
            thumbnails: src.thumbnails
        )
        clips.insert(copy, at: idx + 1)
        selectedClipID = copy.id
        scheduleRebuild(immediate: true)
        impact(.medium)
    }

    func deleteSelectedClip() {
        guard let idx = selectedClipIndex, clips.indices.contains(idx) else { return }
        pushUndo()
        clips.remove(at: idx)
        selectedClipID = clips.indices.contains(idx) ? clips[idx].id : clips.last?.id
        scheduleRebuild(immediate: true)
        impact(.medium)
    }

    func moveSelectedClip(direction: Int) {
        guard let idx = selectedClipIndex else { return }
        let target = idx + direction
        guard clips.indices.contains(idx), clips.indices.contains(target) else { return }
        pushUndo()
        clips.swapAt(idx, target)
        scheduleRebuild(immediate: true)
        impact(.light)
    }

    // MARK: - Effects Operations (3D + VFX)

    func addEffect(_ kind: VideoEffectKind) {
        guard totalDuration > 0.1 else { return }
        pushUndo()
        let dur = min(kind.defaultDuration, max(0.2, totalDuration - currentTime))
        let start = min(currentTime, max(0, totalDuration - 0.2))
        let fx = VideoEffect(kind: kind, startTime: start, duration: max(0.2, dur), intensity: 0.8)
        effects.append(fx)
        selectedEffectID = fx.id
        scheduleRebuild(immediate: true)
        impact(.medium)
    }

    func deleteSelectedEffect() {
        guard let idx = selectedEffectIndex else { return }
        pushUndo()
        effects.remove(at: idx)
        selectedEffectID = effects.last?.id
        scheduleRebuild(immediate: true)
        impact(.light)
    }

    // MARK: - Text Overlay Operations

    func addTextOverlay() {
        guard totalDuration > 0.1 else { return }
        pushUndo()
        let start = min(currentTime, max(0, totalDuration - 0.3))
        let dur = min(2.5, max(0.4, totalDuration - start))
        let overlay = TextOverlay(
            text: "VELOCUT",
            startTime: start,
            duration: dur,
            normalizedX: 0.5,
            normalizedY: 0.72,
            fontSize: 48,
            textColorHex: "#FFFFFF",
            style: .tiktokBold
        )
        textOverlays.append(overlay)
        selectedTextID = overlay.id
        scheduleRebuild(immediate: true)
        impact(.medium)
    }

    func deleteSelectedText() {
        guard let idx = selectedTextIndex else { return }
        pushUndo()
        textOverlays.remove(at: idx)
        selectedTextID = textOverlays.last?.id
        scheduleRebuild(immediate: true)
        impact(.light)
    }

    func updateSelectedTextPosition(normalizedX: Double, normalizedY: Double) {
        guard let idx = selectedTextIndex else { return }
        textOverlays[idx].normalizedX = min(max(normalizedX, 0.08), 0.92)
        textOverlays[idx].normalizedY = min(max(normalizedY, 0.08), 0.92)
        scheduleRebuild(immediate: false)
    }

    // MARK: - Composition Rebuild

    func scheduleRebuild(immediate: Bool = false) {
        rebuildTask?.cancel()
        rebuildTask = Task { [weak self] in
            if !immediate {
                try? await Task.sleep(nanoseconds: 140_000_000)
            }
            guard !Task.isCancelled, let self = self else { return }
            await self.rebuildPlayerComposition()
        }
    }

    private func rebuildPlayerComposition() async {
        guard !clips.isEmpty else {
            pauseIfPlaying()
            player.replaceCurrentItem(with: nil)
            totalDuration = 0
            currentTime = 0
            return
        }

        let wasPlaying = isPlaying
        let savedTime = currentTime
        let previewSize = aspectRatio.renderSize(for: .p720)

        do {
            let built = try await CompositionBuilder.build(
                clips: clips,
                audioTrack: audioTrack,
                effects: effects,
                textOverlays: textOverlays,
                filterPreset: filterPreset,
                adjustments: colorAdjustments,
                aspectRatio: aspectRatio,
                renderSize: previewSize,
                fps: 30
            )
            totalDuration = built.totalDuration
            let item = AVPlayerItem(asset: built.composition)
            item.videoComposition = built.videoComposition
            item.audioMix = built.audioMix

            player.replaceCurrentItem(with: item)
            let clamped = min(savedTime, max(0, built.totalDuration - 0.02))
            currentTime = clamped
            let targetCM = CMTime(seconds: clamped, preferredTimescale: 600)
            await player.seek(to: targetCM, toleranceBefore: .zero, toleranceAfter: .zero)

            if wasPlaying {
                player.play()
                isPlaying = true
            }
        } catch {
            // Keep existing item on transient build error
        }
    }

    // MARK: - Background Export + Live Activity ("Островок")

    func startExport() {
        guard !clips.isEmpty, !isExporting else { return }
        pauseIfPlaying()

        isExporting = true
        exportErrorMessage = nil
        exportFinishedSuccess = false
        let resBadge = "\(exportSettings.resolution.rawValue) • \(exportSettings.fps)fps"

        setLiveStatus(
            active: true,
            progress: 0.03,
            stage: "Сборка таймлайна…",
            detail: resBadge
        )
        LiveActivityManager.shared.start(
            projectTitle: "Экспорт VeloCut",
            resolutionBadge: resBadge,
            stageTitle: "Сборка таймлайна…",
            detailText: "Клипов: \(clips.count) • Эффектов: \(effects.count)"
        )

        let capturedClips = clips
        let capturedAudio = audioTrack
        let capturedEffects = effects
        let capturedTexts = textOverlays
        let capturedPreset = filterPreset
        let capturedAdj = colorAdjustments
        let capturedAspect = aspectRatio
        let capturedSettings = exportSettings

        exportTask = Task {
            do {
                let renderSize = capturedAspect.renderSize(for: capturedSettings.resolution)
                let built = try await CompositionBuilder.build(
                    clips: capturedClips,
                    audioTrack: capturedAudio,
                    effects: capturedEffects,
                    textOverlays: capturedTexts,
                    filterPreset: capturedPreset,
                    adjustments: capturedAdj,
                    aspectRatio: capturedAspect,
                    renderSize: renderSize,
                    fps: capturedSettings.fps
                )

                _ = try await exporter.exportAndSave(built: built, settings: capturedSettings) { progress, stage in
                    Task { @MainActor [weak self] in
                        guard let self = self else { return }
                        self.setLiveStatus(
                            active: true,
                            progress: progress,
                            stage: stage,
                            detail: resBadge
                        )
                        LiveActivityManager.shared.update(
                            progress: progress,
                            stageTitle: stage,
                            detailText: resBadge
                        )
                    }
                }

                isExporting = false
                exportFinishedSuccess = true
                setLiveStatus(
                    active: true,
                    progress: 1.0,
                    stage: "Экспорт завершён",
                    detail: "Видео сохранено в Фото",
                    finished: true
                )
                LiveActivityManager.shared.finish(
                    success: true,
                    stageTitle: "Экспорт завершён!",
                    detailText: "Сохранено в Галерею (\(resBadge))"
                )
                notify(.success)
                dismissLiveStatusAfterDelay(seconds: 4.5)
            } catch {
                isExporting = false
                exportErrorMessage = error.localizedDescription
                setLiveStatus(
                    active: true,
                    progress: 0.0,
                    stage: "Экспорт прерван",
                    detail: error.localizedDescription,
                    failed: true
                )
                LiveActivityManager.shared.finish(
                    success: false,
                    stageTitle: "Экспорт остановлен",
                    detailText: error.localizedDescription
                )
                notify(.error)
                dismissLiveStatusAfterDelay(seconds: 4.0)
            }
        }
    }

    func cancelExport() {
        exporter.cancel()
        exportTask?.cancel()
        exportTask = nil
        isExporting = false
        LiveActivityManager.shared.finish(
            success: false,
            stageTitle: "Отменено пользователем",
            detailText: "Экспорт остановлен"
        )
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            liveTask.isActive = false
        }
    }

    // MARK: - Floating Live Island Pill Helpers

    private func setLiveStatus(
        active: Bool,
        progress: Double,
        stage: String,
        detail: String,
        finished: Bool = false,
        failed: Bool = false
    ) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) {
            liveTask = LiveTaskStatus(
                isActive: active,
                progress: progress,
                stageTitle: stage,
                detailText: detail,
                isFinished: finished,
                isFailed: failed
            )
        }
    }

    private func dismissLiveStatusAfterDelay(seconds: Double) {
        Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if !isExporting {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) {
                    liveTask.isActive = false
                }
            }
        }
    }
}

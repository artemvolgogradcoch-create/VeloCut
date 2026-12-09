import CoreGraphics
import Foundation
import SwiftUI
import UIKit

// MARK: - Design System Tokens (Anti-Slop Studio Pro Dark)

enum StudioTheme {
    static let canvasBg = Color(red: 0.039, green: 0.039, blue: 0.043)      // #0A0A0B
    static let panelBg = Color(red: 0.078, green: 0.078, blue: 0.086)       // #141416
    static let elevatedBg = Color(red: 0.118, green: 0.118, blue: 0.133)    // #1E1E22
    static let hairline = Color.white.opacity(0.09)
    static let accent = Color(red: 1.0, green: 0.271, blue: 0.227)          // Studio Vermilion #FF453A
    static let fxTrack = Color(red: 0.54, green: 0.45, blue: 0.98)          // Muted Violet for FX pills
    static let textTrack = Color(red: 0.96, green: 0.67, blue: 0.25)        // Warm Amber for Text pills
    static let audioTrack = Color(red: 0.18, green: 0.78, blue: 0.56)       // Studio Emerald for Audio
    static let textPrimary = Color(red: 0.96, green: 0.96, blue: 0.97)
    static let textSecondary = Color.white.opacity(0.56)
}

// MARK: - Video Clip

struct VideoClip: Identifiable, Equatable {
    let id: UUID
    let sourceURL: URL
    let assetDuration: Double
    var trimStart: Double
    var trimEnd: Double
    var speed: Double
    var volume: Float
    var isMuted: Bool
    var transition: ClipTransition
    var thumbnails: [UIImage]

    init(
        id: UUID = UUID(),
        sourceURL: URL,
        assetDuration: Double,
        trimStart: Double = 0,
        trimEnd: Double? = nil,
        speed: Double = 1.0,
        volume: Float = 1.0,
        isMuted: Bool = false,
        transition: ClipTransition = .none,
        thumbnails: [UIImage] = []
    ) {
        self.id = id
        self.sourceURL = sourceURL
        self.assetDuration = max(0.1, assetDuration)
        self.trimStart = max(0, trimStart)
        self.trimEnd = min(max(0.1, assetDuration), trimEnd ?? max(0.1, assetDuration))
        self.speed = min(max(speed, 0.25), 4.0)
        self.volume = min(max(volume, 0.0), 2.0)
        self.isMuted = isMuted
        self.transition = transition
        self.thumbnails = thumbnails
    }

    var trimmedSourceDuration: Double {
        max(0.1, trimEnd - trimStart)
    }

    var effectiveDuration: Double {
        max(0.08, trimmedSourceDuration / max(0.25, speed))
    }

    static func == (lhs: VideoClip, rhs: VideoClip) -> Bool {
        lhs.id == rhs.id &&
        lhs.sourceURL == rhs.sourceURL &&
        lhs.assetDuration == rhs.assetDuration &&
        lhs.trimStart == rhs.trimStart &&
        lhs.trimEnd == rhs.trimEnd &&
        lhs.speed == rhs.speed &&
        lhs.volume == rhs.volume &&
        lhs.isMuted == rhs.isMuted &&
        lhs.transition == rhs.transition &&
        lhs.thumbnails.count == rhs.thumbnails.count
    }
}

// MARK: - Transitions

enum ClipTransition: String, CaseIterable, Identifiable, Equatable {
    case none = "Нет"
    case crossfade = "Плавный"
    case flashWhite = "Вспышка"
    case flashBlack = "Затемнение"
    case zoomPunch = "Zoom удар"
    case threeDFlip = "3D Flip"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .none: return "nosign"
        case .crossfade: return "circle.lefthalf.filled"
        case .flashWhite: return "bolt.fill"
        case .flashBlack: return "moon.fill"
        case .zoomPunch: return "plus.magnifyingglass"
        case .threeDFlip: return "cube.transparent"
        }
    }

    var duration: Double {
        switch self {
        case .none: return 0.0
        case .flashWhite, .zoomPunch: return 0.28
        case .crossfade, .flashBlack, .threeDFlip: return 0.42
        }
    }
}

// MARK: - Audio Track

struct AudioTrack: Identifiable, Equatable {
    let id: UUID
    let title: String
    let sourceURL: URL
    let duration: Double
    var startOffset: Double
    var volume: Float
    var fadeIn: Bool
    var fadeOut: Bool

    init(
        id: UUID = UUID(),
        title: String,
        sourceURL: URL,
        duration: Double,
        startOffset: Double = 0,
        volume: Float = 0.85,
        fadeIn: Bool = true,
        fadeOut: Bool = true
    ) {
        self.id = id
        self.title = title
        self.sourceURL = sourceURL
        self.duration = max(0.1, duration)
        self.startOffset = max(0, startOffset)
        self.volume = volume
        self.fadeIn = fadeIn
        self.fadeOut = fadeOut
    }
}

// MARK: - Timed Video Effects (Including 3D Perspective VFX)

enum VideoEffectKind: String, CaseIterable, Identifiable, Equatable {
    case threeDZoom = "3D Zoom"
    case threeDSwing = "3D Swing"
    case threeDTilt = "3D Tilt"
    case cameraShake = "Тряска"
    case flashBeat = "Вспышка"
    case zoomPulse = "Zoom Удар"
    case chromaticSplit = "RGB Split"
    case vhsGlitch = "VHS Глюк"
    case blurPulse = "Размытие"
    case neonStrobe = "Цвет-импульс"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .threeDZoom: return "cube.fill"
        case .threeDSwing: return "rotate.3d"
        case .threeDTilt: return "skew"
        case .cameraShake: return "waveform.path.ecg"
        case .flashBeat: return "bolt.circle.fill"
        case .zoomPulse: return "scope"
        case .chromaticSplit: return "prism"
        case .vhsGlitch: return "tv"
        case .blurPulse: return "drop.halffull"
        case .neonStrobe: return "sparkles"
        }
    }

    var is3D: Bool {
        switch self {
        case .threeDZoom, .threeDSwing, .threeDTilt:
            return true
        default:
            return false
        }
    }

    var defaultDuration: Double {
        switch self {
        case .flashBeat, .zoomPulse: return 0.45
        case .cameraShake, .chromaticSplit, .blurPulse: return 0.8
        case .threeDZoom, .threeDSwing, .threeDTilt, .vhsGlitch, .neonStrobe: return 1.5
        }
    }
}

struct VideoEffect: Identifiable, Equatable {
    let id: UUID
    var kind: VideoEffectKind
    var startTime: Double
    var duration: Double
    var intensity: Double // 0.1 ... 1.0

    init(
        id: UUID = UUID(),
        kind: VideoEffectKind,
        startTime: Double,
        duration: Double? = nil,
        intensity: Double = 0.75
    ) {
        self.id = id
        self.kind = kind
        self.startTime = max(0, startTime)
        self.duration = max(0.15, duration ?? kind.defaultDuration)
        self.intensity = min(max(intensity, 0.1), 1.0)
    }

    var endTime: Double { startTime + duration }
}

// MARK: - Text Overlays

enum TextOverlayStyle: String, CaseIterable, Identifiable, Equatable {
    case tiktokBold = "TikTok"
    case subtitleBox = "Плашка"
    case editorial = "Кино"
    case glowAccent = "Свечение"

    var id: String { rawValue }
}

struct TextOverlay: Identifiable, Equatable {
    let id: UUID
    var text: String
    var startTime: Double
    var duration: Double
    var normalizedX: Double // 0.1 ... 0.9
    var normalizedY: Double // 0.1 ... 0.9
    var fontSize: Double    // 24 ... 96
    var textColorHex: String
    var style: TextOverlayStyle

    init(
        id: UUID = UUID(),
        text: String = "Новый текст",
        startTime: Double = 0,
        duration: Double = 2.5,
        normalizedX: Double = 0.5,
        normalizedY: Double = 0.75,
        fontSize: Double = 46,
        textColorHex: String = "#FFFFFF",
        style: TextOverlayStyle = .tiktokBold
    ) {
        self.id = id
        self.text = text
        self.startTime = max(0, startTime)
        self.duration = max(0.2, duration)
        self.normalizedX = min(max(normalizedX, 0.08), 0.92)
        self.normalizedY = min(max(normalizedY, 0.08), 0.92)
        self.fontSize = min(max(fontSize, 20), 110)
        self.textColorHex = textColorHex
        self.style = style
    }

    var endTime: Double { startTime + duration }
}

// MARK: - Filters & Color Grading

enum FilterPreset: String, CaseIterable, Identifiable, Equatable {
    case none = "Оригинал"
    case cinema = "Кино"
    case warm = "Тёплый"
    case cold = "Холод"
    case vintage = "Плёнка"
    case noir = "Ч/Б"
    case vivid = "Сочный"
    case fade = "Матовый"

    var id: String { rawValue }
}

struct ColorAdjustments: Equatable {
    var brightness: Double = 0.0  // -0.35 ... 0.35
    var contrast: Double = 1.0    // 0.6 ... 1.6
    var saturation: Double = 1.0  // 0.0 ... 2.0
    var vignette: Double = 0.0    // 0.0 ... 1.5
    var sharpness: Double = 0.0   // 0.0 ... 1.2

    var isDefault: Bool {
        abs(brightness) < 0.005 &&
        abs(contrast - 1.0) < 0.005 &&
        abs(saturation - 1.0) < 0.005 &&
        vignette < 0.005 &&
        sharpness < 0.005
    }
}

// MARK: - Canvas & Export

enum AspectRatioPreset: String, CaseIterable, Identifiable, Equatable {
    case vertical9x16 = "9:16"
    case portrait4x5 = "4:5"
    case square1x1 = "1:1"
    case landscape16x9 = "16:9"

    var id: String { rawValue }

    var ratio: CGFloat {
        switch self {
        case .vertical9x16: return 9.0 / 16.0
        case .portrait4x5: return 4.0 / 5.0
        case .square1x1: return 1.0
        case .landscape16x9: return 16.0 / 9.0
        }
    }

    func renderSize(for resolution: ExportResolution) -> CGSize {
        let shortSide: CGFloat = resolution == .p1080 ? 1080 : 720
        switch self {
        case .vertical9x16:
            return CGSize(width: shortSide, height: round(shortSide * 16.0 / 9.0 / 2.0) * 2.0)
        case .portrait4x5:
            return CGSize(width: shortSide, height: round(shortSide * 5.0 / 4.0 / 2.0) * 2.0)
        case .square1x1:
            return CGSize(width: shortSide, height: shortSide)
        case .landscape16x9:
            return CGSize(width: round(shortSide * 16.0 / 9.0 / 2.0) * 2.0, height: shortSide)
        }
    }
}

enum ExportResolution: String, CaseIterable, Identifiable, Equatable {
    case p720 = "720p"
    case p1080 = "1080p"

    var id: String { rawValue }
}

struct ExportSettings: Equatable {
    var resolution: ExportResolution = .p1080
    var fps: Int = 30
}

// MARK: - UI Navigation & Background Pill Status

enum EditorToolTab: String, CaseIterable, Identifiable {
    case edit = "Монтаж"
    case speed = "Скорость"
    case audio = "Звук"
    case effects = "3D / FX"
    case filters = "Цвет"
    case text = "Текст"
    case canvas = "Формат"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .edit: return "scissors"
        case .speed: return "gauge.with.dots.needle.67percent"
        case .audio: return "music.note"
        case .effects: return "cube.transparent"
        case .filters: return "slider.horizontal.3"
        case .text: return "textformat"
        case .canvas: return "aspectratio"
        }
    }
}

struct LiveTaskStatus: Equatable {
    var isActive: Bool = false
    var progress: Double = 0.0
    var stageTitle: String = ""
    var detailText: String = ""
    var isFinished: Bool = false
    var isFailed: Bool = false
}

struct EditorSnapshot: Equatable {
    let clips: [VideoClip]
    let audioTrack: AudioTrack?
    let effects: [VideoEffect]
    let textOverlays: [TextOverlay]
    let filterPreset: FilterPreset
    let colorAdjustments: ColorAdjustments
    let aspectRatio: AspectRatioPreset
}

// MARK: - Color Hex Helper

extension UIColor {
    convenience init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var intVal: UInt64 = 0xFFFFFF
        Scanner(string: cleaned).scanHexInt64(&intVal)
        let r = CGFloat((intVal >> 16) & 0xFF) / 255.0
        let g = CGFloat((intVal >> 8) & 0xFF) / 255.0
        let b = CGFloat(intVal & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}

extension Color {
    init(hex: String) {
        self.init(uiColor: UIColor(hex: hex))
    }
}

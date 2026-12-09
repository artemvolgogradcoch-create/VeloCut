import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import UIKit

struct BuiltComposition {
    let composition: AVMutableComposition
    let videoComposition: AVMutableVideoComposition
    let audioMix: AVMutableAudioMix
    let totalDuration: Double
}

struct ClipSegmentTiming {
    let startTime: Double
    let endTime: Double
    let transition: ClipTransition
}

enum CompositionBuilder {
    static func build(
        clips: [VideoClip],
        audioTrack: AudioTrack?,
        effects: [VideoEffect],
        textOverlays: [TextOverlay],
        filterPreset: FilterPreset,
        adjustments: ColorAdjustments,
        aspectRatio: AspectRatioPreset,
        renderSize: CGSize,
        fps: Int = 30
    ) async throws -> BuiltComposition {
        let composition = AVMutableComposition()
        guard let videoCompTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw NSError(domain: "VeloCut", code: 1, userInfo: [NSLocalizedDescriptionKey: "Не удалось создать видеотрек"])
        }

        let clipAudioTrack = composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
        )

        var audioMixParams: [AVMutableAudioMixInputParameters] = []
        let clipAudioParams = clipAudioTrack.map { AVMutableAudioMixInputParameters(track: $0) }

        var cursor = CMTime.zero
        var segments: [ClipSegmentTiming] = []
        var preferredTransform: CGAffineTransform = .identity
        var hasSetTransform = false

        for clip in clips {
            let asset = AVURLAsset(url: clip.sourceURL)
            let videoTracks = try await asset.loadTracks(withMediaType: .video)
            guard let srcVideo = videoTracks.first else { continue }

            if !hasSetTransform {
                preferredTransform = try await srcVideo.load(.preferredTransform)
                hasSetTransform = true
            }

            let startCM = CMTime(seconds: clip.trimStart, preferredTimescale: 600)
            let durationCM = CMTime(seconds: clip.trimmedSourceDuration, preferredTimescale: 600)
            let sourceRange = CMTimeRange(start: startCM, duration: durationCM)

            try videoCompTrack.insertTimeRange(sourceRange, of: srcVideo, at: cursor)

            let targetDurationCM = CMTime(seconds: clip.effectiveDuration, preferredTimescale: 600)
            let insertedRange = CMTimeRange(start: cursor, duration: durationCM)
            if abs(clip.speed - 1.0) > 0.01 {
                videoCompTrack.scaleTimeRange(insertedRange, toDuration: targetDurationCM)
            }

            // Original clip audio
            if let clipAudioTrack = clipAudioTrack {
                let audioTracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
                if let srcAudio = audioTracks.first {
                    try? clipAudioTrack.insertTimeRange(sourceRange, of: srcAudio, at: cursor)
                    if abs(clip.speed - 1.0) > 0.01 {
                        clipAudioTrack.scaleTimeRange(insertedRange, toDuration: targetDurationCM)
                    }
                    let effectiveVol: Float = clip.isMuted ? 0.0 : clip.volume
                    clipAudioParams?.setVolume(effectiveVol, at: cursor)
                } else {
                    clipAudioParams?.setVolume(0.0, at: cursor)
                }
            }

            let segStart = cursor.seconds
            cursor = CMTimeAdd(cursor, targetDurationCM)
            let segEnd = cursor.seconds
            segments.append(ClipSegmentTiming(startTime: segStart, endTime: segEnd, transition: clip.transition))
        }

        if let clipAudioParams = clipAudioParams {
            audioMixParams.append(clipAudioParams)
        }

        // Preserve preferred orientation on video track so CoreImage sees upright frames
        videoCompTrack.preferredTransform = preferredTransform

        let totalSeconds = max(0.1, cursor.seconds)

        // Optional Background Music Track
        if let bgm = audioTrack,
           let bgmCompTrack = composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
           ) {
            let bgmAsset = AVURLAsset(url: bgm.sourceURL)
            let bgmTracks = (try? await bgmAsset.loadTracks(withMediaType: .audio)) ?? []
            if let srcBgm = bgmTracks.first {
                let startSec = min(bgm.startOffset, max(0, bgm.duration - 0.1))
                let available = max(0.1, bgm.duration - startSec)
                let insertSec = min(available, totalSeconds)
                let bgmRange = CMTimeRange(
                    start: CMTime(seconds: startSec, preferredTimescale: 600),
                    duration: CMTime(seconds: insertSec, preferredTimescale: 600)
                )
                try? bgmCompTrack.insertTimeRange(bgmRange, of: srcBgm, at: .zero)

                let bgmParams = AVMutableAudioMixInputParameters(track: bgmCompTrack)
                let vol = bgm.volume
                bgmParams.setVolume(vol, at: .zero)

                if bgm.fadeIn && insertSec > 0.8 {
                    let fadeRange = CMTimeRange(
                        start: .zero,
                        duration: CMTime(seconds: min(0.8, insertSec * 0.25), preferredTimescale: 600)
                    )
                    bgmParams.setVolumeRamp(fromStartVolume: 0.0, toEndVolume: vol, timeRange: fadeRange)
                }
                if bgm.fadeOut && insertSec > 1.0 {
                    let fadeDur = min(1.0, insertSec * 0.25)
                    let fadeRange = CMTimeRange(
                        start: CMTime(seconds: insertSec - fadeDur, preferredTimescale: 600),
                        duration: CMTime(seconds: fadeDur, preferredTimescale: 600)
                    )
                    bgmParams.setVolumeRamp(fromStartVolume: vol, toEndVolume: 0.0, timeRange: fadeRange)
                }
                audioMixParams.append(bgmParams)
            }
        }

        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = audioMixParams

        // Pre-render text overlays as CIImages for fast, WYSIWYG preview + export
        let renderedTexts: [(overlay: TextOverlay, image: CIImage)] = textOverlays.compactMap { overlay in
            guard !overlay.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            guard let ciImg = renderTextOverlay(overlay, renderSize: renderSize) else { return nil }
            return (overlay, ciImg)
        }

        let capturedEffects = effects
        let capturedPreset = filterPreset
        let capturedAdjustments = adjustments
        let capturedSegments = segments

        let videoComposition = AVMutableVideoComposition(asset: composition) { request in
            let t = request.compositionTime.seconds
            let source = request.sourceImage

            // 1. Aspect-Fill crop to target canvas renderSize
            var frame = aspectFill(source, to: renderSize)
            let canvasRect = CGRect(origin: .zero, size: renderSize)

            // 2. Color Preset + Manual Color Grading
            frame = applyColorGrade(frame, preset: capturedPreset, adjustments: capturedAdjustments, rect: canvasRect)

            // 3. Clip Boundary Transitions (including 3D Flip)
            frame = applyTransitions(frame, time: t, segments: capturedSegments, rect: canvasRect)

            // 4. Timed VFX & 3D Perspective Camera Effects
            for fx in capturedEffects where t >= fx.startTime && t <= fx.endTime {
                let localProgress = (t - fx.startTime) / max(0.001, fx.duration)
                frame = applyEffect(frame, effect: fx, progress: localProgress, time: t, rect: canvasRect)
            }

            // 5. Timed Text Overlays (Identical in Preview & Export)
            for item in renderedTexts where t >= item.overlay.startTime && t <= item.overlay.endTime {
                let localT = t - item.overlay.startTime
                let fadeInAlpha = min(1.0, localT / 0.14)
                let remaining = item.overlay.endTime - t
                let fadeOutAlpha = min(1.0, remaining / 0.14)
                let alpha = CGFloat(max(0.0, min(fadeInAlpha, fadeOutAlpha)))

                var textLayer = item.image
                if alpha < 0.99 {
                    let alphaFilter = CIFilter.colorMatrix()
                    alphaFilter.inputImage = textLayer
                    alphaFilter.aVector = CIVector(x: 0, y: 0, z: 0, w: alpha)
                    textLayer = alphaFilter.outputImage ?? textLayer
                }
                frame = textLayer.composited(over: frame)
            }

            // Final clamp to exact canvas bounds
            let finalFrame = frame.cropped(to: canvasRect)
            request.finish(with: finalFrame, context: nil)
        }

        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(max(24, fps)))

        return BuiltComposition(
            composition: composition,
            videoComposition: videoComposition,
            audioMix: audioMix,
            totalDuration: totalSeconds
        )
    }

    // MARK: - Aspect Fill Geometry

    private static func aspectFill(_ image: CIImage, to targetSize: CGSize) -> CIImage {
        let extent = image.extent
        guard extent.width > 1, extent.height > 1 else {
            return CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: targetSize))
        }

        let normalized = image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
        let scaleX = targetSize.width / extent.width
        let scaleY = targetSize.height / extent.height
        let scale = max(scaleX, scaleY)

        let scaledW = extent.width * scale
        let scaledH = extent.height * scale
        let dx = (targetSize.width - scaledW) * 0.5
        let dy = (targetSize.height - scaledH) * 0.5

        let transform = CGAffineTransform(scaleX: scale, y: scale)
            .concatenating(CGAffineTransform(translationX: dx, y: dy))
        return normalized.transformed(by: transform)
            .cropped(to: CGRect(origin: .zero, size: targetSize))
    }

    // MARK: - Color Presets & Manual Grading

    private static func applyColorGrade(
        _ input: CIImage,
        preset: FilterPreset,
        adjustments: ColorAdjustments,
        rect: CGRect
    ) -> CIImage {
        var img = input

        switch preset {
        case .none:
            break
        case .cinema:
            let mono = CIFilter.colorControls()
            mono.inputImage = img
            mono.contrast = 1.14
            mono.saturation = 0.88
            img = mono.outputImage ?? img

            let temp = CIFilter.temperatureAndTint()
            temp.inputImage = img
            temp.neutral = CIVector(x: 6500, y: 0)
            temp.targetNeutral = CIVector(x: 5600, y: -8)
            img = temp.outputImage ?? img
        case .warm:
            let temp = CIFilter.temperatureAndTint()
            temp.inputImage = img
            temp.neutral = CIVector(x: 6500, y: 0)
            temp.targetNeutral = CIVector(x: 5000, y: 6)
            img = temp.outputImage ?? img
        case .cold:
            let temp = CIFilter.temperatureAndTint()
            temp.inputImage = img
            temp.neutral = CIVector(x: 6500, y: 0)
            temp.targetNeutral = CIVector(x: 8200, y: -4)
            img = temp.outputImage ?? img
        case .vintage:
            let f = CIFilter.photoEffectInstant()
            f.inputImage = img
            img = f.outputImage ?? img
        case .noir:
            let f = CIFilter.photoEffectNoir()
            f.inputImage = img
            img = f.outputImage ?? img
        case .vivid:
            let c = CIFilter.colorControls()
            c.inputImage = img
            c.saturation = 1.38
            c.contrast = 1.12
            img = c.outputImage ?? img
        case .fade:
            let f = CIFilter.photoEffectFade()
            f.inputImage = img
            img = f.outputImage ?? img
        }

        if !adjustments.isDefault {
            let controls = CIFilter.colorControls()
            controls.inputImage = img
            controls.brightness = Float(adjustments.brightness)
            controls.contrast = Float(adjustments.contrast)
            controls.saturation = Float(adjustments.saturation)
            img = controls.outputImage ?? img

            if adjustments.vignette > 0.01 {
                let vig = CIFilter.vignette()
                vig.inputImage = img
                vig.intensity = Float(adjustments.vignette * 1.4)
                vig.radius = Float(max(rect.width, rect.height) * 0.0025 + 1.6)
                img = vig.outputImage ?? img
            }

            if adjustments.sharpness > 0.01 {
                let sharp = CIFilter.sharpenLuminance()
                sharp.inputImage = img
                sharp.sharpness = Float(adjustments.sharpness)
                img = sharp.outputImage ?? img
            }
        }

        return img.cropped(to: rect)
    }

    // MARK: - 3D Perspective Camera Projection

    private static func apply3DPerspective(
        _ input: CIImage,
        rect: CGRect,
        yaw: Double,
        pitch: Double,
        roll: Double,
        zoom: Double
    ) -> CIImage {
        let w = Double(rect.width)
        let h = Double(rect.height)
        let cx = w * 0.5
        let cy = h * 0.5
        let focal = max(w, h) * 1.35

        func project(x: Double, y: Double) -> CGPoint {
            let lx = x * zoom
            let ly = y * zoom
            let lz = 0.0

            // Rotate around X (pitch)
            let cosX = cos(pitch), sinX = sin(pitch)
            let y1 = ly * cosX - lz * sinX
            let z1 = ly * sinX + lz * cosX
            let x1 = lx

            // Rotate around Y (yaw)
            let cosY = cos(yaw), sinY = sin(yaw)
            let x2 = x1 * cosY + z1 * sinY
            let z2 = -x1 * sinY + z1 * cosY
            let y2 = y1

            // Rotate around Z (roll)
            let cosZ = cos(roll), sinZ = sin(roll)
            let x3 = x2 * cosZ - y2 * sinZ
            let y3 = x2 * sinZ + y2 * cosZ

            let denom = max(120.0, focal - z2)
            let factor = focal / denom
            return CGPoint(x: cx + x3 * factor, y: cy + y3 * factor)
        }

        let tl = project(x: -cx, y: cy)
        let tr = project(x: cx, y: cy)
        let br = project(x: cx, y: -cy)
        let bl = project(x: -cx, y: -cy)

        let bg = CIImage(color: CIColor(red: 0.04, green: 0.04, blue: 0.05)).cropped(to: rect)
        let perspective = CIFilter.perspectiveTransform()
        perspective.inputImage = input
        perspective.topLeft = tl
        perspective.topRight = tr
        perspective.bottomRight = br
        perspective.bottomLeft = bl

        if let warped = perspective.outputImage {
            return warped.composited(over: bg).cropped(to: rect)
        }
        return input
    }

    // MARK: - Transitions

    private static func applyTransitions(
        _ input: CIImage,
        time t: Double,
        segments: [ClipSegmentTiming],
        rect: CGRect
    ) -> CIImage {
        var img = input

        for index in 1..<segments.count {
            let seg = segments[index]
            let transition = seg.transition
            guard transition != .none else { continue }
            let half = transition.duration * 0.5
            let dist = abs(t - seg.startTime)
            guard dist <= half else { continue }

            let strength = 1.0 - (dist / max(0.001, half)) // 0 at edges -> 1 at cut

            switch transition {
            case .none:
                break
            case .crossfade:
                let exp = CIFilter.exposureAdjust()
                exp.inputImage = img
                exp.ev = Float(-strength * 1.4)
                img = exp.outputImage ?? img
            case .flashWhite:
                let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: CGFloat(strength * 0.92))).cropped(to: rect)
                img = white.composited(over: img)
            case .flashBlack:
                let black = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: CGFloat(strength * 0.96))).cropped(to: rect)
                img = black.composited(over: img)
            case .zoomPunch:
                let scale = CGFloat(1.0 + strength * 0.24)
                img = scaleAroundCenter(img, scale: scale, rect: rect)
            case .threeDFlip:
                let direction: Double = t < seg.startTime ? 1.0 : -1.0
                let yaw = direction * strength * 1.15
                img = apply3DPerspective(img, rect: rect, yaw: yaw, pitch: 0.0, roll: 0.0, zoom: 1.0 - strength * 0.12)
            }
        }

        return img.cropped(to: rect)
    }

    // MARK: - Timed Effects (3D + TikTok/Edit VFX)

    private static func applyEffect(
        _ input: CIImage,
        effect: VideoEffect,
        progress p: Double,
        time t: Double,
        rect: CGRect
    ) -> CIImage {
        let strength = effect.intensity
        let envelope = sin(p * .pi) // Smooth 0 -> 1 -> 0

        switch effect.kind {
        case .threeDZoom:
            let zoom = 1.0 + (0.28 * strength) * envelope
            let pitch = 0.22 * strength * sin(p * .pi * 2.0)
            let yaw = 0.18 * strength * cos(p * .pi * 1.5)
            return apply3DPerspective(input, rect: rect, yaw: yaw, pitch: pitch, roll: 0.0, zoom: zoom)

        case .threeDSwing:
            let yaw = 0.36 * strength * sin(p * .pi * 2.0)
            let roll = 0.09 * strength * cos(p * .pi * 2.0)
            let zoom = 1.14 + 0.06 * strength
            return apply3DPerspective(input, rect: rect, yaw: yaw, pitch: 0.06 * strength, roll: roll, zoom: zoom)

        case .threeDTilt:
            let pitch = 0.34 * strength * envelope
            let yaw = -0.26 * strength * envelope
            let roll = 0.07 * strength * envelope
            return apply3DPerspective(input, rect: rect, yaw: yaw, pitch: pitch, roll: roll, zoom: 1.16)

        case .cameraShake:
            let decay = pow(1.0 - p, 1.35)
            let amp = Double(rect.width) * 0.036 * strength * decay
            let dx = sin(t * 62.0) * amp
            let dy = cos(t * 77.0) * amp * 0.8
            let rot = sin(t * 48.0) * 0.045 * strength * decay
            let zoomed = scaleAroundCenter(input, scale: 1.12, rect: rect)
            let cx = rect.width * 0.5
            let cy = rect.height * 0.5
            let transform = CGAffineTransform(translationX: -cx, y: -cy)
                .concatenating(CGAffineTransform(rotationAngle: CGFloat(rot)))
                .concatenating(CGAffineTransform(translationX: cx + CGFloat(dx), y: cy + CGFloat(dy)))
            return zoomed.clampedToExtent().transformed(by: transform).cropped(to: rect)

        case .flashBeat:
            let decay = pow(1.0 - p, 2.2)
            let exp = CIFilter.exposureAdjust()
            exp.inputImage = input
            exp.ev = Float(decay * 2.8 * strength)
            return (exp.outputImage ?? input).cropped(to: rect)

        case .zoomPulse:
            let punch = pow(1.0 - p, 1.8)
            let scale = CGFloat(1.0 + 0.32 * strength * punch)
            return scaleAroundCenter(input, scale: scale, rect: rect)

        case .chromaticSplit:
            let shift = CGFloat(rect.width * 0.014 * strength * envelope)
            let rMatrix = CIFilter.colorMatrix()
            rMatrix.inputImage = input.transformed(by: CGAffineTransform(translationX: shift, y: 0))
            rMatrix.gVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            rMatrix.bVector = CIVector(x: 0, y: 0, z: 0, w: 0)

            let gMatrix = CIFilter.colorMatrix()
            gMatrix.inputImage = input
            gMatrix.rVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            gMatrix.bVector = CIVector(x: 0, y: 0, z: 0, w: 0)

            let bMatrix = CIFilter.colorMatrix()
            bMatrix.inputImage = input.transformed(by: CGAffineTransform(translationX: -shift, y: 0))
            bMatrix.rVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            bMatrix.gVector = CIVector(x: 0, y: 0, z: 0, w: 0)

            guard let rImg = rMatrix.outputImage,
                  let gImg = gMatrix.outputImage,
                  let bImg = bMatrix.outputImage else { return input }

            let addRG = CIFilter.additionCompositing()
            addRG.inputImage = rImg
            addRG.backgroundImage = gImg
            guard let rg = addRG.outputImage else { return input }

            let addRGB = CIFilter.additionCompositing()
            addRGB.inputImage = bImg
            addRGB.backgroundImage = rg
            return (addRGB.outputImage ?? input).cropped(to: rect)

        case .vhsGlitch:
            let jitter = CGFloat(sin(t * 95.0) * Double(rect.width) * 0.015 * strength)
            let shifted = input.clampedToExtent()
                .transformed(by: CGAffineTransform(translationX: jitter, y: 0))
                .cropped(to: rect)
            let controls = CIFilter.colorControls()
            controls.inputImage = shifted
            controls.contrast = Float(1.12 + 0.15 * strength)
            controls.saturation = Float(1.0 + 0.35 * strength)
            let graded = controls.outputImage ?? shifted

            let noise = CIFilter.randomGenerator().outputImage?.cropped(to: rect)
            if let noise = noise {
                let alphaNoise = CIFilter.colorMatrix()
                alphaNoise.inputImage = noise
                alphaNoise.aVector = CIVector(x: 0, y: 0, z: 0, w: CGFloat(0.08 * strength))
                if let grain = alphaNoise.outputImage {
                    return grain.composited(over: graded).cropped(to: rect)
                }
            }
            return graded.cropped(to: rect)

        case .blurPulse:
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = input.clampedToExtent()
            blur.radius = Float(22.0 * strength * envelope)
            return (blur.outputImage ?? input).cropped(to: rect)

        case .neonStrobe:
            let hue = CIFilter.hueAdjust()
            hue.inputImage = input
            hue.angle = Float(p * .pi * 2.0 * strength)
            return (hue.outputImage ?? input).cropped(to: rect)
        }
    }

    private static func scaleAroundCenter(_ image: CIImage, scale: CGFloat, rect: CGRect) -> CIImage {
        let cx = rect.width * 0.5
        let cy = rect.height * 0.5
        let transform = CGAffineTransform(translationX: -cx, y: -cy)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: cx, y: cy))
        return image.clampedToExtent().transformed(by: transform).cropped(to: rect)
    }

    // MARK: - WYSIWYG Text Overlay Renderer

    private static func renderTextOverlay(_ overlay: TextOverlay, renderSize: CGSize) -> CIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false

        let renderer = UIGraphicsImageRenderer(size: renderSize, format: format)
        let uiImage = renderer.image { ctx in
            let scaleFactor = renderSize.width / 390.0
            let fontPx = CGFloat(overlay.fontSize) * scaleFactor * 0.55

            let font: UIFont
            switch overlay.style {
            case .tiktokBold:
                font = UIFont.systemFont(ofSize: fontPx, weight: .heavy)
            case .subtitleBox:
                font = UIFont.systemFont(ofSize: fontPx, weight: .bold)
            case .editorial:
                if let descriptor = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .title1).withDesign(.serif) {
                    font = UIFont(descriptor: descriptor, size: fontPx)
                } else {
                    font = UIFont.systemFont(ofSize: fontPx, weight: .semibold)
                }
            case .glowAccent:
                font = UIFont.systemFont(ofSize: fontPx, weight: .black)
            }

            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            paragraph.lineBreakMode = .byWordWrapping

            let textColor = UIColor(hex: overlay.textColorHex)
            var attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: textColor,
                .paragraphStyle: paragraph
            ]

            switch overlay.style {
            case .tiktokBold:
                attrs[.strokeColor] = UIColor.black
                attrs[.strokeWidth] = -4.5
            case .subtitleBox:
                break
            case .editorial:
                let shadow = NSShadow()
                shadow.shadowColor = UIColor.black.withAlphaComponent(0.75)
                shadow.shadowBlurRadius = 10 * scaleFactor
                shadow.shadowOffset = CGSize(width: 0, height: 3 * scaleFactor)
                attrs[.shadow] = shadow
            case .glowAccent:
                let shadow = NSShadow()
                shadow.shadowColor = textColor.withAlphaComponent(0.9)
                shadow.shadowBlurRadius = 18 * scaleFactor
                shadow.shadowOffset = .zero
                attrs[.shadow] = shadow
                attrs[.strokeColor] = UIColor.black.withAlphaComponent(0.65)
                attrs[.strokeWidth] = -2.5
            }

            let maxWidth = renderSize.width * 0.84
            let attrString = NSAttributedString(string: overlay.text, attributes: attrs)
            let bounding = attrString.boundingRect(
                with: CGSize(width: maxWidth, height: renderSize.height * 0.5),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            ).integral

            let centerX = renderSize.width * CGFloat(overlay.normalizedX)
            let centerY = renderSize.height * CGFloat(overlay.normalizedY)
            let drawRect = CGRect(
                x: centerX - bounding.width * 0.5,
                y: centerY - bounding.height * 0.5,
                width: bounding.width,
                height: bounding.height
            )

            if overlay.style == .subtitleBox {
                let padX: CGFloat = 18 * scaleFactor
                let padY: CGFloat = 10 * scaleFactor
                let pillRect = drawRect.insetBy(dx: -padX, dy: -padY)
                let path = UIBezierPath(roundedRect: pillRect, cornerRadius: 12 * scaleFactor)
                UIColor.black.withAlphaComponent(0.74).setFill()
                path.fill()
            }

            attrString.draw(in: drawRect)
        }

        return CIImage(image: uiImage)
    }
}

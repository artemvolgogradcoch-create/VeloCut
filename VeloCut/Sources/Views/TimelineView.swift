import SwiftUI

struct TimelineView: View {
    @ObservedObject var vm: EditorViewModel

    private let pixelsPerSecond: CGFloat = 58.0

    var body: some View {
        let totalWidth = max(240, CGFloat(max(vm.totalDuration, 1.0)) * pixelsPerSecond)

        VStack(spacing: 0) {
            // Transport strip
            HStack(spacing: 14) {
                Button(action: { vm.togglePlayPause() }) {
                    Image(systemName: vm.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)
                        .background(StudioTheme.elevatedBg)
                        .clipShape(Circle())
                }

                HStack(spacing: 4) {
                    Text(formatTime(vm.currentTime))
                        .foregroundColor(.white)
                    Text("/")
                        .foregroundColor(StudioTheme.textSecondary)
                    Text(formatTime(vm.totalDuration))
                        .foregroundColor(StudioTheme.textSecondary)
                }
                .font(.system(size: 12, weight: .semibold, design: .monospaced))

                Spacer()

                Button(action: { vm.splitAtPlayhead() }) {
                    HStack(spacing: 4) {
                        Image(systemName: "scissors")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Разрезать")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(StudioTheme.elevatedBg)
                    .overlay(
                        Capsule().stroke(StudioTheme.hairline, lineWidth: 1)
                    )
                    .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(StudioTheme.panelBg)
            .overlay(Rectangle().frame(height: 1).foregroundColor(StudioTheme.hairline), alignment: .bottom)

            // Multi-track scrollable timeline
            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 6) {
                        // 1. Time Ruler
                        timeRuler(totalWidth: totalWidth)

                        // 2. Video Clip Filmstrip Track
                        HStack(spacing: 2) {
                            ForEach(Array(vm.clips.enumerated()), id: \.element.id) { index, clip in
                                let clipW = max(36, CGFloat(clip.effectiveDuration) * pixelsPerSecond)
                                let isSelected = vm.selectedClipID == clip.id

                                ZStack(alignment: .topLeading) {
                                    // Thumbnails row
                                    HStack(spacing: 0) {
                                        if clip.thumbnails.isEmpty {
                                            Rectangle().fill(StudioTheme.elevatedBg)
                                        } else {
                                            ForEach(Array(clip.thumbnails.enumerated()), id: \.offset) { _, img in
                                                Image(uiImage: img)
                                                    .resizable()
                                                    .aspectRatio(contentMode: .fill)
                                                    .frame(width: clipW / CGFloat(clip.thumbnails.count), height: 50)
                                                    .clipped()
                                            }
                                        }
                                    }
                                    .frame(width: clipW, height: 50)
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .stroke(isSelected ? Color.white : Color.white.opacity(0.18), lineWidth: isSelected ? 2 : 1)
                                    )

                                    // Clip speed + transition badges
                                    HStack(spacing: 4) {
                                        if abs(clip.speed - 1.0) > 0.01 {
                                            Text(String(format: "%.2gx", clip.speed))
                                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                                .foregroundColor(.black)
                                                .padding(.horizontal, 4)
                                                .padding(.vertical, 1)
                                                .background(Color.white.opacity(0.9))
                                                .clipShape(RoundedRectangle(cornerRadius: 3))
                                        }
                                        if clip.isMuted {
                                            Image(systemName: "speaker.slash.fill")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundColor(.white)
                                                .padding(3)
                                                .background(Color.black.opacity(0.65))
                                                .clipShape(Circle())
                                        }
                                        if index > 0 && clip.transition != .none {
                                            Image(systemName: clip.transition.symbol)
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundColor(.white)
                                                .padding(3)
                                                .background(StudioTheme.accent)
                                                .clipShape(Circle())
                                        }
                                    }
                                    .padding(4)
                                }
                                .onTapGesture {
                                    vm.selectedClipID = clip.id
                                    vm.impact(.light)
                                }
                            }
                        }

                        // 3. 3D / VFX Effects Track
                        if !vm.effects.isEmpty {
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.white.opacity(0.03))
                                    .frame(width: totalWidth, height: 22)

                                ForEach(vm.effects) { fx in
                                    let x = CGFloat(fx.startTime) * pixelsPerSecond
                                    let w = max(44, CGFloat(fx.duration) * pixelsPerSecond)
                                    let selected = vm.selectedEffectID == fx.id

                                    HStack(spacing: 4) {
                                        Image(systemName: fx.kind.symbol)
                                            .font(.system(size: 9, weight: .bold))
                                        Text(fx.kind.rawValue)
                                            .font(.system(size: 10, weight: .semibold))
                                            .lineLimit(1)
                                    }
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 6)
                                    .frame(width: w, height: 20, alignment: .leading)
                                    .background(fx.kind.is3D ? StudioTheme.accent.opacity(0.82) : StudioTheme.fxTrack.opacity(0.82))
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .stroke(selected ? Color.white : Color.clear, lineWidth: 1.5)
                                    )
                                    .offset(x: x)
                                    .onTapGesture {
                                        vm.selectedEffectID = fx.id
                                        vm.selectedTab = .effects
                                        vm.impact(.light)
                                    }
                                }
                            }
                            .frame(width: totalWidth, height: 22, alignment: .leading)
                        }

                        // 4. Text Track
                        if !vm.textOverlays.isEmpty {
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.white.opacity(0.03))
                                    .frame(width: totalWidth, height: 22)

                                ForEach(vm.textOverlays) { overlay in
                                    let x = CGFloat(overlay.startTime) * pixelsPerSecond
                                    let w = max(50, CGFloat(overlay.duration) * pixelsPerSecond)
                                    let selected = vm.selectedTextID == overlay.id

                                    HStack(spacing: 4) {
                                        Image(systemName: "textformat")
                                            .font(.system(size: 9, weight: .bold))
                                        Text(overlay.text)
                                            .font(.system(size: 10, weight: .semibold))
                                            .lineLimit(1)
                                    }
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 6)
                                    .frame(width: w, height: 20, alignment: .leading)
                                    .background(StudioTheme.textTrack)
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .stroke(selected ? Color.white : Color.clear, lineWidth: 1.5)
                                    )
                                    .offset(x: x)
                                    .onTapGesture {
                                        vm.selectedTextID = overlay.id
                                        vm.selectedTab = .text
                                        vm.impact(.light)
                                    }
                                }
                            }
                            .frame(width: totalWidth, height: 22, alignment: .leading)
                        }

                        // 5. Audio Music Track
                        if let audio = vm.audioTrack {
                            HStack(spacing: 6) {
                                Image(systemName: "music.note")
                                    .font(.system(size: 10, weight: .bold))
                                Text(audio.title)
                                    .font(.system(size: 10, weight: .semibold))
                                    .lineLimit(1)
                                Spacer()
                                Text("\(Int(audio.volume * 100))%")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                            }
                            .foregroundColor(.black)
                            .padding(.horizontal, 8)
                            .frame(width: totalWidth, height: 22)
                            .background(StudioTheme.audioTrack.opacity(0.9))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .onTapGesture {
                                vm.selectedTab = .audio
                                vm.impact(.light)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)

                    // Playhead Indicator Line
                    let playheadX = 16 + CGFloat(vm.currentTime) * pixelsPerSecond
                    VStack(spacing: 0) {
                        Circle()
                            .fill(StudioTheme.accent)
                            .frame(width: 9, height: 9)
                        Rectangle()
                            .fill(StudioTheme.accent)
                            .frame(width: 2)
                    }
                    .offset(x: playheadX - 4.5)
                    .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            vm.pauseIfPlaying()
                            let x = max(0, value.location.x - 16)
                            let sec = Double(x / pixelsPerSecond)
                            vm.seek(to: sec)
                        }
                )
            }
            .frame(maxHeight: 156)
            .background(StudioTheme.canvasBg)
        }
    }

    private func timeRuler(totalWidth: CGFloat) -> some View {
        let maxSec = max(1, Int(ceil(vm.totalDuration)))
        return ZStack(alignment: .bottomLeading) {
            Rectangle()
                .fill(Color.clear)
                .frame(width: totalWidth, height: 16)

            ForEach(0...maxSec, id: \.self) { sec in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(sec)s")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundColor(StudioTheme.textSecondary)
                    Rectangle()
                        .fill(Color.white.opacity(0.22))
                        .frame(width: 1, height: 4)
                }
                .offset(x: CGFloat(sec) * pixelsPerSecond)
            }
        }
        .frame(width: totalWidth, height: 18, alignment: .bottomLeading)
    }

    private func formatTime(_ seconds: Double) -> String {
        let safe = max(0, seconds)
        let mins = Int(safe) / 60
        let secs = Int(safe) % 60
        let tenths = Int((safe - floor(safe)) * 10)
        return String(format: "%02d:%02d.%d", mins, secs, tenths)
    }
}

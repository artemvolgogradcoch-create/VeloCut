import SwiftUI

struct ToolPanelsView: View {
    @ObservedObject var vm: EditorViewModel
    let onImportAudioTap: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            switch vm.selectedTab {
            case .edit:
                editPanel
            case .speed:
                speedPanel
            case .audio:
                audioPanel
            case .effects:
                effectsPanel
            case .filters:
                filtersPanel
            case .text:
                textPanel
            case .canvas:
                canvasPanel
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(height: 158, alignment: .top)
        .background(StudioTheme.panelBg)
        .overlay(Rectangle().frame(height: 1).foregroundColor(StudioTheme.hairline), alignment: .top)
    }

    // MARK: - 1. Edit / Clip Panel

    @ViewBuilder
    private var editPanel: some View {
        if let idx = vm.selectedClipIndex, vm.clips.indices.contains(idx) {
            let clip = vm.clips[idx]
            VStack(spacing: 10) {
                // Action strip
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        actionChip(title: "Разрезать", symbol: "scissors") { vm.splitAtPlayhead() }
                        actionChip(title: "Дубль", symbol: "plus.square.on.square") { vm.duplicateSelectedClip() }
                        actionChip(title: clip.isMuted ? "Вкл. звук" : "Без звука", symbol: clip.isMuted ? "speaker.wave.2.fill" : "speaker.slash.fill") {
                            vm.pushUndo()
                            vm.clips[idx].isMuted.toggle()
                            vm.scheduleRebuild(immediate: true)
                        }
                        if idx > 0 {
                            actionChip(title: "Влево", symbol: "arrow.left") { vm.moveSelectedClip(direction: -1) }
                        }
                        if idx < vm.clips.count - 1 {
                            actionChip(title: "Вправо", symbol: "arrow.right") { vm.moveSelectedClip(direction: 1) }
                        }
                        actionChip(title: "Удалить", symbol: "trash", isDestructive: true) { vm.deleteSelectedClip() }
                    }
                }

                // Trim Start & End
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Начало: \(String(format: "%.1fs", clip.trimStart))")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundColor(StudioTheme.textSecondary)
                        Slider(
                            value: Binding(
                                get: { vm.clips[idx].trimStart },
                                set: { newVal in
                                    let maxStart = max(0, vm.clips[idx].trimEnd - 0.15)
                                    vm.clips[idx].trimStart = min(max(0, newVal), maxStart)
                                    vm.scheduleRebuild(immediate: false)
                                }
                            ),
                            in: 0...max(0.2, clip.assetDuration - 0.15)
                        )
                        .tint(StudioTheme.accent)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Конец: \(String(format: "%.1fs", clip.trimEnd))")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundColor(StudioTheme.textSecondary)
                        Slider(
                            value: Binding(
                                get: { vm.clips[idx].trimEnd },
                                set: { newVal in
                                    let minEnd = min(clip.assetDuration, vm.clips[idx].trimStart + 0.15)
                                    vm.clips[idx].trimEnd = max(minEnd, min(clip.assetDuration, newVal))
                                    vm.scheduleRebuild(immediate: false)
                                }
                            ),
                            in: 0.15...max(0.2, clip.assetDuration)
                        )
                        .tint(StudioTheme.accent)
                    }
                }

                // Clip transition picker (applies to cut before this clip)
                if idx > 0 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Text("Переход:")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(StudioTheme.textSecondary)
                            ForEach(ClipTransition.allCases) { tr in
                                let active = clip.transition == tr
                                Button {
                                    vm.pushUndo()
                                    vm.clips[idx].transition = tr
                                    vm.scheduleRebuild(immediate: true)
                                    vm.impact(.light)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: tr.symbol)
                                            .font(.system(size: 10))
                                        Text(tr.rawValue)
                                            .font(.system(size: 11, weight: .semibold))
                                    }
                                    .foregroundColor(active ? .white : StudioTheme.textSecondary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(active ? StudioTheme.accent : StudioTheme.elevatedBg)
                                    .clipShape(Capsule())
                                }
                            }
                        }
                    }
                }
            }
        } else {
            emptyToolNotice("Добавь видеоклип, чтобы начать монтаж")
        }
    }

    // MARK: - 2. Speed Panel

    @ViewBuilder
    private var speedPanel: some View {
        if let idx = vm.selectedClipIndex, vm.clips.indices.contains(idx) {
            let speedPresets: [Double] = [0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0, 4.0]
            VStack(spacing: 12) {
                HStack {
                    Text("Скорость клипа")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Text(String(format: "%.2fx", vm.clips[idx].speed))
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundColor(StudioTheme.accent)
                }

                Slider(
                    value: Binding(
                        get: { vm.clips[idx].speed },
                        set: { val in
                            vm.clips[idx].speed = val
                            vm.scheduleRebuild(immediate: false)
                        }
                    ),
                    in: 0.25...4.0,
                    step: 0.05
                )
                .tint(StudioTheme.accent)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(speedPresets, id: \.self) { preset in
                            let active = abs(vm.clips[idx].speed - preset) < 0.03
                            Button {
                                vm.pushUndo()
                                vm.clips[idx].speed = preset
                                vm.scheduleRebuild(immediate: true)
                                vm.impact(.light)
                            } label: {
                                Text(String(format: "%.2gx", preset))
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundColor(active ? .white : StudioTheme.textSecondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(active ? StudioTheme.accent : StudioTheme.elevatedBg)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }
            }
        } else {
            emptyToolNotice("Выбери клип на таймлайне")
        }
    }

    // MARK: - 3. Audio Panel

    private var audioPanel: some View {
        VStack(spacing: 10) {
            HStack {
                if let audio = vm.audioTrack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(audio.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text("Громкость: \(Int(audio.volume * 100))%")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(StudioTheme.audioTrack)
                    }
                    Spacer()
                    Button(action: onImportAudioTap) {
                        Text("Заменить")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(StudioTheme.elevatedBg)
                            .clipShape(Capsule())
                    }
                    Button(action: { vm.removeAudioTrack() }) {
                        Image(systemName: "trash")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(StudioTheme.accent)
                            .padding(8)
                            .background(StudioTheme.accent.opacity(0.14))
                            .clipShape(Circle())
                    }
                } else {
                    Button(action: onImportAudioTap) {
                        HStack(spacing: 8) {
                            Image(systemName: "music.note.list")
                                .font(.system(size: 15, weight: .semibold))
                            Text("Добавить музыку из Файлов (MP3 / M4A / WAV)")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(StudioTheme.elevatedBg)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(StudioTheme.hairline, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }

            if vm.audioTrack != nil {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Громкость трека")
                            .font(.system(size: 11))
                            .foregroundColor(StudioTheme.textSecondary)
                        Slider(
                            value: Binding(
                                get: { Double(vm.audioTrack?.volume ?? 0.85) },
                                set: { val in
                                    vm.audioTrack?.volume = Float(val)
                                    vm.scheduleRebuild(immediate: false)
                                }
                            ),
                            in: 0...1.5
                        )
                        .tint(StudioTheme.audioTrack)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Сдвиг: \(String(format: "%.1fs", vm.audioTrack?.startOffset ?? 0))")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(StudioTheme.textSecondary)
                        Slider(
                            value: Binding(
                                get: { vm.audioTrack?.startOffset ?? 0 },
                                set: { val in
                                    vm.audioTrack?.startOffset = val
                                    vm.scheduleRebuild(immediate: false)
                                }
                            ),
                            in: 0...max(1.0, (vm.audioTrack?.duration ?? 10) - 1.0)
                        )
                        .tint(StudioTheme.audioTrack)
                    }
                }

                HStack(spacing: 10) {
                    Toggle("Плавный вход", isOn: Binding(
                        get: { vm.audioTrack?.fadeIn ?? true },
                        set: { val in
                            vm.audioTrack?.fadeIn = val
                            vm.scheduleRebuild(immediate: true)
                        }
                    ))
                    .font(.system(size: 11, weight: .medium))
                    .tint(StudioTheme.audioTrack)

                    Toggle("Плавный выход", isOn: Binding(
                        get: { vm.audioTrack?.fadeOut ?? true },
                        set: { val in
                            vm.audioTrack?.fadeOut = val
                            vm.scheduleRebuild(immediate: true)
                        }
                    ))
                    .font(.system(size: 11, weight: .medium))
                    .tint(StudioTheme.audioTrack)
                }
            }
        }
    }

    // MARK: - 4. 3D & VFX Effects Panel

    private var effectsPanel: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(VideoEffectKind.allCases) { kind in
                        Button {
                            vm.addEffect(kind)
                        } label: {
                            VStack(spacing: 5) {
                                ZStack(alignment: .topTrailing) {
                                    Image(systemName: kind.symbol)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(.white)
                                        .frame(width: 44, height: 34)
                                        .background(kind.is3D ? StudioTheme.accent.opacity(0.24) : StudioTheme.elevatedBg)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .stroke(kind.is3D ? StudioTheme.accent : StudioTheme.hairline, lineWidth: 1)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                                    if kind.is3D {
                                        Text("3D")
                                            .font(.system(size: 8, weight: .black, design: .monospaced))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 3)
                                            .background(StudioTheme.accent)
                                            .clipShape(RoundedRectangle(cornerRadius: 3))
                                            .offset(x: 3, y: -3)
                                    }
                                }
                                Text(kind.rawValue)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(StudioTheme.textPrimary)
                                    .lineLimit(1)
                            }
                            .frame(width: 58)
                        }
                    }
                }
            }

            if let idx = vm.selectedEffectIndex, vm.effects.indices.contains(idx) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Длит.: \(String(format: "%.2fs", vm.effects[idx].duration))")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(StudioTheme.textSecondary)
                        Slider(
                            value: Binding(
                                get: { vm.effects[idx].duration },
                                set: { val in
                                    vm.effects[idx].duration = val
                                    vm.scheduleRebuild(immediate: false)
                                }
                            ),
                            in: 0.2...max(0.5, min(6.0, vm.totalDuration))
                        )
                        .tint(StudioTheme.accent)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Сила: \(Int(vm.effects[idx].intensity * 100))%")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(StudioTheme.textSecondary)
                        Slider(
                            value: Binding(
                                get: { vm.effects[idx].intensity },
                                set: { val in
                                    vm.effects[idx].intensity = val
                                    vm.scheduleRebuild(immediate: false)
                                }
                            ),
                            in: 0.15...1.0
                        )
                        .tint(StudioTheme.accent)
                    }

                    Button(action: { vm.deleteSelectedEffect() }) {
                        Image(systemName: "trash")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(StudioTheme.accent)
                            .padding(9)
                            .background(StudioTheme.accent.opacity(0.14))
                            .clipShape(Circle())
                    }
                }
            } else {
                Text("Нажми на любой 3D или FX-эффект, чтобы добавить его в текущую точку плейхеда")
                    .font(.system(size: 11))
                    .foregroundColor(StudioTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 5. Filters & Color Grading Panel

    private var filtersPanel: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FilterPreset.allCases) { preset in
                        let active = vm.filterPreset == preset
                        Button {
                            vm.pushUndo()
                            vm.filterPreset = preset
                            vm.scheduleRebuild(immediate: true)
                            vm.impact(.light)
                        } label: {
                            Text(preset.rawValue)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(active ? .white : StudioTheme.textSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(active ? StudioTheme.accent : StudioTheme.elevatedBg)
                                .clipShape(Capsule())
                        }
                    }

                    Button {
                        vm.pushUndo()
                        vm.filterPreset = .none
                        vm.colorAdjustments = ColorAdjustments()
                        vm.scheduleRebuild(immediate: true)
                    } label: {
                        Text("Сброс")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.7))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .overlay(Capsule().stroke(StudioTheme.hairline, lineWidth: 1))
                    }
                }
            }

            HStack(spacing: 12) {
                miniSlider(title: "Контраст", value: Binding(
                    get: { vm.colorAdjustments.contrast },
                    set: { vm.colorAdjustments.contrast = $0; vm.scheduleRebuild(immediate: false) }
                ), range: 0.6...1.6)

                miniSlider(title: "Насыщ.", value: Binding(
                    get: { vm.colorAdjustments.saturation },
                    set: { vm.colorAdjustments.saturation = $0; vm.scheduleRebuild(immediate: false) }
                ), range: 0.0...2.0)

                miniSlider(title: "Виньетка", value: Binding(
                    get: { vm.colorAdjustments.vignette },
                    set: { vm.colorAdjustments.vignette = $0; vm.scheduleRebuild(immediate: false) }
                ), range: 0.0...1.5)
            }

            HStack(spacing: 12) {
                miniSlider(title: "Яркость", value: Binding(
                    get: { vm.colorAdjustments.brightness },
                    set: { vm.colorAdjustments.brightness = $0; vm.scheduleRebuild(immediate: false) }
                ), range: -0.3...0.3)

                miniSlider(title: "Резкость", value: Binding(
                    get: { vm.colorAdjustments.sharpness },
                    set: { vm.colorAdjustments.sharpness = $0; vm.scheduleRebuild(immediate: false) }
                ), range: 0.0...1.2)
            }
        }
    }

    // MARK: - 6. Text Overlay Panel

    private var textPanel: some View {
        let palette = ["#FFFFFF", "#FF453A", "#FFD60A", "#30D158", "#64D2FF", "#BF5AF2"]
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button(action: { vm.addTextOverlay() }) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text("Текст")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(StudioTheme.accent)
                    .clipShape(Capsule())
                }

                if let idx = vm.selectedTextIndex, vm.textOverlays.indices.contains(idx) {
                    TextField("Введите текст…", text: Binding(
                        get: { vm.textOverlays[idx].text },
                        set: { val in
                            vm.textOverlays[idx].text = val
                            vm.scheduleRebuild(immediate: false)
                        }
                    ))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(StudioTheme.elevatedBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                    Button(action: { vm.deleteSelectedText() }) {
                        Image(systemName: "trash")
                            .font(.system(size: 13))
                            .foregroundColor(StudioTheme.accent)
                            .padding(8)
                            .background(StudioTheme.accent.opacity(0.14))
                            .clipShape(Circle())
                    }
                } else {
                    Text("Нажми «+ Текст» и перетаскивай его пальцем прямо по видео")
                        .font(.system(size: 11))
                        .foregroundColor(StudioTheme.textSecondary)
                }
            }

            if let idx = vm.selectedTextIndex, vm.textOverlays.indices.contains(idx) {
                HStack(spacing: 8) {
                    ForEach(TextOverlayStyle.allCases) { st in
                        let active = vm.textOverlays[idx].style == st
                        Button {
                            vm.textOverlays[idx].style = st
                            vm.scheduleRebuild(immediate: true)
                        } label: {
                            Text(st.rawValue)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(active ? .black : .white.opacity(0.75))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(active ? Color.white : StudioTheme.elevatedBg)
                                .clipShape(Capsule())
                        }
                    }

                    Spacer()

                    ForEach(palette, id: \.self) { hex in
                        let selected = vm.textOverlays[idx].textColorHex == hex
                        Circle()
                            .fill(Color(hex: hex))
                            .frame(width: 20, height: 20)
                            .overlay(Circle().stroke(Color.white, lineWidth: selected ? 2 : 0))
                            .onTapGesture {
                                vm.textOverlays[idx].textColorHex = hex
                                vm.scheduleRebuild(immediate: true)
                            }
                    }
                }

                HStack(spacing: 12) {
                    miniSlider(title: "Размер", value: Binding(
                        get: { vm.textOverlays[idx].fontSize },
                        set: { vm.textOverlays[idx].fontSize = $0; vm.scheduleRebuild(immediate: false) }
                    ), range: 24...96)

                    miniSlider(title: "Длит. (\(String(format: "%.1fs", vm.textOverlays[idx].duration)))", value: Binding(
                        get: { vm.textOverlays[idx].duration },
                        set: { vm.textOverlays[idx].duration = $0; vm.scheduleRebuild(immediate: false) }
                    ), range: 0.3...max(1.0, vm.totalDuration))
                }
            }
        }
    }

    // MARK: - 7. Canvas Aspect Ratio Panel

    private var canvasPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Формат кадра")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(StudioTheme.textSecondary)

            HStack(spacing: 10) {
                ForEach(AspectRatioPreset.allCases) { preset in
                    let active = vm.aspectRatio == preset
                    Button {
                        vm.pushUndo()
                        vm.aspectRatio = preset
                        vm.scheduleRebuild(immediate: true)
                        vm.impact(.light)
                    } label: {
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(active ? StudioTheme.accent : Color.white.opacity(0.4), lineWidth: 1.5)
                                .frame(
                                    width: preset == .landscape16x9 ? 34 : (preset == .square1x1 ? 24 : 18),
                                    height: preset == .landscape16x9 ? 20 : (preset == .square1x1 ? 24 : 30)
                                )
                            Text(preset.rawValue)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundColor(active ? .white : StudioTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(active ? StudioTheme.accent.opacity(0.18) : StudioTheme.elevatedBg)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(active ? StudioTheme.accent : StudioTheme.hairline, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }
        }
    }

    // MARK: - Reusable Subviews

    private func actionChip(title: String, symbol: String, isDestructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundColor(isDestructive ? StudioTheme.accent : .white)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(isDestructive ? StudioTheme.accent.opacity(0.14) : StudioTheme.elevatedBg)
            .clipShape(Capsule())
        }
    }

    private func miniSlider(title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(StudioTheme.textSecondary)
            Slider(value: value, in: range)
                .tint(StudioTheme.accent)
        }
    }

    private func emptyToolNotice(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(StudioTheme.textSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

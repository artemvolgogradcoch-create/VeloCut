import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct MainEditorView: View {
    @ObservedObject var vm: EditorViewModel

    @State private var pickedVideoItems: [PhotosPickerItem] = []
    @State private var isAudioPickerPresented: Bool = false

    var body: some View {
        ZStack(alignment: .top) {
            StudioTheme.canvasBg.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar

                if vm.clips.isEmpty {
                    emptyStudioView
                } else {
                    VideoStagePreviewView(vm: vm)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    TimelineView(vm: vm)

                    ToolPanelsView(vm: vm) {
                        isAudioPickerPresented = true
                    }

                    bottomToolDock
                }
            }

            // Floating In-App Live Island Pill (sits sleekly below iPhone 14 notch)
            if vm.liveTask.isActive {
                FloatingLiveIslandView(
                    status: vm.liveTask,
                    isExporting: vm.isExporting,
                    onCancel: { vm.cancelExport() }
                )
                .padding(.top, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(100)
            }
        }
        .onChange(of: pickedVideoItems) { newItems in
            guard !newItems.isEmpty else { return }
            vm.importVideos(from: newItems)
            pickedVideoItems = []
        }
        .fileImporter(
            isPresented: $isAudioPickerPresented,
            allowedContentTypes: [.audio, .mp3, .mpeg4Audio, .wav],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let first = urls.first {
                vm.importAudio(url: first)
            }
        }
        .sheet(isPresented: $vm.isExportSheetPresented) {
            ExportSheetView(vm: vm)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Top Studio Chrome

    private var topBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(StudioTheme.accent)
                    .frame(width: 8, height: 18)
                Text("VeloCut")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
            }

            Spacer()

            if !vm.clips.isEmpty {
                HStack(spacing: 4) {
                    Button(action: { vm.undo() }) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(vm.canUndo ? .white : .white.opacity(0.25))
                            .frame(width: 32, height: 32)
                    }
                    .disabled(!vm.canUndo)

                    Button(action: { vm.redo() }) {
                        Image(systemName: "arrow.uturn.forward")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(vm.canRedo ? .white : .white.opacity(0.25))
                            .frame(width: 32, height: 32)
                    }
                    .disabled(!vm.canRedo)
                }

                PhotosPicker(
                    selection: $pickedVideoItems,
                    maxSelectionCount: 10,
                    matching: .videos
                ) {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 32, height: 32)
                        .background(StudioTheme.elevatedBg)
                        .clipShape(Circle())
                }

                Button {
                    vm.exportFinishedSuccess = false
                    vm.exportErrorMessage = nil
                    vm.isExportSheetPresented = true
                } label: {
                    HStack(spacing: 5) {
                        Text(vm.exportSettings.resolution.rawValue)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(StudioTheme.accent)
                    .clipShape(Capsule())
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(StudioTheme.panelBg)
        .overlay(Rectangle().frame(height: 1).foregroundColor(StudioTheme.hairline), alignment: .bottom)
    }

    // MARK: - Empty State (Clean Studio Start Screen)

    private var emptyStudioView: some View {
        VStack(spacing: 24) {
            Spacer()

            VStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(StudioTheme.panelBg)
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(StudioTheme.hairline, lineWidth: 1)
                        )
                        .frame(width: 84, height: 84)

                    Image(systemName: "film.stack")
                        .font(.system(size: 34, weight: .medium))
                        .foregroundColor(StudioTheme.accent)
                }

                Text("Новый проект")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(.white)

                Text("3D-камера, эффекты, музыка, титры и экспорт 1080p/60fps — офлайн и без водяных знаков.")
                    .font(.system(size: 14))
                    .foregroundColor(StudioTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 36)
            }

            PhotosPicker(
                selection: $pickedVideoItems,
                maxSelectionCount: 10,
                matching: .videos
            ) {
                HStack(spacing: 10) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                    Text("Выбрать видео из Фото")
                        .font(.system(size: 16, weight: .bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 28)
                .padding(.vertical, 15)
                .background(StudioTheme.accent)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            // Minimal spec strip
            HStack(spacing: 16) {
                specBadge(icon: "cube.transparent", label: "3D FX")
                specBadge(icon: "waveform", label: "Своя музыка")
                specBadge(icon: "lock.iphone", label: "Фон + Островок")
            }
            .padding(.top, 6)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func specBadge(icon: String, label: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(StudioTheme.accent)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(StudioTheme.textSecondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(StudioTheme.panelBg)
        .overlay(Capsule().stroke(StudioTheme.hairline, lineWidth: 1))
        .clipShape(Capsule())
    }

    // MARK: - Bottom CapCut Tool Dock

    private var bottomToolDock: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(EditorToolTab.allCases) { tab in
                    let active = vm.selectedTab == tab
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            vm.selectedTab = tab
                        }
                        vm.impact(.light)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.symbol)
                                .font(.system(size: 17, weight: active ? .semibold : .regular))
                                .foregroundColor(active ? StudioTheme.accent : .white.opacity(0.75))
                            Text(tab.rawValue)
                                .font(.system(size: 10, weight: active ? .bold : .medium))
                                .foregroundColor(active ? .white : StudioTheme.textSecondary)
                        }
                        .frame(width: 60, height: 50)
                        .background(active ? Color.white.opacity(0.06) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(StudioTheme.canvasBg)
        .overlay(Rectangle().frame(height: 1).foregroundColor(StudioTheme.hairline), alignment: .top)
    }
}

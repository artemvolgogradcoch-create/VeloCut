import SwiftUI

struct ExportSheetView: View {
    @ObservedObject var vm: EditorViewModel
    @Environment(\.dismiss) private var dismiss

    private var percent: Int {
        Int((min(max(vm.liveTask.progress, 0.0), 1.0) * 100.0).rounded())
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                if vm.isExporting {
                    exportingView
                } else if vm.exportFinishedSuccess {
                    successView
                } else {
                    settingsView
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(StudioTheme.canvasBg.ignoresSafeArea())
            .navigationTitle("Экспорт видео")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(vm.isExporting ? "В островок" : "Закрыть") {
                        dismiss()
                    }
                    .foregroundColor(.white)
                }
            }
        }
    }

    private var settingsView: some View {
        VStack(spacing: 18) {
            // Quality Card
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Разрешение")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Picker("Разрешение", selection: $vm.exportSettings.resolution) {
                        ForEach(ExportResolution.allCases) { res in
                            Text(res.rawValue).tag(res)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }

                Divider().background(StudioTheme.hairline)

                HStack {
                    Text("Частота кадров")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Picker("FPS", selection: $vm.exportSettings.fps) {
                        Text("30 fps").tag(30)
                        Text("60 fps").tag(60)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }

                Divider().background(StudioTheme.hairline)

                HStack {
                    Text("Формат кадра")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Text(vm.aspectRatio.rawValue)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundColor(StudioTheme.textSecondary)
                }
            }
            .padding(16)
            .background(StudioTheme.panelBg)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(StudioTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 14))

            // Background Live Activity Info
            HStack(spacing: 12) {
                Image(systemName: "lock.iphone")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(StudioTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Работает в фоне + Островок")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                    Text("Можешь свернуть VeloCut — проценты и текущий этап будут обновляться на экране блокировки и в островке.")
                        .font(.system(size: 11))
                        .foregroundColor(StudioTheme.textSecondary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(StudioTheme.panelBg)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(StudioTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 14))

            if let err = vm.exportErrorMessage {
                Text(err)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Spacer()

            Button {
                vm.startExport()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .bold))
                    Text("Экспортировать без водяных знаков")
                        .font(.system(size: 15, weight: .bold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(StudioTheme.accent)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    private var exportingView: some View {
        VStack(spacing: 22) {
            Spacer()

            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.1), lineWidth: 10)
                    .frame(width: 150, height: 150)

                Circle()
                    .trim(from: 0, to: CGFloat(min(max(vm.liveTask.progress, 0.03), 1.0)))
                    .stroke(StudioTheme.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 150, height: 150)
                    .animation(.spring(response: 0.3, dampingFraction: 0.9), value: vm.liveTask.progress)

                VStack(spacing: 4) {
                    Text("\(percent)%")
                        .font(.system(size: 34, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                    Text(vm.exportSettings.resolution.rawValue)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(StudioTheme.textSecondary)
                }
            }

            VStack(spacing: 6) {
                Text(vm.liveTask.stageTitle)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                Text("Островок и экран блокировки обновляются автоматически")
                    .font(.system(size: 12))
                    .foregroundColor(StudioTheme.textSecondary)
                    .multilineTextAlignment(.center)
            }

            Spacer()

            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Text("Свернуть в островок")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(StudioTheme.elevatedBg)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Button {
                    vm.cancelExport()
                } label: {
                    Text("Отменить")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(StudioTheme.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(StudioTheme.accent.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    private var successView: some View {
        VStack(spacing: 18) {
            Spacer()

            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64))
                .foregroundColor(Color(red: 0.19, green: 0.82, blue: 0.35))

            Text("Готово! Сохранено в Фото")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.white)

            Text("Видео экспортировано в \(vm.exportSettings.resolution.rawValue) • \(vm.exportSettings.fps)fps без водяных знаков.")
                .font(.system(size: 13))
                .foregroundColor(StudioTheme.textSecondary)
                .multilineTextAlignment(.center)

            Spacer()

            Button {
                vm.exportFinishedSuccess = false
                dismiss()
            } label: {
                Text("Вернуться к монтажу")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(StudioTheme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }
    }
}

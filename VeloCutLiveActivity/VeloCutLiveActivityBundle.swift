import ActivityKit
import SwiftUI
import WidgetKit

@main
struct VeloCutLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        VeloCutExportLiveActivity()
    }
}

struct VeloCutExportLiveActivity: Widget {
    private let accent = Color(red: 1.0, green: 0.271, blue: 0.227) // Studio Vermilion #FF453A
    private let surface = Color(red: 0.06, green: 0.06, blue: 0.07)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ExportActivityAttributes.self) { context in
            // Lock Screen & Notification Banner (Primary experience on iPhone 14)
            let pct = Int((min(max(context.state.progress, 0.0), 1.0) * 100.0).rounded())

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(statusColor(for: context.state).opacity(0.18))
                            .frame(width: 34, height: 34)
                        Image(systemName: statusIcon(for: context.state))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(statusColor(for: context.state))
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(context.attributes.projectTitle)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)

                            Text(context.attributes.resolutionBadge)
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundColor(.white.opacity(0.75))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.white.opacity(0.10))
                                .clipShape(Capsule())
                        }

                        Text(context.state.stageTitle)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white.opacity(0.72))
                            .lineLimit(1)
                    }

                    Spacer()

                    Text("\(pct)%")
                        .font(.system(size: 20, weight: .bold, design: .monospaced))
                        .foregroundColor(statusColor(for: context.state))
                }

                // Precision linear progress bar
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.12))
                        Capsule()
                            .fill(statusColor(for: context.state))
                            .frame(width: max(6, geo.size.width * CGFloat(min(max(context.state.progress, 0.0), 1.0))))
                    }
                }
                .frame(height: 6)

                HStack {
                    Text(context.state.detailText)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundColor(.white.opacity(0.55))
                        .lineLimit(1)
                    Spacer()
                    Text(context.state.isFinished ? "Сохранено в Фото" : (context.state.isFailed ? "Ошибка" : "Работает в фоне"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                }
            }
            .padding(14)
            .activityBackgroundTint(surface)
            .activitySystemActionForegroundColor(.white)

        } dynamicIsland: { context in
            let pct = Int((min(max(context.state.progress, 0.0), 1.0) * 100.0).rounded())

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image(systemName: statusIcon(for: context.state))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(statusColor(for: context.state))
                        Text("VeloCut")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("\(pct)%")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundColor(statusColor(for: context.state))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(context.state.stageTitle)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white.opacity(0.9))
                                .lineLimit(1)
                            Spacer()
                            Text(context.attributes.resolutionBadge)
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundColor(.white.opacity(0.6))
                        }
                        ProgressView(value: min(max(context.state.progress, 0.0), 1.0))
                            .tint(statusColor(for: context.state))
                        Text(context.state.detailText)
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                    .padding(.top, 4)
                }
            } compactLeading: {
                Image(systemName: statusIcon(for: context.state))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(statusColor(for: context.state))
            } compactTrailing: {
                Text("\(pct)%")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(statusColor(for: context.state))
            } minimal: {
                Image(systemName: statusIcon(for: context.state))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(statusColor(for: context.state))
            }
            .keylineTint(accent)
        }
    }

    private func statusColor(for state: ExportActivityAttributes.ContentState) -> Color {
        if state.isFailed { return .orange }
        if state.isFinished { return Color(red: 0.19, green: 0.82, blue: 0.35) }
        return accent
    }

    private func statusIcon(for state: ExportActivityAttributes.ContentState) -> String {
        if state.isFailed { return "exclamationmark.triangle.fill" }
        if state.isFinished { return "checkmark.circle.fill" }
        return "film.stack.fill"
    }
}

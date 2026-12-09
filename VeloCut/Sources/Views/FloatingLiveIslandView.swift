import SwiftUI

struct FloatingLiveIslandView: View {
    let status: LiveTaskStatus
    let isExporting: Bool
    let onCancel: () -> Void
    @State private var isExpanded: Bool = false

    private var percent: Int {
        Int((min(max(status.progress, 0.0), 1.0) * 100.0).rounded())
    }

    private var tintColor: Color {
        if status.isFailed { return .orange }
        if status.isFinished { return Color(red: 0.19, green: 0.82, blue: 0.35) }
        return StudioTheme.accent
    }

    private var iconName: String {
        if status.isFailed { return "exclamationmark.triangle.fill" }
        if status.isFinished { return "checkmark.circle.fill" }
        return "film.stack.fill"
    }

    var body: some View {
        VStack(spacing: 0) {
            if isExpanded {
                expandedContent
            } else {
                compactContent
            }
        }
        .background(
            RoundedRectangle(cornerRadius: isExpanded ? 24 : 999, style: .continuous)
                .fill(Color.black.opacity(0.94))
                .overlay(
                    RoundedRectangle(cornerRadius: isExpanded ? 24 : 999, style: .continuous)
                        .stroke(Color.white.opacity(0.14), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.55), radius: 18, x: 0, y: 8)
        )
        .padding(.horizontal, isExpanded ? 14 : 28)
        .onTapGesture {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                isExpanded.toggle()
            }
        }
    }

    private var compactContent: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.14), lineWidth: 2.5)
                    .frame(width: 22, height: 22)
                Circle()
                    .trim(from: 0, to: CGFloat(min(max(status.progress, 0.04), 1.0)))
                    .stroke(tintColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 22, height: 22)
                Image(systemName: iconName)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(tintColor)
            }

            Text(status.stageTitle)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)

            Spacer(minLength: 4)

            Text("\(percent)%")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundColor(tintColor)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(tintColor.opacity(0.16))
                        .frame(width: 34, height: 34)
                    Image(systemName: iconName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(tintColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(status.stageTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(status.detailText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(StudioTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Text("\(percent)%")
                    .font(.system(size: 18, weight: .bold, design: .monospaced))
                    .foregroundColor(tintColor)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.12))
                    Capsule()
                        .fill(tintColor)
                        .frame(width: max(8, geo.size.width * CGFloat(min(max(status.progress, 0.0), 1.0))))
                }
            }
            .frame(height: 6)

            HStack {
                Label(isExporting ? "Активен на экране блокировки" : "Завершено", systemImage: "lock.iphone")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(StudioTheme.textSecondary)

                Spacer()

                if isExporting {
                    Button(action: onCancel) {
                        Text("Отмена")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(StudioTheme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(StudioTheme.accent.opacity(0.14))
                            .clipShape(Capsule())
                    }
                }
            }
        }
        .padding(14)
    }
}

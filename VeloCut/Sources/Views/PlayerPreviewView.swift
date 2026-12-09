import AVFoundation
import SwiftUI
import UIKit

final class PlayerHostUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        playerLayer.videoGravity = .resizeAspect
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

struct AVPlayerSurfaceView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerHostUIView {
        let view = PlayerHostUIView()
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ uiView: PlayerHostUIView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }
}

struct VideoStagePreviewView: View {
    @ObservedObject var vm: EditorViewModel

    var body: some View {
        GeometryReader { outer in
            let stageSize = fittedSize(in: outer.size, aspect: vm.aspectRatio.ratio)

            ZStack {
                Color.clear

                ZStack {
                    AVPlayerSurfaceView(player: vm.player)
                        .frame(width: stageSize.width, height: stageSize.height)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(StudioTheme.hairline, lineWidth: 1)
                        )

                    // Interactive position guide when editing a Text Overlay
                    if vm.selectedTab == .text, let idx = vm.selectedTextIndex, vm.textOverlays.indices.contains(idx) {
                        let overlay = vm.textOverlays[idx]
                        let posX = stageSize.width * CGFloat(overlay.normalizedX)
                        let posY = stageSize.height * CGFloat(overlay.normalizedY)

                        ZStack {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(StudioTheme.textTrack, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                                .background(StudioTheme.textTrack.opacity(0.08))
                                .frame(width: min(stageSize.width * 0.72, 200), height: 42)
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                                    .font(.system(size: 10, weight: .semibold))
                                Text("Перетащи текст")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundColor(StudioTheme.textTrack)
                        }
                        .position(x: posX, y: posY)
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    let nx = Double(value.location.x / max(1, stageSize.width))
                                    let ny = Double(value.location.y / max(1, stageSize.height))
                                    vm.updateSelectedTextPosition(normalizedX: nx, normalizedY: ny)
                                }
                        )
                    }
                }
                .frame(width: stageSize.width, height: stageSize.height)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func fittedSize(in container: CGSize, aspect: CGFloat) -> CGSize {
        let maxW = max(60, container.width - 24)
        let maxH = max(60, container.height - 12)
        if maxW / maxH > aspect {
            return CGSize(width: maxH * aspect, height: maxH)
        } else {
            return CGSize(width: maxW, height: maxW / aspect)
        }
    }
}

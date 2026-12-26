import SwiftUI
import AVFoundation
import UIKit

enum VSTheme {
    static let accent = Color(red: 0.369, green: 0.784, blue: 1.000)
    static let green = Color(red: 0.20, green: 0.84, blue: 0.60)
    static let amber = Color(red: 0.98, green: 0.78, blue: 0.28)
    static let pillText = Color(red: 0.018, green: 0.065, blue: 0.145)
    static let cardTop = Color(red: 0.045, green: 0.155, blue: 0.280)
    static let cardBottom = Color(red: 0.022, green: 0.082, blue: 0.170)
    static let subtitle = Color(red: 0.82, green: 0.94, blue: 1.00).opacity(0.88)
    static let border = Color(red: 0.55, green: 0.88, blue: 1.00).opacity(0.45)
}

final class LoopingPlayerUIView: UIView {
    private var queuePlayer: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var playerLayer: AVPlayerLayer?
    private var observers: [NSObjectProtocol] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.022, green: 0.082, blue: 0.170, alpha: 1.0)
        isUserInteractionEnabled = false
        clipsToBounds = true

        if let poster = UIImage(named: "bg_poster") {
            let iv = UIImageView(image: poster)
            iv.frame = bounds
            iv.contentMode = .scaleAspectFill
            iv.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(iv)
        }

        if let url = Bundle.main.url(forResource: "bg_loop", withExtension: "mp4") {
            let item = AVPlayerItem(url: url)
            let player = AVQueuePlayer(items: [])
            player.isMuted = true
            player.actionAtItemEnd = .none
            player.preventsDisplaySleepDuringVideoPlayback = false

            let playerLooper = AVPlayerLooper(player: player, templateItem: item)
            let pLayer = AVPlayerLayer(player: player)
            pLayer.frame = bounds
            pLayer.videoGravity = .resizeAspectFill
            layer.addSublayer(pLayer)

            self.queuePlayer = player
            self.looper = playerLooper
            self.playerLayer = pLayer
            player.play()

            let nc = NotificationCenter.default
            let fgObs = nc.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak player] _ in
                player?.play()
            }
            let actObs = nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak player] _ in
                player?.play()
            }
            observers = [fgObs, actObs]
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer?.frame = bounds
    }

    deinit {
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
        }
        queuePlayer?.pause()
        looper?.disableLooping()
    }
}

struct LoopingVideoLayer: UIViewRepresentable {
    func makeUIView(context: Context) -> LoopingPlayerUIView {
        LoopingPlayerUIView(frame: .zero)
    }

    func updateUIView(_ uiView: LoopingPlayerUIView, context: Context) {}
}

struct MotionPoolBackground: View {
    var dimOpacity: Double = 0.44

    var body: some View {
        ZStack {
            LoopingVideoLayer()
                .edgesIgnoringSafeArea(.all)

            LinearGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.02, green: 0.09, blue: 0.19).opacity(dimOpacity * 0.78),
                    Color(red: 0.02, green: 0.08, blue: 0.17).opacity(dimOpacity),
                    Color(red: 0.01, green: 0.06, blue: 0.14).opacity(dimOpacity * 1.18)
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
            .edgesIgnoringSafeArea(.all)
        }
    }
}

struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    BlurEffectView(style: .systemUltraThinMaterialDark)
                    LinearGradient(
                        gradient: Gradient(colors: [
                            VSTheme.cardTop.opacity(0.64),
                            VSTheme.cardBottom.opacity(0.74)
                        ]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(VSTheme.border, lineWidth: 1)
            )
            .shadow(color: VSTheme.accent.opacity(0.18), radius: 12, x: 0, y: 6)
    }
}

extension View {
    func vsGlassCard(cornerRadius: CGFloat = 18) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius))
    }
}

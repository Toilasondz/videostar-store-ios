import SwiftUI
import UIKit

struct SecretGestureHook: UIViewRepresentable {
    let onTrigger: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onTrigger: onTrigger)
    }

    func makeUIView(context: Context) -> HookUIView {
        let view = HookUIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.onAttachWindow = { window in
            context.coordinator.attach(to: window)
        }
        return view
    }

    func updateUIView(_ uiView: HookUIView, context: Context) {
        context.coordinator.onTrigger = onTrigger
    }

    final class HookUIView: UIView {
        var onAttachWindow: ((UIWindow) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window = self.window {
                onAttachWindow?(window)
            }
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onTrigger: () -> Void
        private weak var attachedWindow: UIWindow?
        private weak var recognizer: UITapGestureRecognizer?

        init(onTrigger: @escaping () -> Void) {
            self.onTrigger = onTrigger
        }

        func attach(to window: UIWindow) {
            if attachedWindow === window, recognizer != nil { return }
            if let old = recognizer, let oldWin = attachedWindow {
                oldWin.removeGestureRecognizer(old)
            }
            attachedWindow = window

            let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
            tap.numberOfTouchesRequired = 4
            tap.numberOfTapsRequired = 2
            tap.cancelsTouchesInView = false
            tap.delaysTouchesBegan = false
            tap.delaysTouchesEnded = false
            tap.delegate = self
            window.addGestureRecognizer(tap)
            recognizer = tap
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }

        @objc private func handleTap() {
            let haptic = UIImpactFeedbackGenerator(style: .medium)
            haptic.impactOccurred()
            onTrigger()
        }
    }
}

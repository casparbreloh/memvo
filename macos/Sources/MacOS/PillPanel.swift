import AppKit
import SwiftUI

@Observable
final class PillModel {
    var state: PillState = .recording
    var recorder: AudioRecorder?
    var onCancel: (() -> Void)?
    var onStop: (() -> Void)?
}

final class PillPanel {
    private var panel: NSPanel?
    let model = PillModel()

    func show(recorder: AudioRecorder) {
        model.recorder = recorder
        model.state = .recording
        ensurePanel()
        if panel?.isVisible == true {
            panel?.alphaValue = 1
        } else {
            panel?.alphaValue = 0
            panel?.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                self.panel?.animator().alphaValue = 1
            }
        }
    }

    func transition(to state: PillState) {
        model.state = state
    }

    func dismiss() {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            self.panel?.animator().alphaValue = 0
        } completionHandler: {
            guard self.panel?.alphaValue == 0 else { return }
            self.panel?.orderOut(nil)
            self.model.state = .recording
        }
    }

    private func ensurePanel() {
        guard panel == nil else { return }

        let hosting = NSHostingView(rootView: PillContent(model: model))

        let p = NSPanel(
            contentRect: .zero,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hidesOnDeactivate = false
        p.hasShadow = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = hosting

        positionPanel(p)
        panel = p
    }

    private func positionPanel(_ panel: NSPanel) {
        guard let screen = NSScreen.main else { return }
        let width: CGFloat = 500
        let height: CGFloat = 80
        let x = screen.frame.midX - width / 2
        let y = screen.frame.minY + 20
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }
}

private struct PillContent: View {
    var model: PillModel

    var body: some View {
        PillView(
            state: model.state,
            audioLevel: model.recorder?.currentLevel ?? 0,
            duration: model.recorder?.duration ?? 0,
            onCancel: model.onCancel,
            onStop: model.onStop
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

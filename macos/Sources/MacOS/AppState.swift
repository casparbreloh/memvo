import AppKit

@Observable
final class AppState {
    var isRecording = false
    private var isTranscribing = false

    private let recorder = AudioRecorder()
    private let pill = PillPanel()
    private let hotkey = HotkeyManager()
    private let paste = PasteService()
    private var dismissWork: DispatchWorkItem?

    init() {
        hotkey.onStart = { [weak self] in self?.startRecording() }
        hotkey.onStop = { [weak self] in self?.stopRecording() }
        hotkey.onCancel = { [weak self] in self?.cancelRecording() }
        hotkey.onLock = { [weak self] in self?.pill.transition(to: .locked) }

        pill.model.onCancel = { [weak self] in self?.cancelRecording() }
        pill.model.onStop = { [weak self] in self?.stopRecording() }
    }

    @discardableResult
    func startHotkey() -> Bool {
        hotkey.start()
    }

    func startRecording(locked: Bool = false) {
        guard !isRecording else { return }
        if isTranscribing {
            NSSound.beep()
            return
        }
        dismissWork?.cancel()
        isRecording = true
        recorder.startRecording()
        pill.show(recorder: recorder)
        if locked { pill.transition(to: .locked) }
    }

    func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        isTranscribing = true
        hotkey.resetLock()
        pill.transition(to: .processing("Transcribing..."))
        Task {
            do {
                let text = try await recorder.stopRecording()
                await MainActor.run {
                    self.isTranscribing = false
                    self.paste.paste(text)
                    self.pill.transition(to: .done)
                    self.scheduleDismiss(after: 1.5)
                }
            } catch {
                await MainActor.run {
                    self.isTranscribing = false
                    self.pill.transition(to: .error(error.localizedDescription))
                    self.scheduleDismiss(after: 5)
                }
            }
        }
    }

    func cancelRecording() {
        guard isRecording else { return }
        isRecording = false
        hotkey.resetLock()
        recorder.cancelRecording()
        pill.dismiss()
    }

    private func scheduleDismiss(after delay: TimeInterval) {
        let work = DispatchWorkItem { [weak self] in self?.pill.dismiss() }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
}

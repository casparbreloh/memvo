import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, @unchecked Sendable {
    private var statusItem: NSStatusItem!
    private let appState = AppState()
    private var recordMenuItem: NSMenuItem!
    private var permissionTimer: DispatchSourceTimer?
    private let homeWindow = HomeWindow()

    func applicationDidFinishLaunching(_: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateIcon()
        observeRecordingState()

        let menu = NSMenu()

        let homeMenuItem = NSMenuItem(
            title: "Home",
            action: #selector(openHome),
            keyEquivalent: ""
        )
        homeMenuItem.target = self
        menu.addItem(homeMenuItem)
        menu.addItem(.separator())

        recordMenuItem = NSMenuItem(
            title: "Start Transcription",
            action: #selector(toggleRecording),
            keyEquivalent: ""
        )
        recordMenuItem.target = self
        menu.addItem(recordMenuItem)

        menu.addItem(.separator())

        menu.addItem(NSMenuItem(
            title: "Quit memvo",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        ))

        statusItem.menu = menu

        ensurePermissions()
    }

    private func ensurePermissions() {
        if AXIsProcessTrusted() {
            appState.startHotkey()
            return
        }

        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)

        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 1, repeating: .seconds(1))
        timer.setEventHandler { [weak self] in
            guard AXIsProcessTrusted() else { return }
            self?.permissionTimer?.cancel()
            self?.permissionTimer = nil
            self?.appState.startHotkey()
        }
        permissionTimer = timer
        timer.resume()
    }

    @objc private func openHome() {
        homeWindow.open()
    }

    @objc private func toggleRecording() {
        if appState.isRecording {
            appState.stopRecording()
        } else {
            appState.startRecording(locked: true)
        }
    }

    private func observeRecordingState() {
        withObservationTracking {
            _ = appState.isRecording
        } onChange: { [weak self] in
            DispatchQueue.main.async {
                self?.updateIcon()
                self?.updateMenuItem()
                self?.observeRecordingState()
            }
        }
    }

    private func updateIcon() {
        guard let button = statusItem?.button else { return }
        let name = appState.isRecording ? "waveform.circle.fill" : "waveform.circle"
        button.image = NSImage(systemSymbolName: name, accessibilityDescription: "memvo")
        button.contentTintColor = appState.isRecording ? .orange : nil
    }

    private func updateMenuItem() {
        recordMenuItem?.title = appState.isRecording ? "Stop Transcription" : "Start Transcription"
    }
}

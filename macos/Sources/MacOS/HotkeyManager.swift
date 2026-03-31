import AppKit
import Carbon.HIToolbox

final class HotkeyManager {
    var onStart: (() -> Void)?
    var onStop: (() -> Void)?
    var onCancel: (() -> Void)?
    var onLock: (() -> Void)?

    private(set) var locked = false

    fileprivate var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var fnDown = false
    private var fnPressTime: TimeInterval = 0
    private let minHoldDuration: TimeInterval = 0.3

    @discardableResult
    func start() -> Bool {
        let mask: CGEventMask = (1 << CGEventType.flagsChanged.rawValue)
            | (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: hotkeyCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            return false
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source = runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        eventTap = nil
        runLoopSource = nil
    }

    func resetLock() {
        locked = false
    }

    deinit { stop() }

    fileprivate func handleFlags(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let fn = event.flags.contains(.maskSecondaryFn)

        if fn, !fnDown {
            fnDown = true
            if locked {
                locked = false
                DispatchQueue.main.async { self.onStop?() }
            } else {
                fnPressTime = ProcessInfo.processInfo.systemUptime
                DispatchQueue.main.async { self.onStart?() }
            }
            return nil
        } else if !fn, fnDown {
            fnDown = false
            if !locked {
                let held = ProcessInfo.processInfo.systemUptime - fnPressTime
                if held < minHoldDuration {
                    DispatchQueue.main.async { self.onCancel?() }
                } else {
                    DispatchQueue.main.async { self.onStop?() }
                }
            }
            return nil
        }

        return Unmanaged.passUnretained(event)
    }

    fileprivate func handleKeyDown(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)

        if keyCode == 179 { return nil }

        if keyCode == Int64(kVK_Escape), fnDown || locked {
            fnDown = false
            locked = false
            DispatchQueue.main.async { self.onCancel?() }
            return nil
        }

        if keyCode == Int64(kVK_Space), fnDown, !locked {
            locked = true
            DispatchQueue.main.async { self.onLock?() }
            return nil
        }

        return Unmanaged.passUnretained(event)
    }

    fileprivate func handleKeyUp(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)

        if keyCode == 179 { return nil }

        if keyCode == Int64(kVK_Escape) || keyCode == Int64(kVK_Space) {
            if fnDown || locked { return nil }
        }

        return Unmanaged.passUnretained(event)
    }
}

private func hotkeyCallback(
    proxy _: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let manager = Unmanaged<HotkeyManager>.fromOpaque(userInfo).takeUnretainedValue()

    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let tap = manager.eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
        return Unmanaged.passUnretained(event)
    }

    switch type {
    case .flagsChanged: return manager.handleFlags(event)
    case .keyDown: return manager.handleKeyDown(event)
    case .keyUp: return manager.handleKeyUp(event)
    default: return Unmanaged.passUnretained(event)
    }
}

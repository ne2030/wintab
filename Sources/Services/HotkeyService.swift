import AppKit
import Carbon

enum OverlayState {
    case idle
    case active
}

protocol HotkeyServiceDelegate: AnyObject {
    func hotkeyServiceDidActivate(_ service: HotkeyService)
    func hotkeyServiceDidCycleNext(_ service: HotkeyService)
    func hotkeyServiceDidDismiss(_ service: HotkeyService, selectedIndex: Int)
    func hotkeyServiceDidCancel(_ service: HotkeyService)
    func hotkeyServiceDidSelectIndex(_ service: HotkeyService, index: Int)
    func hotkeyServiceDidMoveSelection(_ service: HotkeyService, direction: HotkeyService.Direction)
    func hotkeyServiceDidRequestRename(_ service: HotkeyService)
}

final class HotkeyService {
    enum Direction {
        case left, right, up, down
    }

    weak var delegate: HotkeyServiceDelegate?

    private(set) var state: OverlayState = .idle
    private(set) var selectedIndex: Int = 0
    var windowCount: Int = 0

    private(set) var config: HotkeyConfig = .load()

    private var hotKeyRef: EventHotKeyRef?
    private var globalFlagsMonitor: Any?
    private var globalKeyMonitor: Any?
    private var globalKeyUpMonitor: Any?
    private var localFlagsMonitor: Any?
    private var localKeyMonitor: Any?
    private var localKeyUpMonitor: Any?
    private var configObserver: Any?
    private var repeatTimer: Timer?

    // Singleton for Carbon callback access
    static var shared: HotkeyService?

    init() {
        HotkeyService.shared = self
    }

    func start() {
        registerHotkey()
        setupEventMonitors()
        observeConfigChanges()
    }

    func stop() {
        unregisterHotkey()
        if let m = globalFlagsMonitor { NSEvent.removeMonitor(m) }
        if let m = globalKeyMonitor { NSEvent.removeMonitor(m) }
        if let m = globalKeyUpMonitor { NSEvent.removeMonitor(m) }
        if let m = localFlagsMonitor { NSEvent.removeMonitor(m) }
        if let m = localKeyMonitor { NSEvent.removeMonitor(m) }
        if let m = localKeyUpMonitor { NSEvent.removeMonitor(m) }
        if let o = configObserver { NotificationCenter.default.removeObserver(o) }
    }

    private func unregisterHotkey() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
    }

    private func observeConfigChanges() {
        configObserver = NotificationCenter.default.addObserver(
            forName: .hotkeyConfigChanged, object: nil, queue: .main
        ) { [weak self] _ in
            self?.reloadConfig()
        }
    }

    private func reloadConfig() {
        config = .load()
        unregisterHotkey()
        registerHotkey()
        print("[WinTab] Hotkey changed to \(config.displayName)")
    }

    // MARK: - Carbon Hotkey

    private func registerHotkey() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, _) -> OSStatus in
                guard let event = event else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    UInt32(kEventParamDirectObject),
                    UInt32(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr, hotKeyID.id == 1 else { return OSStatus(eventNotHandledErr) }
                DispatchQueue.main.async {
                    HotkeyService.shared?.handleHotkeyTriggered()
                }
                return noErr
            },
            1,
            &eventType,
            nil,
            nil
        )

        var hotkeyID = EventHotKeyID()
        hotkeyID.signature = OSType(0x574E_5442) // "WNTB"
        hotkeyID.id = 1

        RegisterEventHotKey(
            config.keyCode,
            config.modifierFlags,
            hotkeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    // MARK: - Event Monitors

    private func setupEventMonitors() {
        // Global monitors
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlagsChanged(event)
        }
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKeyDown(event)
        }
        globalKeyUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyUp) { [weak self] event in
            self?.handleKeyUp(event)
        }

        // Local monitors
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlagsChanged(event)
            return event
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let handled = self?.handleKeyDown(event) ?? false
            return handled ? nil : event
        }
        localKeyUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { [weak self] event in
            self?.handleKeyUp(event)
            return event
        }
    }

    // MARK: - Event Handlers

    private func handleHotkeyTriggered() {
        if state == .active {
            // Already active — cycle to next
            stopRepeatTimer()
            cycleNext()
            startHoldPolling()
            return
        }

        state = .active
        selectedIndex = 0
        delegate?.hotkeyServiceDidActivate(self)

        // Start polling for key hold using CGEventSource to detect
        // if the trigger key is physically still pressed.
        startHoldPolling()
    }

    private func handleKeyUp(_ event: NSEvent) {
        if event.keyCode == UInt16(config.keyCode) {
            stopRepeatTimer()
        }
    }

    private func cycleNext() {
        guard windowCount > 0 else { return }
        selectedIndex = (selectedIndex + 1) % windowCount
        delegate?.hotkeyServiceDidCycleNext(self)
    }

    /// Starts a repeat timer for key-hold cycling.
    /// Polls CGEventSource to check if the trigger key is physically held.
    /// If the key is released, the timer stops — cycling only resumes when
    /// the user presses the trigger key again (Carbon hotkey re-fires).
    private func startHoldPolling() {
        stopRepeatTimer()

        // Initial delay before repeat starts (like macOS ~0.35s key repeat delay)
        repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in
            guard let self = self, self.state == .active,
                  CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(self.config.keyCode)) else {
                self?.stopRepeatTimer()
                return
            }
            self.cycleNext()
            self.startRepeatTimer()
        }
    }

    private func startRepeatTimer() {
        stopRepeatTimer()
        repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
            guard let self = self, self.state == .active,
                  CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(self.config.keyCode)) else {
                self?.stopRepeatTimer()
                return
            }
            self.cycleNext()
        }
    }

    private func stopRepeatTimer() {
        repeatTimer?.invalidate()
        repeatTimer = nil
    }

    private func handleFlagsChanged(_ event: NSEvent) {
        guard state == .active else { return }

        // Check if the configured modifier key was released
        let requiredFlags = HotkeyConfig.nsModifierFlags(from: config.modifierFlags)
        if !event.modifierFlags.contains(requiredFlags) {
            stopRepeatTimer()
            let index = selectedIndex
            state = .idle
            delegate?.hotkeyServiceDidDismiss(self, selectedIndex: index)
        }
    }

    @discardableResult
    private func handleKeyDown(_ event: NSEvent) -> Bool {
        guard state == .active else { return false }

        switch event.keyCode {
        case UInt16(config.keyCode): // configured trigger key — cycle
            // Carbon hotkey handles the first press. If keyDown reaches here
            // (e.g. via local monitor when our panel has focus), just cycle.
            if !event.isARepeat {
                cycleNext()
            }
            return true

        case 53: // ESC — cancel
            stopRepeatTimer()
            state = .idle
            delegate?.hotkeyServiceDidCancel(self)
            return true

        case 15: // R key (keycode 15) — check for Cmd modifier
            if event.modifierFlags.contains(.command) {
                delegate?.hotkeyServiceDidRequestRename(self)
                return true
            }
            return false

        case 123: // left
            stopRepeatTimer()
            delegate?.hotkeyServiceDidMoveSelection(self, direction: .left)
            return true

        case 124: // right
            stopRepeatTimer()
            delegate?.hotkeyServiceDidMoveSelection(self, direction: .right)
            return true

        case 125: // down
            stopRepeatTimer()
            delegate?.hotkeyServiceDidMoveSelection(self, direction: .down)
            return true

        case 126: // up
            stopRepeatTimer()
            delegate?.hotkeyServiceDidMoveSelection(self, direction: .up)
            return true

        case 18...25: // 1-8
            let num = Int(event.keyCode) - 17
            if num >= 1 && num <= windowCount {
                selectedIndex = num - 1
                delegate?.hotkeyServiceDidSelectIndex(self, index: selectedIndex)
                return true
            }
            return false

        case 29: // 9
            if 9 <= windowCount {
                selectedIndex = 8
                delegate?.hotkeyServiceDidSelectIndex(self, index: 8)
                return true
            }
            return false

        default:
            return false
        }
    }

    // MARK: - Public API

    func updateSelectedIndex(_ index: Int) {
        selectedIndex = index
    }

    /// Reset state to idle (e.g. when overlay is dismissed by mouse click
    /// while the modifier key is still held).
    func resetState() {
        stopRepeatTimer()
        state = .idle
    }
}

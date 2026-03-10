import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem {
                    Label("General", systemImage: "gear")
                }

            PermissionGuideView()
                .tabItem {
                    Label("Permissions", systemImage: "lock.shield")
                }
        }
        .frame(width: 450, height: 300)
    }
}

struct GeneralSettingsView: View {
    @State private var isRecording = false
    @State private var currentConfig = HotkeyConfig.load()
    @State private var pendingDisplayName: String?

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Hotkey")
                    Spacer()
                    HotkeyRecorderButton(
                        displayName: pendingDisplayName ?? currentConfig.displayName,
                        isRecording: $isRecording,
                        onRecord: { keyCode, modifiers in
                            let display = HotkeyConfig.formatDisplayName(keyCode: keyCode, modifiers: modifiers)
                            let carbonMods = HotkeyConfig.carbonModifiers(from: modifiers)
                            let config = HotkeyConfig(
                                keyCode: UInt32(keyCode),
                                modifierFlags: carbonMods,
                                displayName: display
                            )
                            config.save()
                            currentConfig = config
                            pendingDisplayName = nil
                            // Notify HotkeyService to re-register
                            NotificationCenter.default.post(name: .hotkeyConfigChanged, object: nil)
                        }
                    )

                    if currentConfig != .default {
                        Button("Reset") {
                            HotkeyConfig.default.save()
                            currentConfig = .default
                            pendingDisplayName = nil
                            NotificationCenter.default.post(name: .hotkeyConfigChanged, object: nil)
                        }
                        .controlSize(.small)
                    }
                }

                Text("Press the button above, then type your desired shortcut.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text("A modifier key (⌥, ⌃, ⌘) plus a regular key is required.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Shortcut")
            }

            Section {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")
            } header: {
                Text("About")
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

struct HotkeyRecorderButton: View {
    let displayName: String
    @Binding var isRecording: Bool
    let onRecord: (UInt16, NSEvent.ModifierFlags) -> Void

    var body: some View {
        Button {
            isRecording.toggle()
        } label: {
            Text(isRecording ? "Type shortcut…" : displayName)
                .frame(minWidth: 100)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
        }
        .buttonStyle(.bordered)
        .overlay(
            isRecording
                ? RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 2)
                : nil
        )
        .background(isRecording ? KeyRecorderRepresentable(onRecord: { keyCode, modifiers in
            isRecording = false
            onRecord(keyCode, modifiers)
        }, onCancel: {
            isRecording = false
        }) : nil)
    }
}

/// NSView-based key event capture (SwiftUI can't capture global key events in Settings)
struct KeyRecorderRepresentable: NSViewRepresentable {
    let onRecord: (UInt16, NSEvent.ModifierFlags) -> Void
    let onCancel: () -> Void

    func makeNSView(context: Context) -> KeyRecorderView {
        let view = KeyRecorderView()
        view.onRecord = onRecord
        view.onCancel = onCancel
        // Become first responder after a short delay to ensure the view is in the window
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            view.window?.makeFirstResponder(view)
        }
        return view
    }

    func updateNSView(_ nsView: KeyRecorderView, context: Context) {}
}

class KeyRecorderView: NSView {
    var onRecord: ((UInt16, NSEvent.ModifierFlags) -> Void)?
    var onCancel: (() -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        // ESC cancels recording
        if event.keyCode == 53 {
            onCancel?()
            return
        }

        // Must have at least one modifier (not just shift)
        let requiredModifiers: NSEvent.ModifierFlags = [.control, .option, .command]
        let hasModifier = !event.modifierFlags.intersection(requiredModifiers).isEmpty
        guard hasModifier else {
            NSSound.beep()
            return
        }

        // Strip device-independent flags only
        let cleanFlags = event.modifierFlags.intersection([.control, .option, .shift, .command])
        onRecord?(event.keyCode, cleanFlags)
    }
}

extension Notification.Name {
    static let hotkeyConfigChanged = Notification.Name("com.wintab.hotkeyConfigChanged")
}

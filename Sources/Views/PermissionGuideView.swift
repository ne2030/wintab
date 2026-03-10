import AppKit
import SwiftUI

struct PermissionGuideView: View {
    @State private var accessibilityGranted = false
    @State private var screenRecordingGranted = false
    @State private var pollingTimer: Timer?

    var body: some View {
        VStack(spacing: 20) {
            Text("WinTab Permissions")
                .font(.title2)
                .fontWeight(.semibold)

            Text("WinTab needs these permissions to work:")
                .foregroundStyle(.secondary)

            VStack(spacing: 12) {
                PermissionRow(
                    title: "Accessibility",
                    description: "Required to detect windows and switch focus",
                    isGranted: accessibilityGranted,
                    action: { PermissionService.shared.openAccessibilitySettings() }
                )

                PermissionRow(
                    title: "Screen Recording",
                    description: "Required to capture window thumbnails",
                    isGranted: screenRecordingGranted,
                    action: {
                        PermissionService.shared.openScreenRecordingSettings()
                    }
                )
            }
            .padding()
        }
        .padding(30)
        .frame(width: 400)
        .onAppear {
            checkPermissions()
            // Request screen recording once on appear to register app in TCC list
            if !screenRecordingGranted {
                PermissionService.shared.requestScreenRecording()
            }
            startPollingIfNeeded()
        }
        .onDisappear {
            pollingTimer?.invalidate()
            pollingTimer = nil
        }
    }

    private func startPollingIfNeeded() {
        guard !accessibilityGranted || !screenRecordingGranted else { return }
        pollingTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { _ in
            checkPermissions()
            if accessibilityGranted && screenRecordingGranted {
                pollingTimer?.invalidate()
                pollingTimer = nil
            }
        }
    }

    private func checkPermissions() {
        let ax = AXIsProcessTrusted()
        let sr = CGPreflightScreenCaptureAccess()
        if ax != accessibilityGranted || sr != screenRecordingGranted {
            print("[WinTab] Permissions updated: Accessibility=\(ax), ScreenRecording=\(sr)")
        }
        accessibilityGranted = ax
        screenRecordingGranted = sr
    }
}

struct PermissionRow: View {
    let title: String
    let description: String
    let isGranted: Bool
    let action: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: isGranted ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(isGranted ? .green : .red)
                    Text(title)
                        .fontWeight(.medium)
                }
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !isGranted {
                Button("Open Settings") {
                    action()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(.vertical, 4)
    }
}

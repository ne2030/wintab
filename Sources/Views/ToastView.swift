import SwiftUI

struct ToastView: View {
    var body: some View {
        Text("No other windows")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(
                VisualEffectBackground()
                    .cornerRadius(10)
            )
    }
}

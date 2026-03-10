import SwiftUI

struct OverlayView: View {
    @ObservedObject var viewModel: OverlayViewModel

    var body: some View {
        // Window visibility is controlled by orderOut/orderFrontRegardless,
        // NOT by conditionally rendering content. Removing content while the
        // window is still in a display cycle causes constraint crashes.
        ZStack {
            VisualEffectBackground()
                .cornerRadius(16)

            VStack(spacing: 16) {
                if let appName = viewModel.currentAppName {
                    Text(appName)
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 16)
                }

                let columns = viewModel.windows.count >= 5
                    ? Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)
                    : Array(repeating: GridItem(.flexible(), spacing: 12), count: 2)

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(Array(viewModel.windows.enumerated()), id: \.element.id) { index, window in
                        WindowCardView(
                            window: window,
                            index: index,
                            isSelected: index == viewModel.selectedIndex,
                            onSelect: { viewModel.selectAndDismiss(at: index) },
                            onHover: { idx in viewModel.selectedIndex = idx }
                        )
                    }
                }
                .padding(.horizontal, 20)

                // Inline rename field
                if viewModel.isRenaming {
                    HStack {
                        Text("Rename:")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                        TextField("Window name", text: $viewModel.renameText, onCommit: {
                            viewModel.commitRename()
                        })
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 200)
                    }
                    .padding(.horizontal, 20)
                }

                Spacer().frame(height: 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

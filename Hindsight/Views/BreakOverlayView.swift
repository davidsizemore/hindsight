import SwiftUI
import AppKit

/// Fills an entire display during a break and blocks every window behind it,
/// with the break card centered on top (primary screen only).
struct BreakOverlayView: View {
    @EnvironmentObject private var appState: AppState
    let showsCard: Bool

    var body: some View {
        ZStack {
            backdrop
            if showsCard {
                BreakModalView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }

    @ViewBuilder
    private var backdrop: some View {
        if appState.useTerminalStyle {
            Color.black
        } else {
            // Live frosted-glass blur of whatever is behind the window. The
            // window server composites this on the GPU, so it's essentially free.
            VisualEffectBackdrop()
        }
    }
}

/// A behind-window blur (frosted glass) that fills its container.
struct VisualEffectBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .fullScreenUI
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

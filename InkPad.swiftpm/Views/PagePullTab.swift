import SwiftUI

/// The little tab under the page: drag it up to add a sheet above the page
/// you are writing on, or tap it. It stays out of the way of the ink.
struct AddPagePullTab: View {
    let add: () -> Void

    @State private var drag: CGFloat = 0
    /// How far the tab must be pulled before it adds a page.
    private static let threshold: CGFloat = 34

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "chevron.up")
                .font(.caption2.weight(.bold))
                .rotationEffect(.degrees(drag < -6 ? 180 : 0))
            Text(tr("Add Page"))
                .font(.caption2.weight(.medium))
        }
        .foregroundStyle(drag < -Self.threshold ? Color.inkAccent : Color.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.secondary.opacity(0.25), lineWidth: 0.8))
        .offset(y: drag * 0.35)
        .opacity(0.75 + min(abs(drag) / 120, 0.25))
        .contentShape(Capsule())
        .onTapGesture { add() }
        .gesture(
            DragGesture(minimumDistance: 6)
                .onChanged { value in drag = min(value.translation.height, 0) }
                .onEnded { value in
                    let pulled = min(value.translation.height, 0)
                    withAnimation(.snappy(duration: 0.25)) { drag = 0 }
                    if pulled < -Self.threshold { add() }
                }
        )
        .accessibilityLabel(tr("Add Page"))
        .accessibilityHint(tr("Pull the tab up, or tap it, to add a page above this one."))
    }
}

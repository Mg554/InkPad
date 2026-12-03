import SwiftUI

/// How the Quick Note window appears and disappears. Saved with the other
/// floating-note settings, so the chosen feel survives a restart.
enum QuickNoteMotion: String, CaseIterable, Identifiable {
    case snappy, glide, pop, lift

    var id: Self { self }

    var label: String {
        switch self {
        case .snappy: "Snappy"
        case .glide: "Glide"
        case .pop: "Pop"
        case .lift: "Lift"
        }
    }

    var animation: Animation {
        switch self {
        case .snappy: .spring(response: 0.34, dampingFraction: 0.88)
        case .glide: .easeInOut(duration: 0.46)
        case .pop: .spring(response: 0.42, dampingFraction: 0.62)
        case .lift: .spring(response: 0.5, dampingFraction: 0.88)
        }
    }

    var transition: AnyTransition {
        switch self {
        case .snappy: .scale(scale: 0.96).combined(with: .opacity)
        case .glide: .move(edge: .bottom).combined(with: .opacity)
        case .pop: .scale(scale: 0.82).combined(with: .opacity)
        case .lift: .move(edge: .bottom).combined(with: .scale(scale: 0.94)).combined(with: .opacity)
        }
    }
}

/// Shared state for the in-app floating Quick Note. The note stays on screen
/// while the owner moves between notes, and its draft survives a close.
@MainActor
final class FloatingQuickNoteCenter: ObservableObject {
    static let shared = FloatingQuickNoteCenter()

    @Published var isShown = false
    @Published var motion: QuickNoteMotion = QuickNoteMotion(
        rawValue: UserDefaults.standard.string(forKey: "floatingQuickNoteMotion") ?? ""
    ) ?? .snappy {
        didSet { UserDefaults.standard.set(motion.rawValue, forKey: "floatingQuickNoteMotion") }
    }
    /// The panel's size in points, changed by its bottom-right grip.
    @Published var panelWidth: Double = UserDefaults.standard.object(forKey: "floatingQuickNoteWidth") as? Double ?? 360 {
        didSet { UserDefaults.standard.set(panelWidth, forKey: "floatingQuickNoteWidth") }
    }
    @Published var panelHeight: Double = UserDefaults.standard.object(forKey: "floatingQuickNoteHeight") as? Double ?? 320 {
        didSet { UserDefaults.standard.set(panelHeight, forKey: "floatingQuickNoteHeight") }
    }
    @Published var opacity: Double = UserDefaults.standard.object(forKey: "floatingQuickNoteOpacity") as? Double ?? 0.96 {
        didSet { UserDefaults.standard.set(opacity, forKey: "floatingQuickNoteOpacity") }
    }
    @Published var draft: String = UserDefaults.standard.string(forKey: "floatingQuickNoteDraft") ?? "" {
        didSet { UserDefaults.standard.set(draft, forKey: "floatingQuickNoteDraft") }
    }

    func toggle() {
        withAnimation(.snappy) { isShown.toggle() }
    }
}

/// A small draggable button that opens the Quick Note. It lives on the left
/// so it never covers the Command Anywhere button on the right.
struct FloatingQuickNoteButton: View {
    @ObservedObject private var center = FloatingQuickNoteCenter.shared

    var body: some View {
        FloatingPlacement(key: "quickNoteButton.library", x: 0.06, y: 0.82) {
            Image(systemName: center.isShown ? "note.text.badge.plus" : "note.text")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color.inkAccent.gradient, in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.5), lineWidth: 1))
                .shadow(color: Color.inkAccent.opacity(0.45), radius: 9)
                .opacity(0.9)
                .contentShape(Circle())
                .onTapGesture { center.toggle() }
                .accessibilityLabel(tr("Floating Quick Note"))
                .accessibilityHint(tr("Write a thought without leaving the library"))
                .accessibilityAddTraits(.isButton)
        }
    }
}

/// The panel itself. Everything is saved locally: words go to the daily
/// note through the same path as Quick Capture, and nothing leaves the iPad.
struct FloatingQuickNotePanel: View {
    @EnvironmentObject private var store: LibraryStore
    @ObservedObject private var center = FloatingQuickNoteCenter.shared

    @State private var message = ""
    @State private var drag: CGSize = .zero
    @State private var placed: CGSize = .zero
    /// Set while the corner grip is being dragged, so the window does not
    /// slide at the same time as it grows.
    @State private var isResizing = false
    @State private var resizeStart: CGSize?
    @State private var placeStart: CGSize = .zero

    var body: some View {
        GeometryReader { geometry in
            panel(in: geometry.size)
                .frame(width: panelSize(in: geometry.size).width, height: panelSize(in: geometry.size).height, alignment: .top)
                .position(notePosition(in: geometry))
        }
        .opacity(center.opacity)
    }

    /// The panel's size, kept inside the space it lives in.
    private func panelSize(in space: CGSize) -> CGSize {
        CGSize(
            width: min(max(center.panelWidth, 250), max(space.width - 24, 250)),
            height: min(max(center.panelHeight, 200), max(space.height - 60, 200))
        )
    }

    private func notePosition(in geometry: GeometryProxy) -> CGPoint {
        let width = max(geometry.size.width, 1)
        let height = max(geometry.size.height, 1)
        let x = min(max(width * 0.5 + drag.width, 190), width - 190)
        let y = min(max(height * 0.42 + drag.height, 150), height - 210)
        return CGPoint(x: x, y: y)
    }

    private func panel(in space: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            header
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 4, coordinateSpace: .local)
                        .onChanged { value in
                            guard !isResizing else { return }
                            drag = CGSize(
                                width: placed.width + value.translation.width,
                                height: placed.height + value.translation.height
                            )
                        }
                        .onEnded { value in
                            guard !isResizing else { return }
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) {
                                placed = CGSize(
                                    width: placed.width + value.translation.width,
                                    height: placed.height + value.translation.height
                                )
                                drag = placed
                            }
                        }
                )
            TextEditor(text: $center.draft)
                .frame(minHeight: 80, maxHeight: .infinity)
                .scrollContentBackground(.hidden)
                .background(Color(uiColor: .secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            if !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Color.inkAccent)
            }
            motionRow
            opacityRow
            actions
            resizeGrip
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.inkAccent.opacity(0.35), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.2), radius: 18, y: 8)
    }

    private var header: some View {
        HStack(spacing: 8) {
            // The bar is the grab handle: dragging here moves the note, so a
            // slider or the text inside never moves the window by accident.
            Image(systemName: "line.3.horizontal")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
                .accessibilityLabel(tr("Move"))
            Label(tr("Quick Note"), systemImage: "note.text")
                .font(.headline)
                .foregroundStyle(Color.inkAccent)
            Spacer()
            Button {
                center.toggle()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Close"))
        }
    }

    /// The grip in the bottom-right corner. It resizes one-to-one with the
    /// finger and keeps the top-left of the note where it was, so the panel
    /// grows away from the hand that is holding it.
    private var resizeGrip: some View {
        HStack {
            Spacer()
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.inkAccent)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .highPriorityGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if resizeStart == nil {
                                resizeStart = CGSize(width: center.panelWidth, height: center.panelHeight)
                                placeStart = placed
                            }
                            guard let start = resizeStart else { return }
                            isResizing = true
                            let width = min(max(start.width + value.translation.width, 250), 900)
                            let height = min(max(start.height + value.translation.height, 200), 900)
                            withAnimation(.interactiveSpring(response: 0.22, dampingFraction: 0.9, blendDuration: 0.1)) {
                                center.panelWidth = Double(width)
                                center.panelHeight = Double(height)
                            }
                            // The note is placed by its centre: shift it by
                            // half the growth so the corner it grows from
                            // stays put.
                            let dx = (width - start.width) / 2
                            let dy = (height - start.height) / 2
                            placed = CGSize(width: placeStart.width + dx, height: placeStart.height + dy)
                            drag = placed
                        }
                        .onEnded { _ in
                            resizeStart = nil
                            isResizing = false
                        }
                )
                .accessibilityLabel(tr("Resize"))
                .accessibilityHint(tr("Drag to make the quick note wider or taller."))
        }
    }

    private var motionRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("Window Motion")).font(.caption).foregroundStyle(.secondary)
            Picker(tr("Window Motion"), selection: Binding(
                get: { center.motion },
                set: { center.motion = $0 }
            )) {
                ForEach(QuickNoteMotion.allCases) { item in
                    Text(tr(item.label)).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    private var opacityRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "eye")
                .font(.caption)
                .foregroundStyle(.secondary)
            Slider(value: $center.opacity, in: 0.55...1)
                .tint(Color.inkAccent)
        }
    }

    private var actions: some View {
        HStack {
            Button(tr("Clear")) {
                center.draft = ""
                message = ""
            }
            .buttonStyle(.borderless)
            Spacer()
            Button {
                save()
            } label: {
                Label(tr("Save to Today"), systemImage: "square.and.arrow.down")
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.inkAccent)
            .disabled(center.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func save() {
        let words = center.draft
        guard !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let note = QuickCapture.dailyNote(in: store) ?? store.createTextNote(titled: "Daily Note", in: nil)
        guard let id = note?.id else { return }
        if QuickCapture.append(words, to: id, store: store) {
            center.draft = ""
            message = tr("Added to Today's Note.")
        } else {
            message = tr("Nothing was added.")
        }
    }
}

/// Adds the floating note to the library without lengthening LibraryView's
/// modifier chain (Swift Playgrounds type-checks long chains slowly).
struct FloatingQuickNoteLayer: ViewModifier {
    @EnvironmentObject private var store: LibraryStore
    @ObservedObject private var center = FloatingQuickNoteCenter.shared

    func body(content: Content) -> some View {
        content
            .overlay { FloatingQuickNoteButton() }
            .overlay {
                if center.isShown {
                    FloatingQuickNotePanel()
                        .environmentObject(store)
                        .transition(center.motion.transition)
                }
            }
            .animation(center.motion.animation, value: center.isShown)
    }
}

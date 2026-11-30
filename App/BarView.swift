import AppKit
import SwiftUI
import Combine

/// What decides whether the bar is showing, and what it says.
final class BarState: ObservableObject {
    /// The pointer is over the top strip of the window.
    @Published var hovering = false
    /// Shown briefly after switching notes.
    @Published var flashing = false
    /// AutoPaste is on. The bar stays visible for as long as it is.
    @Published var autoPasteOn = false
    /// A short confirmation that replaces the counts for a moment.
    @Published var message: String?
    /// The counts for the selected text, while there is a selection.
    @Published var selection: TextStats?
    /// Keeps the bar up regardless (used when capturing the window).
    @Published var forcedVisible = false

    private var flashEnd: DispatchWorkItem?
    private var messageEnd: DispatchWorkItem?

    var isVisible: Bool {
        hovering || flashing || autoPasteOn || message != nil || forcedVisible
    }

    func flash(for seconds: TimeInterval = 1.1) {
        flashEnd?.cancel()
        flashing = true
        let end = DispatchWorkItem { [weak self] in self?.flashing = false }
        flashEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: end)
    }

    func show(_ text: String, for seconds: TimeInterval = 2.4) {
        messageEnd?.cancel()
        message = text
        let end = DispatchWorkItem { [weak self] in self?.message = nil }
        messageEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: end)
    }
}

struct BarActions {
    var toggleAutoPaste: () -> Void
    var openSettings: () -> Void
}

/// The bar itself: counts on the left, the AutoPaste and Settings buttons on
/// the right, all on glass. Empty stretches of it drag the window.
struct BarContent: View {
    @ObservedObject var model: NotesModel
    @ObservedObject var state: BarState
    let actions: BarActions

    private var label: String {
        BarLabel.text(
            index: model.currentIndex,
            count: model.notes.count,
            stats: model.stats,
            isBlank: model.current.isBlank,
            selection: state.selection,
            message: state.message
        )
    }

    var body: some View {
        ZStack {
            WindowDragArea()
            HStack(spacing: 8) {
                Text(label)
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .glassEffect(.regular, in: .capsule)
                    .allowsHitTesting(false)
                Spacer(minLength: 8)
                autoPasteButton
                Button(action: actions.openSettings) {
                    Image(systemName: "slider.horizontal.3")
                        .frame(width: 16, height: 16)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .help("Settings")
            }
            .padding(.horizontal, 10)
        }
        .frame(height: BarZoneView.height)
        .opacity(state.isVisible ? 1 : 0)
        .animation(.easeOut(duration: 0.16), value: state.isVisible)
    }

    @ViewBuilder
    private var autoPasteButton: some View {
        if state.autoPasteOn {
            Button(action: actions.toggleAutoPaste) {
                Image(systemName: "doc.on.clipboard.fill")
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.glassProminent)
            .tint(.green)
            .buttonBorderShape(.circle)
            .help("AutoPaste is on: everything you copy is added to this note. Click or press Esc to stop.")
        } else {
            Button(action: actions.toggleAutoPaste) {
                Image(systemName: "doc.on.clipboard")
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .help("AutoPaste: add everything you copy to this note")
        }
    }
}

/// Sits under the bar's controls and drags the window when pressed.
struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    func makeNSView(context: Context) -> DragView { DragView() }

    func updateNSView(_ nsView: DragView, context: Context) {}
}

/// A hosting view whose buttons work on the first click even when the
/// window does not yet have the keyboard.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The top strip of the window. It watches the pointer to reveal the bar,
/// and holds the bar's SwiftUI content.
final class BarZoneView: NSView {
    static let height: CGFloat = 46

    /// Where scrolling and swiping over the strip is sent, so the top of
    /// the window scrolls the note and switches notes like the rest of it.
    weak var scrollTarget: NSView?

    private let state: BarState
    private var trackingArea: NSTrackingArea?

    init(state: BarState, content: BarContent) {
        self.state = state
        super.init(frame: NSRect(x: 0, y: 0, width: 320, height: Self.height))
        let hosting = FirstMouseHostingView(rootView: content)
        hosting.sizingOptions = []
        hosting.frame = bounds
        hosting.autoresizingMask = [.width, .height]
        addSubview(hosting)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    // The strip is chrome, not text: the pointer over it is the arrow.

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.arrow.set()
    }

    override func mouseMoved(with event: NSEvent) {
        NSCursor.arrow.set()
    }

    override func scrollWheel(with event: NSEvent) {
        if let scrollTarget {
            scrollTarget.scrollWheel(with: event)
        } else {
            super.scrollWheel(with: event)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        state.hovering = true
        NSCursor.arrow.set()
    }

    override func mouseExited(with event: NSEvent) {
        state.hovering = false
    }

    /// Showing and hiding the window does not send enter and exit events,
    /// so the hover state is read from where the pointer actually is.
    func syncHover() {
        guard let window, window.isVisible else {
            state.hovering = false
            return
        }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        state.hovering = bounds.contains(point)
    }
}

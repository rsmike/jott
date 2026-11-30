import AppKit

/// The one window: a floating panel that takes the keyboard without making
/// Jott the active app, so hiding it hands focus straight back to whatever
/// was in front.
final class NotePanel: NSPanel {
    /// Set when the window is only being drawn for a capture. A panel of
    /// this kind takes the keyboard as soon as it is its app's key window,
    /// even while another app is active, and merely ordering it front is
    /// enough to make it that. Refusing key status is the only way to show
    /// it without stealing the keystrokes of whoever is typing elsewhere.
    var refusesKey = false

    override var canBecomeKey: Bool { !refusesKey }
    override var canBecomeMain: Bool { false }

    /// Jott has no visible menu bar, and a panel that is key while its app
    /// is not active cannot count on the main menu being asked about a
    /// shortcut. Asking it here makes every menu shortcut work regardless.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) { return true }
        return NSApp.mainMenu?.performKeyEquivalent(with: event) ?? false
    }
}

/// The paper behind the text: a grid, dots or ruled lines in the theme's
/// grid colour. It is a still view under the scrolling text, redrawn with
/// the scroll offset so the pattern travels with the text.
final class PaperView: NSView {
    var style: PaperStyle = .none {
        didSet { if style != oldValue { needsDisplay = true } }
    }

    var color: NSColor = .clear {
        didSet { needsDisplay = true }
    }

    /// How far the note is scrolled.
    var phase: CGFloat = 0 {
        didSet { if phase != oldValue { needsDisplay = true } }
    }

    /// Where the first line of text starts, how tall lines are, and how far
    /// below a line's top its ruled line is drawn (just under the baseline).
    var rowOrigin: CGFloat = 0
    var rowHeight: CGFloat = 24
    var ruleOffset: CGFloat = 20

    static let smallPitch: CGFloat = 12
    static let largePitch: CGFloat = 24

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard style != .none, color.alphaComponent > 0 else { return }
        color.setFill()
        switch style {
        case .none:
            break
        case .smallGrid:
            drawColumns(pitch: Self.smallPitch, in: dirtyRect)
            drawRows(pitch: Self.smallPitch, offset: 0, in: dirtyRect)
        case .largeGrid:
            drawColumns(pitch: Self.largePitch, in: dirtyRect)
            drawRows(pitch: Self.largePitch, offset: 0, in: dirtyRect)
        case .lines:
            drawRows(pitch: rowHeight, offset: rowOrigin + ruleOffset, in: dirtyRect)
        case .dots:
            drawDots(pitch: Self.smallPitch, in: dirtyRect)
        }
    }

    private var pixel: CGFloat { 1 / (window?.backingScaleFactor ?? 2) }

    private func snapped(_ value: CGFloat) -> CGFloat {
        (value / pixel).rounded() * pixel
    }

    private func drawColumns(pitch: CGFloat, in dirtyRect: NSRect) {
        var x = max(pitch, (dirtyRect.minX / pitch).rounded(.down) * pitch)
        while x <= dirtyRect.maxX {
            NSRect(x: x, y: dirtyRect.minY, width: pixel, height: dirtyRect.height).fill(using: .sourceOver)
            x += pitch
        }
    }

    /// Horizontal lines every `pitch`, the first `offset` below the top of
    /// the note, moved up by however far the note is scrolled.
    private func drawRows(pitch: CGFloat, offset: CGFloat, in dirtyRect: NSRect) {
        guard pitch > 1 else { return }
        var y = offset - phase
        y += ((dirtyRect.minY - y) / pitch).rounded(.up) * pitch
        while y <= dirtyRect.maxY {
            NSRect(x: dirtyRect.minX, y: snapped(y), width: dirtyRect.width, height: pixel).fill(using: .sourceOver)
            y += pitch
        }
    }

    private func drawDots(pitch: CGFloat, in dirtyRect: NSRect) {
        let radius: CGFloat = 0.9
        let path = NSBezierPath()
        var y = -phase
        y += ((dirtyRect.minY - radius - y) / pitch).rounded(.up) * pitch
        while y <= dirtyRect.maxY + radius {
            var x = max(pitch, ((dirtyRect.minX - radius) / pitch).rounded(.up) * pitch)
            while x <= dirtyRect.maxX + radius {
                path.appendOval(in: NSRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                x += pitch
            }
            y += pitch
        }
        path.fill()
    }
}

/// A hairline around the window, so its edge reads on any desktop.
final class BorderView: NSView {
    var color: NSColor = .clear {
        didSet { needsDisplay = true }
    }

    var cornerRadius: CGFloat = 0

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard color.alphaComponent > 0 else { return }
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
            xRadius: cornerRadius - 0.5,
            yRadius: cornerRadius - 0.5
        )
        path.lineWidth = 1
        color.setStroke()
        path.stroke()
    }
}

/// Builds the panel and its layers, bottom to top: blurred desktop, the
/// theme's paper colour, the paper pattern, the text, the bar, the edge
/// hairline.
final class NoteWindow: NSObject, NSWindowDelegate {
    static let cornerRadius: CGFloat = 18
    static let frameName = "JottNotePanel"

    let panel: NotePanel
    let editor: EditorController
    let barZone: BarZoneView

    private let container = NSView()
    private let effect = NSVisualEffectView()
    private let tint = NSView()
    private let paper = PaperView()
    private var scrollObservation: NSObjectProtocol?
    private let border = BorderView()

    init(editor: EditorController, barZone: BarZoneView, remembersFrame: Bool) {
        self.editor = editor
        self.barZone = barZone
        panel = NotePanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 640),
            styleMask: [.borderless, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()

        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = false
        panel.isReleasedWhenClosed = false
        panel.isRestorable = false
        panel.animationBehavior = .utilityWindow
        panel.minSize = NSSize(width: 280, height: 200)
        panel.delegate = self

        container.wantsLayer = true
        container.layer?.cornerRadius = Self.cornerRadius
        container.layer?.masksToBounds = true
        panel.contentView = container

        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = Self.roundedMask(radius: Self.cornerRadius)
        tint.wantsLayer = true
        border.cornerRadius = Self.cornerRadius

        for view in [effect, tint, paper, editor.view, border] as [NSView] {
            view.frame = container.bounds
            view.autoresizingMask = [.width, .height]
        }
        container.addSubview(effect)
        container.addSubview(tint)
        container.addSubview(paper)
        container.addSubview(editor.view)

        // The paper is still; it is told how far the text has scrolled so
        // its pattern can move with it.
        let clip = editor.scrollView.contentView
        clip.postsBoundsChangedNotifications = true
        scrollObservation = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification, object: clip, queue: .main
        ) { [weak self, weak clip] _ in
            guard let clip else { return }
            self?.paper.phase = clip.bounds.origin.y
        }

        barZone.frame = NSRect(
            x: 0,
            y: container.bounds.height - BarZoneView.height,
            width: container.bounds.width,
            height: BarZoneView.height
        )
        barZone.autoresizingMask = [.width, .minYMargin]
        barZone.scrollTarget = editor.scrollView
        container.addSubview(barZone)
        container.addSubview(border)

        panel.center()
        if remembersFrame {
            panel.setFrameAutosaveName(Self.frameName)
        }
    }

    /// The blur behind the window ignores layer corner masks, so it is given
    /// the rounded shape as a stretchable mask image.
    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    func apply(palette: Palette, opacity: Double, paperStyle: PaperStyle, paperStrength: PaperStrength, fonts: FontSet) {
        // The theme decides light or dark for everything in the window:
        // the blur, the scrollers, the find bar, the bar's glass.
        panel.appearance = NSAppearance(named: palette.isDark ? .darkAqua : .aqua)
        effect.material = palette.isDark ? .hudWindow : .popover
        effect.isHidden = opacity >= 0.999
        tint.layer?.backgroundColor = palette.background.withAlphaComponent(opacity).cgColor
        paper.color = palette.grid(paperStrength)
        paper.style = paperStyle
        paper.rowOrigin = EditorController.verticalInset
        paper.rowHeight = fonts.lineHeight
        // A ruled line sits a little under the baseline, like on real paper.
        paper.ruleOffset = fonts.baselineFromLineTop + 3
        paper.needsDisplay = true
        border.color = palette.isDark
            ? NSColor.white.withAlphaComponent(0.14)
            : NSColor.black.withAlphaComponent(0.12)
        panel.invalidateShadow()
    }

    var isVisible: Bool { panel.isVisible }

    func show() {
        panel.orderFrontRegardless()
        panel.makeKey()
        editor.focus()
        barZone.syncHover()
    }

    func hide() {
        panel.orderOut(nil)
        barZone.syncHover()
    }

    func windowDidResize(_ notification: Notification) {
        panel.invalidateShadow()
    }

    /// Once the window loses the keyboard it no longer hears Cmd being
    /// released, so a link lit by Cmd-hover is dimmed here.
    func windowDidResignKey(_ notification: Notification) {
        editor.setLinkHover(at: nil)
    }
}

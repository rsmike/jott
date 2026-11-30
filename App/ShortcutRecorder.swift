import AppKit
import Carbon.HIToolbox
import SwiftUI

/// A button that shows a shortcut and, once clicked, takes the next key
/// press as the new one.
struct ShortcutRecorder: NSViewRepresentable {
    @Binding var shortcut: Shortcut
    /// True while the button is waiting for a key press.
    @Binding var isRecording: Bool

    func makeNSView(context: Context) -> ShortcutButton {
        let button = ShortcutButton()
        button.onRecord = { shortcut = $0 }
        button.onListeningChange = { isRecording = $0 }
        return button
    }

    func updateNSView(_ button: ShortcutButton, context: Context) {
        if button.shortcut != shortcut { button.shortcut = shortcut }
    }
}

/// The button itself. While it is listening it is the window's first
/// responder, so the key press comes to it as an ordinary key event:
/// Escape gives up, a usable combination is taken, anything else beeps.
final class ShortcutButton: NSButton {
    var shortcut = Shortcut.standard {
        didSet { refreshTitle() }
    }

    var onRecord: ((Shortcut) -> Void)?
    var onListeningChange: ((Bool) -> Void)?

    private var isListening = false {
        didSet {
            guard isListening != oldValue else { return }
            refreshTitle()
            onListeningChange?(isListening)
        }
    }

    init() {
        super.init(frame: .zero)
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        target = self
        action = #selector(clicked)
        toolTip = "Click, then press the new shortcut. Escape cancels."
        refreshTitle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func refreshTitle() {
        title = isListening ? "Press a shortcut…" : shortcut.label
    }

    override var acceptsFirstResponder: Bool { true }

    @objc private func clicked() {
        if isListening {
            stopListening()
        } else if window?.makeFirstResponder(self) == true {
            isListening = true
        }
    }

    private func stopListening() {
        isListening = false
        if window?.firstResponder === self { window?.makeFirstResponder(nil) }
    }

    /// Clicking elsewhere, or the window closing, ends the wait.
    override func resignFirstResponder() -> Bool {
        isListening = false
        return super.resignFirstResponder()
    }

    /// Combinations with Command arrive as key equivalents, before any key
    /// event; while listening they are the answer, not commands.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isListening, event.type == .keyDown else { return super.performKeyEquivalent(with: event) }
        take(event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard isListening else {
            super.keyDown(with: event)
            return
        }
        take(event)
    }

    private func take(_ event: NSEvent) {
        let candidate = Shortcut(keyCode: event.keyCode, flags: event.modifierFlags)
        if event.keyCode == UInt16(kVK_Escape), candidate.modifiers.isEmpty {
            stopListening()
        } else if candidate.isUsable {
            shortcut = candidate
            onRecord?(candidate)
            stopListening()
        } else {
            NSSound.beep()
        }
    }
}

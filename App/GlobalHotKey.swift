import Carbon.HIToolbox
import Foundation

/// One system-wide shortcut, held with the system's hot key service.
///
/// That service is the way to have a global shortcut without asking for
/// Accessibility permission, and it takes the keystroke for itself, so the
/// app in front never sees it.
final class GlobalHotKey {
    /// Called on the main queue each time the shortcut is pressed.
    var onPress: (() -> Void)?

    private let identity = EventHotKeyID(signature: 0x4A_6F_74_74, id: 1) // "Jott"
    private var registration: EventHotKeyRef?
    private var listener: EventHandlerRef?

    init() {
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetEventDispatcherTarget(), Self.hotKeyPressed, 1, &pressed,
            Unmanaged.passUnretained(self).toOpaque(), &listener
        )
    }

    deinit {
        release()
        if let listener { RemoveEventHandler(listener) }
    }

    /// The system calls this for every hot key press in the process; it
    /// answers only for the one this object registered.
    private static let hotKeyPressed: EventHandlerUPP = { _, event, context in
        guard let event, let context else { return OSStatus(eventNotHandledErr) }
        var pressed = EventHotKeyID()
        let status = GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
            nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed
        )
        guard status == noErr else { return status }
        let owner = Unmanaged<GlobalHotKey>.fromOpaque(context).takeUnretainedValue()
        guard pressed.signature == owner.identity.signature, pressed.id == owner.identity.id else {
            return OSStatus(eventNotHandledErr)
        }
        DispatchQueue.main.async { owner.onPress?() }
        return noErr
    }

    /// Makes `shortcut` the one that is held, letting go of any other.
    /// False when the system will not have it, which in practice means some
    /// other app holds the same shortcut.
    @discardableResult
    func hold(_ shortcut: Shortcut) -> Bool {
        release()
        guard shortcut.isUsable else { return false }
        let status = RegisterEventHotKey(
            shortcut.keyCode, shortcut.modifiers.rawValue, identity,
            GetEventDispatcherTarget(), 0, &registration
        )
        if status != noErr {
            registration = nil
            NSLog("Jott: the shortcut \(shortcut.label) could not be registered (status \(status))")
        }
        return status == noErr
    }

    func release() {
        if let registration { UnregisterEventHotKey(registration) }
        registration = nil
    }
}

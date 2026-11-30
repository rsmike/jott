import AppKit

/// Which way to go through the notes.
enum SwipeDirection: Equatable {
    /// Fingers moving right: back to the note before.
    case previous
    /// Fingers moving left: on to the note after.
    case next
}

/// One scroll event, reduced to what swipe recognition looks at. A plain
/// value, so tests can describe a gesture exactly without real events.
struct ScrollInput {
    /// Horizontal and vertical movement.
    var dx: CGFloat
    var dy: CGFloat
    /// The stage of a trackpad gesture while fingers are down; empty otherwise.
    var touch: NSEvent.Phase
    /// The stage of the inertia that follows lift-off; empty otherwise.
    var coast: NSEvent.Phase
    /// When it happened, in seconds on the event clock.
    var time: TimeInterval

    init(dx: CGFloat, dy: CGFloat, touch: NSEvent.Phase = [], coast: NSEvent.Phase = [], time: TimeInterval) {
        self.dx = dx
        self.dy = dy
        self.touch = touch
        self.coast = coast
        self.time = time
    }

    init(_ event: NSEvent) {
        self.init(
            dx: event.scrollingDeltaX, dy: event.scrollingDeltaY,
            touch: event.phase, coast: event.momentumPhase, time: event.timestamp
        )
    }

    /// Where the event came from.
    enum Source {
        /// Fingers on a trackpad.
        case touch
        /// The inertia after they lifted.
        case coast
        /// A mouse wheel, which reports no stages at all.
        case wheel
    }

    var source: Source {
        if !coast.isEmpty { return .coast }
        return touch.isEmpty ? .wheel : .touch
    }

    /// More sideways than up or down.
    var isSideways: Bool { abs(dx) > abs(dy) }
}

/// Decides, one scroll event at a time, whether to turn to another note.
///
/// **Trackpad.** Sideways travel adds up, and the first turn comes after
/// `Tuning.firstTurn` points. Fingers that keep moving turn again: the
/// second turn takes longer and further (`Tuning.secondTurn`), more than an
/// ordinary swipe lasts, so a quick swipe is one note. After it the gesture
/// is plainly paging, and turns come at the brisk `Tuning.laterTurns` pace.
/// Changing direction pages back.
///
/// **Inertia.** A light flick that lifts off just short of the first turn
/// is completed by its own inertia. That is all inertia does: once a
/// gesture has turned, its inertia is swallowed, so one flick is never two
/// notes.
///
/// **Mouse wheel.** A wheel gives no sign of where a gesture starts or
/// ends, so a run of notches counts as one: the first notch turns, and the
/// rest are swallowed until the wheel has been quiet for `wheelQuiet`.
///
/// Movement that is more vertical than sideways always scrolls the text.
struct SwipeRecognizer {
    enum Verdict: Equatable {
        /// Turn to the next or previous note; the event is used up.
        case turn(SwipeDirection)
        /// Sideways movement that turns nothing. Used up all the same, so
        /// the text never slides sideways.
        case swallow
        /// Not a swipe: let the text scroll.
        case scroll
    }

    /// Distances are in trackpad points, waits in seconds.
    enum Tuning {
        static let firstTurn: CGFloat = 40
        static let secondTurn: (distance: CGFloat, wait: TimeInterval) = (70, 0.22)
        static let laterTurns: (distance: CGFloat, wait: TimeInterval) = (45, 0.1)
        /// A wheel reports lines, not points; any real notch counts.
        static let wheelNotch: CGFloat = 0.1
        static let wheelQuiet: TimeInterval = 0.3
    }

    /// How long a wheel must be quiet before its next notch turns again.
    let wheelQuiet: TimeInterval

    private struct TouchState {
        /// Sideways travel since the gesture began or last turned.
        var travel: CGFloat = 0
        var turns = 0
        var lastTurn: TimeInterval = 0
        var hasLifted = false
    }

    private struct WheelState {
        var travel: CGFloat = 0
        var hasTurned = false
        var lastNotch: TimeInterval?
    }

    private var touch = TouchState()
    private var wheel = WheelState()

    init(wheelQuiet: TimeInterval = Tuning.wheelQuiet) {
        self.wheelQuiet = wheelQuiet
    }

    mutating func judge(_ input: ScrollInput) -> Verdict {
        switch input.source {
        case .touch: return judgeTouch(input)
        case .coast: return judgeCoast(input)
        case .wheel: return judgeWheel(input)
        }
    }

    // MARK: - Trackpad

    /// What the next turn of a gesture that has already turned `turns`
    /// times asks for.
    private static func requirement(afterTurns turns: Int) -> (distance: CGFloat, wait: TimeInterval) {
        switch turns {
        case 0: return (Tuning.firstTurn, 0)
        case 1: return Tuning.secondTurn
        default: return Tuning.laterTurns
        }
    }

    private mutating func judgeTouch(_ input: ScrollInput) -> Verdict {
        if input.touch.contains(.began) {
            touch = TouchState()
        }
        defer {
            if input.touch.contains(.cancelled) {
                touch = TouchState()
            } else if input.touch.contains(.ended) {
                touch.hasLifted = true
            }
        }
        guard input.isSideways else { return .scroll }
        touch.travel += input.dx

        let needed = Self.requirement(afterTurns: touch.turns)
        if input.time - touch.lastTurn < needed.wait {
            // Too soon. Whatever distance piles up meanwhile is worth one
            // turn at most, or a fast swipe would save up several and
            // spend them all at once.
            touch.travel = min(max(touch.travel, -needed.distance), needed.distance)
            return .swallow
        }
        guard abs(touch.travel) >= needed.distance else { return .swallow }
        return turn(at: input.time)
    }

    private mutating func judgeCoast(_ input: ScrollInput) -> Verdict {
        guard input.isSideways else { return .scroll }
        guard touch.hasLifted, touch.turns == 0 else { return .swallow }
        touch.travel += input.dx
        guard abs(touch.travel) >= Tuning.firstTurn else { return .swallow }
        return turn(at: input.time)
    }

    private mutating func turn(at time: TimeInterval) -> Verdict {
        let direction: SwipeDirection = touch.travel > 0 ? .previous : .next
        touch.turns += 1
        touch.lastTurn = time
        touch.travel = 0
        return .turn(direction)
    }

    // MARK: - Mouse wheel

    private mutating func judgeWheel(_ input: ScrollInput) -> Verdict {
        guard input.isSideways else { return .scroll }
        let continuesRun = wheel.lastNotch.map { input.time - $0 <= wheelQuiet } ?? false
        if !continuesRun {
            wheel.travel = 0
            wheel.hasTurned = false
        }
        wheel.lastNotch = input.time
        wheel.travel += input.dx

        guard !wheel.hasTurned, abs(wheel.travel) >= Tuning.wheelNotch else { return .swallow }
        wheel.hasTurned = true
        return .turn(wheel.travel > 0 ? .previous : .next)
    }
}

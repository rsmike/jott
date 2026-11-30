import XCTest
import AppKit

final class SwipeRecognizerTests: XCTestCase {
    /// Deltas are written as fractions of the threshold, so the tests hold
    /// whatever the threshold is tuned to.
    private let t = SwipeRecognizer.Tuning.firstTurn

    private func trackpad(_ dx: CGFloat, _ dy: CGFloat = 0, _ phase: NSEvent.Phase = .changed) -> ScrollInput {
        ScrollInput(dx: dx, dy: dy, touch: phase, coast: [], time: 0)
    }

    private func momentum(_ dx: CGFloat, _ dy: CGFloat = 0, _ phase: NSEvent.Phase = .changed) -> ScrollInput {
        ScrollInput(dx: dx, dy: dy, touch: [], coast: phase, time: 0)
    }

    private func wheel(_ dx: CGFloat, _ dy: CGFloat = 0, at time: TimeInterval) -> ScrollInput {
        ScrollInput(dx: dx, dy: dy, touch: [], coast: [], time: time)
    }

    private func isFire(_ outcome: SwipeRecognizer.Verdict) -> Bool {
        if case .turn = outcome { return true }
        return false
    }

    // MARK: - Direction

    func test_trackpad_positiveDeltaX_isPrevious() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 1.5, 0, .began)), .turn(.previous))
    }

    func test_trackpad_negativeDeltaX_isNext() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(-t * 1.5, 0, .began)), .turn(.next))
    }

    func test_wheel_positiveDeltaX_isPrevious() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(wheel(1, at: 100)), .turn(.previous))
    }

    func test_wheel_negativeDeltaX_isNext() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(wheel(-1, at: 100)), .turn(.next))
    }

    // MARK: - Trackpad gestures

    func test_trackpad_belowTheThreshold_isAbsorbedWithoutFiring() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 0.4, 0, .began)), .swallow)
        XCTAssertEqual(swipe.judge(trackpad(t * 0.4)), .swallow)
        XCTAssertFalse(isFire(swipe.judge(trackpad(0, 0, .ended))))
    }

    func test_trackpad_firesOnTheEventThatCrossesTheThreshold() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 0.4, 0, .began)), .swallow)
        XCTAssertEqual(swipe.judge(trackpad(t * 0.4)), .swallow)
        XCTAssertEqual(swipe.judge(trackpad(t * 0.4)), .turn(.previous))
    }

    func test_trackpad_firesOnlyOncePerGesture() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(-t * 0.6, 0, .began)), .swallow)
        XCTAssertEqual(swipe.judge(trackpad(-t * 0.6)), .turn(.next))
        for _ in 0..<20 {
            XCTAssertEqual(swipe.judge(trackpad(-t * 2)), .swallow)
        }
        XCTAssertFalse(isFire(swipe.judge(trackpad(-t * 2, 0, .ended))))
    }

    func test_trackpad_afterFiring_reversingInTheSameGesture_doesNotFireAgain() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 1.2, 0, .began)), .turn(.previous))
        XCTAssertEqual(swipe.judge(trackpad(-t * 3)), .swallow)
        XCTAssertEqual(swipe.judge(trackpad(-t * 3)), .swallow)
    }

    func test_trackpad_aNewGesture_canFireAgain() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 1.2, 0, .began)), .turn(.previous))
        XCTAssertEqual(swipe.judge(trackpad(t * 1.2)), .swallow)
        _ = swipe.judge(trackpad(0, 0, .ended))

        XCTAssertEqual(swipe.judge(trackpad(t * 0.6, 0, .began)), .swallow)
        XCTAssertEqual(swipe.judge(trackpad(t * 0.6)), .turn(.previous))
    }

    func test_trackpad_travelDoesNotCarryOverFromAnEndedGesture() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 0.7, 0, .began)), .swallow)
        _ = swipe.judge(trackpad(0, 0, .ended))

        XCTAssertEqual(swipe.judge(trackpad(t * 0.7, 0, .began)), .swallow, "0.7 + 0.7 would have crossed")
    }

    func test_trackpad_travelDoesNotCarryOverFromACancelledGesture() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 0.7, 0, .began)), .swallow)
        _ = swipe.judge(trackpad(0, 0, .cancelled))

        XCTAssertEqual(swipe.judge(trackpad(t * 0.7, 0, .began)), .swallow)
    }

    func test_trackpad_aGestureThatStartsWithoutAnEndBefore_stillStartsFromZero() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 0.7, 0, .began)), .swallow)
        // No .ended arrives (the window lost the gesture); the next .began resets.
        XCTAssertEqual(swipe.judge(trackpad(t * 0.7, 0, .began)), .swallow)
    }

    func test_trackpad_directionIsThatOfTheNetTravel() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 0.5, 0, .began)), .swallow)
        XCTAssertEqual(swipe.judge(trackpad(-t * 0.8)), .swallow)
        XCTAssertEqual(swipe.judge(trackpad(-t * 0.8)), .turn(.next))
    }

    func test_trackpad_mostlyHorizontalWithSomeVertical_stillCounts() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 0.6, t * 0.2, .began)), .swallow)
        XCTAssertEqual(swipe.judge(trackpad(t * 0.6, -t * 0.2)), .turn(.previous))
    }

    // MARK: - Vertical movement

    func test_trackpad_verticalDominant_passesThrough() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(0, 12, .began)), .scroll)
        XCTAssertEqual(swipe.judge(trackpad(3, 12)), .scroll)
        XCTAssertEqual(swipe.judge(trackpad(-3, -12)), .scroll)
    }

    func test_trackpad_verticalDominant_neverFires_howeverFarItDrifts() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 0.5, t, .began)), .scroll)
        for _ in 0..<50 {
            XCTAssertEqual(swipe.judge(trackpad(t * 0.5, t)), .scroll)
        }
    }

    func test_trackpad_sidewaysDriftOfAVerticalScroll_doesNotCountTowardsASwipe() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 0.9, t * 2, .began)), .scroll)
        XCTAssertEqual(swipe.judge(trackpad(t * 0.3)), .swallow, "only the horizontal 0.3 has been travelled")
    }

    func test_wheel_vertical_passesThrough() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(wheel(0, 3, at: 1)), .scroll)
        XCTAssertEqual(swipe.judge(wheel(0.5, -3, at: 1.05)), .scroll)
    }

    func test_momentum_vertical_passesThrough() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(momentum(0, 30, .began)), .scroll)
        XCTAssertEqual(swipe.judge(momentum(2, 30)), .scroll)
    }

    // MARK: - Momentum

    func test_momentum_finishesAFlickThatLiftedOffShort_once() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 0.6, 0, .began)), .swallow)
        _ = swipe.judge(trackpad(0, 0, .ended))

        XCTAssertEqual(swipe.judge(momentum(t * 0.2, 0, .began)), .swallow, "0.8 so far")
        XCTAssertEqual(swipe.judge(momentum(t * 0.3)), .turn(.previous))
        for _ in 0..<30 {
            XCTAssertEqual(swipe.judge(momentum(t * 2)), .swallow)
        }
        XCTAssertFalse(isFire(swipe.judge(momentum(0, 0, .ended))))
    }

    func test_momentum_finishesAFlick_inTheDirectionOfTheFlick() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(-t * 0.5, 0, .began)), .swallow)
        _ = swipe.judge(trackpad(0, 0, .ended))
        XCTAssertEqual(swipe.judge(momentum(-t * 0.6)), .turn(.next))
    }

    func test_momentum_doesNotFinishACancelledGesture() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 0.8, 0, .began)), .swallow)
        _ = swipe.judge(trackpad(0, 0, .cancelled))
        for _ in 0..<10 {
            XCTAssertEqual(swipe.judge(momentum(t * 2)), .swallow)
        }
    }

    func test_momentum_neverFires_afterAGestureThatFired() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 1.5, 0, .began)), .turn(.previous))
        _ = swipe.judge(trackpad(0, 0, .ended))
        for _ in 0..<30 {
            XCTAssertEqual(swipe.judge(momentum(t * 2)), .swallow)
        }
    }

    func test_momentum_onItsOwn_neverFires() {
        var swipe = SwipeRecognizer()
        for _ in 0..<30 {
            XCTAssertEqual(swipe.judge(momentum(-t * 5)), .swallow)
        }
    }

    func test_momentum_doesNotCountTowardsTheNextGesture() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 0.5, 0, .began)), .swallow)
        _ = swipe.judge(trackpad(0, 0, .ended))
        XCTAssertEqual(swipe.judge(momentum(t * 0.3)), .swallow, "0.8 so far, still short")

        XCTAssertEqual(swipe.judge(trackpad(t * 0.5, 0, .began)), .swallow, "a new gesture starts from zero")
        XCTAssertEqual(swipe.judge(trackpad(t * 0.7)), .turn(.previous))
    }

    // MARK: - A long, sustained swipe

    private func drag(_ dx: CGFloat, at time: TimeInterval, _ phase: NSEvent.Phase = .changed) -> ScrollInput {
        ScrollInput(dx: dx, dy: 0, touch: phase, coast: [], time: time)
    }

    /// The second switch of a gesture: the gate into paging.
    private let firstStep = SwipeRecognizer.Tuning.secondTurn.distance
    /// A shade over the interval, so "long enough" never hinges on
    /// floating-point equality.
    private let firstPause = SwipeRecognizer.Tuning.secondTurn.wait + 0.01
    /// Every switch after the second.
    private let step = SwipeRecognizer.Tuning.laterTurns.distance
    private let pause = SwipeRecognizer.Tuning.laterTurns.wait + 0.01

    func test_aSustainedSwipe_switchesASecondTime_afterMoreTravelAndEnoughTime() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(drag(-t, at: 10, .began)), .turn(.next))
        XCTAssertEqual(swipe.judge(drag(-firstStep * 0.5, at: 10 + firstPause)), .swallow, "not far enough yet")
        XCTAssertEqual(swipe.judge(drag(-firstStep * 0.5, at: 10 + firstPause * 1.1)), .turn(.next))
    }

    func test_onceItIsPaging_furtherSwitchesComeSoonerAndCloserTogether() {
        var swipe = SwipeRecognizer()
        XCTAssertLessThan(SwipeRecognizer.Tuning.laterTurns.distance, SwipeRecognizer.Tuning.secondTurn.distance)
        XCTAssertLessThan(SwipeRecognizer.Tuning.laterTurns.wait, SwipeRecognizer.Tuning.secondTurn.wait)

        XCTAssertEqual(swipe.judge(drag(-t, at: 10, .began)), .turn(.next))
        var time = 10 + firstPause
        XCTAssertEqual(swipe.judge(drag(-firstStep, at: time)), .turn(.next))
        for page in 1...6 {
            time += pause
            XCTAssertEqual(swipe.judge(drag(-step, at: time)), .turn(.next), "page \(page)")
        }
    }

    func test_theSecondSwitch_isNotAvailableOnPagingTerms() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(drag(-t, at: 10, .began)), .turn(.next))
        // Far enough and long enough for a paging step, but this is only
        // the second switch, which needs the longer gate.
        XCTAssertEqual(swipe.judge(drag(-step, at: 10 + pause)), .swallow)
    }

    func test_aQuickLongSwipe_isStillOneNote() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(drag(-t, at: 10, .began)), .turn(.next))
        // A great deal of travel, all of it sooner than the gate allows.
        for tick in 1...8 {
            XCTAssertEqual(swipe.judge(drag(-firstStep * 2, at: 10 + firstPause * 0.1 * Double(tick))), .swallow, "tick \(tick)")
        }
        XCTAssertFalse(isFire(swipe.judge(drag(0, at: 10 + firstPause * 0.85, .ended))))
    }

    func test_travelBankedWhileWaiting_buysOneSwitch_notABurst() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(drag(-t, at: 10, .began)), .turn(.next))
        XCTAssertEqual(swipe.judge(drag(-firstStep * 10, at: 10 + firstPause * 0.5)), .swallow)
        XCTAssertEqual(swipe.judge(drag(-1, at: 10 + firstPause)), .turn(.next), "the banked stretch")
        XCTAssertEqual(swipe.judge(drag(-1, at: 10 + firstPause + pause)), .swallow, "nothing left over")
    }

    func test_reversingASustainedSwipe_pagesBack() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(drag(-t, at: 10, .began)), .turn(.next))
        XCTAssertEqual(swipe.judge(drag(-firstStep, at: 10 + firstPause)), .turn(.next))
        XCTAssertEqual(swipe.judge(drag(step, at: 10 + firstPause + pause)), .turn(.previous))
    }

    func test_momentum_afterASustainedSwipe_switchesNothingMore() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(drag(-t, at: 10, .began)), .turn(.next))
        XCTAssertEqual(swipe.judge(drag(-firstStep, at: 10 + firstPause)), .turn(.next))
        _ = swipe.judge(drag(0, at: 10 + firstPause * 1.1, .ended))
        for tick in 1...20 {
            let sample = ScrollInput(dx: -step * 3, dy: 0, touch: [], coast: .changed, time: 11 + Double(tick))
            XCTAssertEqual(swipe.judge(sample), .swallow)
        }
    }

    func test_aNewGesture_startsAtTheGateAgain_notInPaging() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(drag(-t, at: 10, .began)), .turn(.next))
        XCTAssertEqual(swipe.judge(drag(-firstStep, at: 10 + firstPause)), .turn(.next))
        XCTAssertEqual(swipe.judge(drag(-step, at: 10 + firstPause + pause)), .turn(.next))
        _ = swipe.judge(drag(0, at: 11, .ended))

        XCTAssertEqual(swipe.judge(drag(-t, at: 20, .began)), .turn(.next))
        XCTAssertEqual(swipe.judge(drag(-step, at: 20 + pause)), .swallow, "the second switch needs the gate again")
    }

    // MARK: - Mouse wheel

    func test_wheel_firstNotchFires_restOfTheBurstIsAbsorbed() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(wheel(1, at: 10.00)), .turn(.previous))
        XCTAssertEqual(swipe.judge(wheel(1, at: 10.05)), .swallow)
        XCTAssertEqual(swipe.judge(wheel(1, at: 10.10)), .swallow)
        XCTAssertEqual(swipe.judge(wheel(3, at: 10.15)), .swallow)
    }

    func test_wheel_firesAgain_afterTheIdleGap() {
        var swipe = SwipeRecognizer()
        let gap = SwipeRecognizer.Tuning.wheelQuiet
        XCTAssertEqual(swipe.judge(wheel(1, at: 10)), .turn(.previous))
        XCTAssertEqual(swipe.judge(wheel(1, at: 10.05)), .swallow)
        XCTAssertEqual(swipe.judge(wheel(1, at: 10.05 + gap + 0.05)), .turn(.previous))
        XCTAssertEqual(swipe.judge(wheel(1, at: 10.05 + gap + 0.10)), .swallow)
    }

    func test_wheel_theGapIsSilence_measuredFromTheLastNotch() {
        var swipe = SwipeRecognizer()
        let step = SwipeRecognizer.Tuning.wheelQuiet * 0.6
        XCTAssertEqual(swipe.judge(wheel(1, at: 0)), .turn(.previous))
        // A long, steady burst: far longer than the gap in total, never silent for it.
        for notch in 1...10 {
            XCTAssertEqual(swipe.judge(wheel(1, at: step * Double(notch))), .swallow, "notch \(notch)")
        }
    }

    func test_wheel_aNewBurst_mayGoTheOtherWay() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(wheel(1, at: 5)), .turn(.previous))
        XCTAssertEqual(swipe.judge(wheel(-1, at: 6)), .turn(.next))
        XCTAssertEqual(swipe.judge(wheel(-1, at: 6.05)), .swallow)
    }

    func test_wheel_customQuietTime_isHonoured() {
        var swipe = SwipeRecognizer(wheelQuiet: 2)
        XCTAssertEqual(swipe.wheelQuiet, 2)
        XCTAssertEqual(swipe.judge(wheel(1, at: 0)), .turn(.previous))
        XCTAssertEqual(swipe.judge(wheel(1, at: 1.5)), .swallow, "inside the 2 s gap")
        XCTAssertEqual(swipe.judge(wheel(1, at: 4)), .turn(.previous))
    }

    func test_wheel_defaultQuietTime() {
        XCTAssertEqual(SwipeRecognizer().wheelQuiet, SwipeRecognizer.Tuning.wheelQuiet)
    }

    func test_wheel_aBurstOnTheFirstEventEver_fires_evenAtTimestampZero() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(wheel(-1, at: 0)), .turn(.next))
    }

    // MARK: - Devices do not interfere

    func test_wheelBurst_doesNotSilenceATrackpadGesture() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(wheel(1, at: 1)), .turn(.previous))
        XCTAssertEqual(swipe.judge(trackpad(t * 1.5, 0, .began)), .turn(.previous))
    }

    func test_trackpadGesture_doesNotSilenceAWheelBurst() {
        var swipe = SwipeRecognizer()
        XCTAssertEqual(swipe.judge(trackpad(t * 1.5, 0, .began)), .turn(.previous))
        _ = swipe.judge(trackpad(0, 0, .ended))
        XCTAssertEqual(swipe.judge(wheel(-1, at: 1)), .turn(.next))
    }
}

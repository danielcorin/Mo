import AppKit
import XCTest

@testable import Mo

@MainActor
final class ShortcutCaptureTests: XCTestCase {
    func testCompletingCaptureReleasesKeyboardFocus() throws {
        let (window, view) = makeCaptureWindow()
        defer { window.close() }
        var captured: [Hotkey?] = []
        view.onCapture = { captured.append($0) }

        view.setCapturing(true)
        XCTAssertTrue(window.makeFirstResponder(view))
        XCTAssertTrue(view.performKeyEquivalent(with: try event(keyCode: 0, modifiers: .command)))

        XCTAssertEqual(captured.count, 1)
        XCTAssertEqual(captured.first??.displayName, "⌘A")
        XCTAssertFalse(view.isCapturing)
        XCTAssertFalse(window.firstResponder === view)
        XCTAssertFalse(view.performKeyEquivalent(with: try event(keyCode: 8, modifiers: .command)))
        XCTAssertEqual(captured.count, 1)
    }

    func testEscapeCancelsWithoutChangingShortcut() throws {
        let (window, view) = makeCaptureWindow()
        defer { window.close() }
        var captured: [Hotkey?] = []
        view.onCapture = { captured.append($0) }

        view.setCapturing(true)
        window.makeFirstResponder(view)
        view.keyDown(with: try event(keyCode: 53))

        XCTAssertEqual(captured.count, 1)
        XCTAssertNil(captured[0])
        XCTAssertFalse(view.isCapturing)
        XCTAssertFalse(window.firstResponder === view)
    }

    func testLosingFocusCancelsCapture() {
        let (window, view) = makeCaptureWindow()
        defer { window.close() }
        var didCancel = false
        view.onCapture = { didCancel = $0 == nil }

        view.setCapturing(true)
        window.makeFirstResponder(view)
        window.makeFirstResponder(nil)

        XCTAssertTrue(didCancel)
        XCTAssertFalse(view.isCapturing)
    }

    func testLosingKeyWindowCancelsCapture() {
        let (window, view) = makeCaptureWindow()
        defer { window.close() }
        view.setCapturing(true)
        window.makeFirstResponder(view)

        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)

        XCTAssertFalse(view.isCapturing)
        XCTAssertFalse(window.firstResponder === view)
    }

    func testInvalidShortcutKeepsRecordingWithFeedback() throws {
        let (window, view) = makeCaptureWindow()
        defer { window.close() }
        var errors: [String] = []
        view.onInvalidCapture = { errors.append($0) }
        view.setCapturing(true)
        window.makeFirstResponder(view)

        view.keyDown(with: try event(keyCode: 0))
        view.keyDown(with: try event(keyCode: 43, modifiers: .command))

        XCTAssertEqual(errors.count, 2)
        XCTAssertTrue(errors[1].contains("reserved"))
        XCTAssertTrue(view.isCapturing)
        view.setCapturing(false)
    }

    func testCancelledCaptureDoesNotStealFocusOnNextRunLoop() async {
        let (window, view) = makeCaptureWindow()
        defer { window.close() }
        view.setCapturing(true)
        view.setCapturing(false)

        let nextTurn = expectation(description: "Deferred focus request has run")
        DispatchQueue.main.async { nextTurn.fulfill() }
        await fulfillment(of: [nextTurn], timeout: 1)

        XCTAssertFalse(view.isCapturing)
        XCTAssertFalse(window.firstResponder === view)
    }

    private func makeCaptureWindow() -> (NSWindow, ShortcutCaptureNSView) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 100),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let view = ShortcutCaptureNSView(frame: window.contentView!.bounds)
        window.contentView?.addSubview(view)
        window.makeKeyAndOrderFront(nil)
        return (window, view)
    }

    private func event(
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags = []
    ) throws -> NSEvent {
        try XCTUnwrap(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: modifiers,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                characters: "",
                charactersIgnoringModifiers: "",
                isARepeat: false,
                keyCode: keyCode
            ))
    }
}

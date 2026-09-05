import AppKit
import SwiftUI

enum SettingsWindowLayout {
    static let width: CGFloat = 560
    static let height: CGFloat = 700
    static let contentSize = NSSize(width: width, height: height)
}

struct SettingsView: View {
    @ObservedObject var controller: MenuBarController
    @ObservedObject var preferences: MoPreferences
    @ObservedObject var loginItemManager: LoginItemManager
    @ObservedObject var menuBarSpacingManager: MenuBarSpacingManager

    var body: some View {
        Form {
            Section {
                HStack {
                    Label(
                        controller.state == .hidden ? "Items are hidden" : "Items are visible",
                        systemImage: controller.state == .hidden ? "eye.slash" : "eye"
                    )
                    Spacer()
                    Button(controller.state == .hidden ? "Show now" : "Hide now") {
                        controller.toggle()
                    }
                }

                Text(
                    "Show your items, then hold ⌘ and drag them to the left of Mo’s divider. Items on the right stay visible."
                )
                .font(.callout)
                .foregroundStyle(.secondary)

                Picker("Automatically hide", selection: $preferences.autoHidePolicy) {
                    ForEach(AutoHidePolicy.allCases) { policy in
                        Text(policy.title).tag(policy)
                    }
                }

                Toggle("Hide Mo's menu bar button", isOn: $preferences.hideToggle)
            } header: {
                Text("Menu bar")
            } footer: {
                if preferences.hideToggle {
                    Text("Use \(preferences.hotkey.displayName) to toggle items. Reopen Mo to access settings.")
                } else {
                    Text("Click Mo’s chevron to toggle items. Right-click it for settings and more.")
                }
            }

            Section {
                HotkeyRecorder(
                    hotkey: $preferences.hotkey,
                    onRecordingChange: controller.setHotkeyRecording
                )
                if let error = controller.hotkeyError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            } header: {
                Text("Keyboard shortcut")
            } footer: {
                Text("Works in any app. Mo never monitors or stores your keystrokes.")
            }

            Section {
                Toggle(
                    "Use compact spacing",
                    isOn: Binding(
                        get: { menuBarSpacingManager.usesCustomSpacing },
                        set: { menuBarSpacingManager.setCustomSpacingEnabled($0) }
                    )
                )

                if menuBarSpacingManager.usesCustomSpacing {
                    LabeledContent("Spacing") {
                        Stepper(
                            value: Binding(
                                get: { menuBarSpacingManager.spacing },
                                set: { menuBarSpacingManager.setSpacing($0) }
                            ),
                            in: MenuBarSpacingManager.allowedSpacing
                        ) {
                            Text("\(menuBarSpacingManager.spacing) pt")
                                .monospacedDigit()
                                .frame(minWidth: 32, alignment: .trailing)
                        }
                        .accessibilityLabel("Menu bar item spacing")
                    }
                }

                if menuBarSpacingManager.requiresSignOut {
                    Label(
                        "Sign out and back in to apply this change.",
                        systemImage: "person.crop.circle.badge.clock"
                    )
                    .font(.callout)
                    .foregroundStyle(.orange)
                }

                if let error = menuBarSpacingManager.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("Menu bar spacing")
            } footer: {
                Text("Smaller values fit more items around a notch. Applies to every app’s menu bar items.")
            }

            Section("Startup") {
                Toggle(
                    "Launch Mo at login",
                    isOn: Binding(
                        get: { loginItemManager.isEnabled },
                        set: { loginItemManager.setEnabled($0) }
                    )
                )
                if loginItemManager.state == .requiresApproval {
                    LabeledContent("Approval needed in Login Items") {
                        Button("Open Login Items") { loginItemManager.openSystemSettings() }
                    }
                    .font(.callout)
                }
                if let error = loginItemManager.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }

        }
        .formStyle(.grouped)
        .frame(
            minWidth: SettingsWindowLayout.width,
            minHeight: 560
        )
        .onAppear { loginItemManager.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginItemManager.refresh()
        }
    }
}

private struct HotkeyRecorder: View {
    @Binding var hotkey: Hotkey
    let onRecordingChange: (Bool) -> Void
    @State private var isRecording = false
    @State private var captureError: String?

    var body: some View {
        LabeledContent("Toggle hidden items") {
            HStack(spacing: 8) {
                Button(isRecording ? "Press shortcut…" : hotkey.displayName) {
                    captureError = nil
                    isRecording.toggle()
                }
                .monospaced()
                .frame(minWidth: 115)
                .accessibilityLabel(
                    isRecording ? "Record keyboard shortcut" : "Keyboard shortcut: \(hotkey.displayName)"
                )
                .help("Click to record a shortcut. Press Escape to cancel.")
                .background {
                    KeyCaptureView(isCapturing: $isRecording, onInvalidCapture: { captureError = $0 }) { captured in
                        if let captured { hotkey = captured }
                        captureError = nil
                    }
                }

                if isRecording {
                    Button("Cancel") { isRecording = false }
                        .buttonStyle(.link)
                } else if hotkey != .defaultHotkey {
                    Button("Reset") { hotkey = .defaultHotkey }
                        .buttonStyle(.link)
                        .help("Restore \(Hotkey.defaultHotkey.displayName)")
                }
            }
        }
        .onChange(of: isRecording) { _, recording in
            onRecordingChange(recording)
        }
        .onDisappear {
            isRecording = false
            onRecordingChange(false)
        }

        if isRecording {
            Text(captureError ?? "Include a modifier key (⌘, ⌥, ⌃, or ⇧). Press Escape to cancel.")
                .font(.callout)
                .foregroundStyle(captureError == nil ? Color.secondary : Color.orange)
                .accessibilityLabel(captureError ?? "Include a modifier key. Press Escape to cancel.")
        }
    }
}

private struct KeyCaptureView: NSViewRepresentable {
    @Binding var isCapturing: Bool
    let onInvalidCapture: (String) -> Void
    let onCapture: (Hotkey?) -> Void

    func makeNSView(context: Context) -> ShortcutCaptureNSView {
        let view = ShortcutCaptureNSView()
        view.onCapture = finishCapture
        view.onInvalidCapture = onInvalidCapture
        return view
    }

    func updateNSView(_ nsView: ShortcutCaptureNSView, context: Context) {
        nsView.onCapture = finishCapture
        nsView.onInvalidCapture = onInvalidCapture
        nsView.setCapturing(isCapturing)
    }

    static func dismantleNSView(_ nsView: ShortcutCaptureNSView, coordinator: ()) {
        nsView.setCapturing(false)
    }

    private func finishCapture(_ hotkey: Hotkey?) {
        onCapture(hotkey)
        isCapturing = false
    }
}

final class ShortcutCaptureNSView: NSView {
    var onCapture: ((Hotkey?) -> Void)?
    var onInvalidCapture: ((String) -> Void)?
    private(set) var isCapturing = false

    override var acceptsFirstResponder: Bool { isCapturing }

    func setCapturing(_ capturing: Bool) {
        guard capturing != isCapturing else { return }
        isCapturing = capturing
        if capturing {
            DispatchQueue.main.async { [weak self] in
                guard let self, isCapturing else { return }
                guard let window, window.isKeyWindow, window.makeFirstResponder(self) else {
                    finishCapture(nil)
                    return
                }
            }
        } else if window?.firstResponder === self {
            window?.makeFirstResponder(nil)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        guard let window else {
            if isCapturing { finishCapture(nil) }
            return
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowResignedKey),
            name: NSWindow.didResignKeyNotification,
            object: window
        )
    }

    @objc private func windowResignedKey() {
        if isCapturing { finishCapture(nil) }
    }

    override func resignFirstResponder() -> Bool {
        if isCapturing {
            isCapturing = false
            onCapture?(nil)
        }
        return super.resignFirstResponder()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isCapturing, window?.firstResponder === self else {
            return super.performKeyEquivalent(with: event)
        }
        keyDown(with: event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard isCapturing else {
            super.keyDown(with: event)
            return
        }
        guard !event.isARepeat else { return }
        if event.keyCode == 53 {
            finishCapture(nil)
            return
        }
        guard let hotkey = Hotkey.from(event: event) else {
            onInvalidCapture?(
                event.keyCode == 43
                    && event.modifierFlags.intersection([.command, .option, .shift, .control]) == .command
                    ? "⌘, is reserved for the active app’s Settings command."
                    : "Include a modifier key: ⌘, ⌥, ⌃, or ⇧."
            )
            return
        }
        finishCapture(hotkey)
    }

    private func finishCapture(_ hotkey: Hotkey?) {
        setCapturing(false)
        onCapture?(hotkey)
    }
}

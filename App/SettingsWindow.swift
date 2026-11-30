import AppKit
import SwiftUI
import ServiceManagement

/// Everything that can be set, in one short form.
struct SettingsView: View {
    @ObservedObject var settings: Preferences
    let themes: [Theme]

    @State private var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemError: String?

    /// The slider reads as "how see-through", the stored value is how opaque.
    private var translucency: Binding<Double> {
        Binding(
            get: { 1 - settings.opacity },
            set: { settings.opacity = 1 - $0 }
        )
    }

    private var launchAtLogin: Binding<Bool> {
        Binding(
            get: { launchesAtLogin },
            set: { wanted in
                do {
                    if wanted {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                    loginItemError = nil
                } catch {
                    loginItemError = error.localizedDescription
                }
                launchesAtLogin = SMAppService.mainApp.status == .enabled
            }
        )
    }

    var body: some View {
        Form {
            Section("Shortcut") {
                LabeledContent("Show or hide Jott") {
                    HStack(spacing: 8) {
                        ShortcutRecorder(shortcut: $settings.hotKey, isRecording: $settings.isRecordingHotKey)
                            .frame(width: 170)
                        Button("Reset") { settings.hotKey = .standard }
                            .disabled(settings.hotKey == .standard)
                    }
                }
                if settings.hotKeyUnavailable {
                    Text("Another app is already using this shortcut. Pick a different one.")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("Look") {
                Picker("Light theme", selection: $settings.lightThemeName) {
                    ForEach(themes.filter { !$0.isDarkTheme }) { theme in
                        Text(theme.name).tag(theme.name)
                    }
                }
                Picker("Dark theme", selection: $settings.darkThemeName) {
                    ForEach(themes.filter(\.isDarkTheme)) { theme in
                        Text(theme.name).tag(theme.name)
                    }
                }
                Picker("Font", selection: $settings.fontFamily) {
                    Text("System Mono").tag("")
                    Divider()
                    ForEach(MonoFonts.families, id: \.self) { family in
                        Text(family).tag(family)
                    }
                }
                LabeledContent("Translucency") {
                    Slider(value: translucency, in: 0...(1 - Preferences.opacityRange.lowerBound))
                        .frame(width: 180)
                }
                Picker("Paper", selection: $settings.paperStyle) {
                    ForEach(PaperStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                Picker("Paper strength", selection: $settings.paperStrength) {
                    ForEach(PaperStrength.allCases) { strength in
                        Text(strength.title).tag(strength)
                    }
                }
                .disabled(settings.paperStyle == .none)
            }

            Section("General") {
                Toggle("Launch at login", isOn: launchAtLogin)
                if let loginItemError {
                    Text(loginItemError)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The Settings window. Built once and kept.
final class SettingsWindowController: NSWindowController {
    init(settings: Preferences, themes: [Theme]) {
        let hosting = NSHostingController(rootView: SettingsView(settings: settings, themes: themes))
        let window = NSWindow(contentViewController: hosting)
        window.title = "Jott Settings"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        // The note floats above ordinary windows; Settings has to as well,
        // or it could open underneath it.
        window.level = .floating
        // It simply appears: no opening animation, and it is given its
        // final size before it is ever shown, so it does not grow or shift
        // into place as the form lays itself out.
        window.animationBehavior = .none
        window.layoutIfNeeded()
        let size = hosting.view.fittingSize
        if size.width > 0, size.height > 0 {
            window.setContentSize(size)
        }
        window.center()
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

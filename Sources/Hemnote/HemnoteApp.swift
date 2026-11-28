import AppKit
import SwiftUI

/// App-wide singletons. Kept out of SwiftUI view bodies so AppKit window
/// lifecycle never depends on view updates.
@MainActor
final class AppEnvironment {
    static let shared = AppEnvironment()

    let settings: AppSettings
    let store: NoteStore
    let controller: HemnoteController

    private init() {
        // The unit tests run inside this app. A test host must never migrate,
        // open the owner's real store, write the real defaults domain, or touch
        // the login item: it gets an in-memory store, a throwaway defaults
        // suite, and a temporary attachment root. `TestHostIsolationTests`
        // checks this.
        if AppDelegate.isRunningTests {
            settings = AppSettings(defaults: UserDefaults(suiteName: "io.github.troller4727.Hemnote.testhost") ?? .standard)
            guard let memory = try? NoteStore(inMemory: true) else { fatalError("Hemnote could not open an in-memory store") }
            store = memory
            controller = HemnoteController(
                settings: settings,
                store: store,
                attachments: NoteAttachmentStore(root: FileManager.default.temporaryDirectory
                    .appendingPathComponent("HemnoteTestHostAttachments", isDirectory: true))
            )
            return
        }
        // Before `AppSettings` reads defaults and before SwiftData opens a file.
        let migration = LegacyMigration.run()
        settings = AppSettings()
        Localizer.shared.language = settings.language
        let attachments = migration.dataDirectory
            .map { NoteAttachmentStore(root: $0.appendingPathComponent("attachments", isDirectory: true)) }
            ?? .standard()
        do {
            store = try NoteStore(directory: migration.dataDirectory)
        } catch {
            NSLog("Hemnote: on-disk store unavailable (\(error)); running in memory")
            guard let fallback = try? NoteStore(inMemory: true) else {
                fatalError("Hemnote could not open any note store")
            }
            store = fallback
        }
        controller = HemnoteController(settings: settings, store: store, attachments: attachments)
        // The old app's login item does not carry over to a new bundle id.
        // Only an installed copy registers itself, so a build run from
        // DerivedData never becomes the login item.
        if migration.settingsMigrated, LegacyMigration.isInstalledApp(Bundle.main.bundleURL) {
            controller.syncLaunchAtLogin()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !AppDelegate.isRunningTests else { return }
        MainActor.assumeIsolated {
            AppEnvironment.shared.controller.start()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard !AppDelegate.isRunningTests else { return }
        MainActor.assumeIsolated {
            AppEnvironment.shared.controller.stop()
        }
    }

    /// The unit-test bundle is hosted by this app; skip event monitors then.
    /// Only the environment variable xcodebuild sets for a test host. Not
    /// `NSClassFromString("XCTestCase")`: system frameworks load
    /// XCTestSupport into a normal launch, so that check turned true partway
    /// through and silently skipped `controller.start()`. Read once, so every
    /// caller sees the same answer for the whole process.
    static let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
}

@main
struct HemnoteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("Hemnote", systemImage: "note.text") {
            MenuBarContent(controller: AppEnvironment.shared.controller)
        }

        Settings {
            SettingsView(settings: AppEnvironment.shared.settings)
        }
    }
}

struct MenuBarContent: View {
    let controller: HemnoteController
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button(localized("menu.newNote")) {
            NSApp.activate()
            controller.newNote()
        }
        .keyboardShortcut("n")
        .accessibilityIdentifier("menu-new-note")

        Button(localized("menu.openNotes")) {
            controller.revealRail()
        }
        .accessibilityIdentifier("menu-open-notes")

        // Not `SettingsLink`: it does not activate an accessory app, so the
        // window opened behind whatever app was frontmost.
        Button(localized("menu.settings")) {
            SettingsWindow.show(using: openSettings)
        }
        .accessibilityIdentifier("menu-settings")

        Divider()

        Button(localized("menu.quit")) {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
        .accessibilityIdentifier("menu-quit")
    }
}

/// Locates the window SwiftUI's `Settings` scene creates.
enum SettingsWindow {
    /// SwiftUI's own identifier for the `Settings` scene's window.
    static let identifier = "com_apple_SwiftUI_Settings_window"

    @MainActor
    static func find(in windows: [NSWindow]) -> NSWindow? {
        windows.first { $0.identifier?.rawValue == identifier }
    }

    /// Opens Settings (or reuses the open window), activates Hemnote and makes
    /// the window key, so typing goes to it rather than the previous app.
    @MainActor
    static func show(using openSettings: OpenSettingsAction) {
        activateIgnoringOtherApps()
        openSettings()
        // The window exists only after `openSettings` returns, and the menu is
        // still closing; activate again and raise it on the next turn. This
        // also covers a window already open behind other apps.
        Task { @MainActor in
            activateIgnoringOtherApps()
            find(in: NSApp.windows)?.makeKeyAndOrderFront(nil)
        }
    }

    /// Cooperative `NSApp.activate()` leaves the previous app frontmost when an
    /// accessory app is activated from its menu-bar item: the window is drawn
    /// on top but gets no keyboard focus. The deprecated forced activation
    /// still takes focus; it is called through `ForcedActivation` so the
    /// deprecation does not warn on every build.
    @MainActor
    private static func activateIgnoringOtherApps() {
        (NSApp as ForcedActivation).activate(ignoringOtherApps: true)
    }
}

@MainActor
private protocol ForcedActivation {
    func activate(ignoringOtherApps flag: Bool)
}

extension NSApplication: ForcedActivation {}

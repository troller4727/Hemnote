import AppKit
import SwiftUI

/// App-wide singletons. Kept out of SwiftUI view bodies so AppKit window
/// lifecycle never depends on view updates.
@MainActor
final class AppEnvironment {
    static let shared = AppEnvironment()

    let settings: AppSettings
    let store: NoteStore
    let controller: SideNoteController

    private init() {
        settings = AppSettings()
        Localizer.shared.language = settings.language
        do {
            store = try NoteStore()
        } catch {
            NSLog("SideNote: on-disk store unavailable (\(error)); running in memory")
            guard let fallback = try? NoteStore(inMemory: true) else {
                fatalError("SideNote could not open any note store")
            }
            store = fallback
        }
        controller = SideNoteController(settings: settings, store: store)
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
    static var isRunningTests: Bool {
        NSClassFromString("XCTestCase") != nil
    }
}

@main
struct SideNoteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("SideNote", systemImage: "note.text") {
            MenuBarContent(controller: AppEnvironment.shared.controller)
        }

        Settings {
            SettingsView(settings: AppEnvironment.shared.settings)
        }
    }
}

struct MenuBarContent: View {
    let controller: SideNoteController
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
            NSApp.activate()
            openSettings()
            // The window exists only after `openSettings` returns; raise it on
            // the next turn, which also covers one already open behind others.
            Task { @MainActor in
                SettingsWindow.find(in: NSApp.windows)?.makeKeyAndOrderFront(nil)
            }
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
}

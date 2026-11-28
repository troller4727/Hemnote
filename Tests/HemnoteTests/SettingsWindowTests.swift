import AppKit
import XCTest
@testable import Hemnote

@MainActor
final class SettingsWindowTests: XCTestCase {
    func testFindsOnlyTheSettingsSceneWindow() {
        let other = NSWindow()
        let settings = NSWindow()
        settings.identifier = NSUserInterfaceItemIdentifier(SettingsWindow.identifier)
        XCTAssertNil(SettingsWindow.find(in: [other]))
        XCTAssertIdentical(SettingsWindow.find(in: [other, settings]), settings)
    }
}

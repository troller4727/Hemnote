import SwiftUI
import XCTest
@testable import SideNote

final class NoteCardShapeTests: XCTestCase {
    func testCardUsesOneRadiusOnAllFourCorners() {
        let shape = NoteCardShape.rounded
        XCTAssertEqual(shape.cornerSize.width, PanelGeometry.cornerRadius)
        XCTAssertEqual(shape.cornerSize.height, PanelGeometry.cornerRadius)
    }
}

import SwiftUI
import XCTest
@testable import Hemnote

final class NoteCardShapeTests: XCTestCase {
    func testCardUsesOneRadiusOnAllFourCorners() {
        let shape = NoteCardShape.rounded
        XCTAssertEqual(shape.cornerSize.width, PanelGeometry.cornerRadius)
        XCTAssertEqual(shape.cornerSize.height, PanelGeometry.cornerRadius)
    }
}

import Foundation
import XCTest
@testable import SideNote

/// The pure half of images: finding `![alt](src)` in the source, deciding what
/// preview conceals, and the caret arithmetic of a paste. No text view, no
/// pasteboard, no files.
final class MarkdownImageTests: XCTestCase {
    private let sample = "sidenote-attachment://11111111-1111-1111-1111-111111111111/22222222-2222-2222-2222-222222222222.png"

    // MARK: - Parsing

    func testAnImageIsOneRunFromTheBangToTheClosingParen() {
        let source = "![shot](x.png)"
        let images = MarkdownStyler.images(in: source)
        XCTAssertEqual(images.count, 1)
        XCTAssertEqual(images[0].range, NSRange(location: 0, length: 14))
        XCTAssertEqual(images[0].source, "x.png")
    }

    func testAnImageInsideALineKeepsItsSurroundings() {
        let source = "before ![a](y.png) after"
        let image = MarkdownStyler.images(in: source)[0]
        XCTAssertEqual((source as NSString).substring(with: image.range), "![a](y.png)")
        XCTAssertEqual(image.source, "y.png")
    }

    func testAnEmptyAltIsStillAnImage() {
        XCTAssertEqual(MarkdownStyler.images(in: "![](\(sample))").first?.source, sample)
    }

    func testALinkIsNotAnImage() {
        XCTAssertTrue(MarkdownStyler.images(in: "[label](https://x.test)").isEmpty)
        XCTAssertEqual(MarkdownStyler.images(in: "[a](b) ![c](d)").count, 1)
    }

    func testABangWithoutALinkIsPlainText() {
        XCTAssertTrue(MarkdownStyler.images(in: "wow! amazing").isEmpty)
        XCTAssertTrue(MarkdownStyler.images(in: "![unclosed](x").isEmpty)
        XCTAssertTrue(MarkdownStyler.images(in: "![no target]").isEmpty)
    }

    func testEveryImageOnADocumentIsFoundInOrder() {
        let source = "# Title\n\n![one](a.png)\n\ntext\n\n![two](b.png)"
        let images = MarkdownStyler.images(in: source)
        XCTAssertEqual(images.map(\.source), ["a.png", "b.png"])
        XCTAssertLessThan(images[0].range.location, images[1].range.location)
    }

    /// The whole point of a UTF-16 model: a range must survive an emoji, which
    /// is two UTF-16 units and one Character.
    func testRangesAreUTF16AndSurviveAstralCharacters() {
        let source = "🗒️📸 ![a](x.png)"
        let text = source as NSString
        let image = MarkdownStyler.images(in: source)[0]
        XCTAssertEqual(text.substring(with: image.range), "![a](x.png)")
        XCTAssertNotEqual(image.range.location, source.count, "a Character count would be wrong here")
    }

    func testAnImageInAFencedBlockIsCode() {
        let source = "```\n![a](x.png)\n```"
        XCTAssertTrue(MarkdownStyler.images(in: source).isEmpty, "source inside a fence is not markup")
    }

    // MARK: - Concealment

    private func concealedSet(_ source: String, revealing: NSRange?, hiding: Set<Int> = []) -> Set<Int> {
        var indexes: Set<Int> = []
        for range in MarkdownStyler.concealedRanges(in: source, revealing: revealing, hidingImages: hiding) {
            for index in range.location..<NSMaxRange(range) { indexes.insert(index) }
        }
        return indexes
    }

    func testALoadedImageOffTheCaretsLineIsConcealedWhole() {
        let source = "text\n![a](x.png)\n"
        let image = MarkdownStyler.images(in: source)[0]
        let concealed = concealedSet(source, revealing: NSRange(location: 0, length: 0), hiding: [image.range.location])
        for index in image.range.location..<NSMaxRange(image.range) {
            XCTAssertTrue(concealed.contains(index), "offset \(index) of the image run must be hidden")
        }
    }

    func testTheCaretsOwnImageLineStaysRawEvenWhenItLoaded() {
        let source = "text\n![a](x.png)\n"
        let image = MarkdownStyler.images(in: source)[0]
        let concealed = concealedSet(source, revealing: image.range, hiding: [image.range.location])
        for index in image.range.location..<NSMaxRange(image.range) {
            XCTAssertFalse(concealed.contains(index), "the line being edited must show its source")
        }
    }

    func testAnImageThatDidNotLoadStaysEntirelyRaw() {
        let source = "![alt](missing.png)"
        // Nothing in `hidingImages`: the view could not load a picture for it.
        let concealed = concealedSet(source, revealing: nil)
        XCTAssertTrue(concealed.isEmpty, "a broken image must read as the source it is, delimiters and all")
    }

    func testAnUnfocusedNoteConcealsItsLoadedImages() {
        let source = "![a](x.png)"
        let image = MarkdownStyler.images(in: source)[0]
        let concealed = concealedSet(source, revealing: nil, hiding: [image.range.location])
        XCTAssertEqual(concealed.count, image.range.length)
    }

    func testOtherConcealmentIsUnaffectedByImages() {
        let source = "**bold**\n![a](x.png)\n- [ ] task"
        let image = MarkdownStyler.images(in: source)[0]
        let concealed = concealedSet(source, revealing: nil, hiding: [image.range.location])
        XCTAssertTrue(concealed.contains(0), "the ** before bold is still hidden")
        XCTAssertTrue(concealed.contains(21), "the task item's bullet is still hidden")
    }

    // MARK: - Where a paste lands

    private func paste(_ text: String, _ selection: NSRange) -> (text: String, caret: Int) {
        let edit = MarkdownEditing.imageInsertion(in: text, selection: selection, source: "u")
        return ((text as NSString).replacingCharacters(in: edit.range, with: edit.replacement), edit.selection.location)
    }

    func testPastingIntoAnEmptyNoteLeavesTheCaretOnTheLineBelow() {
        let result = paste("", NSRange(location: 0, length: 0))
        XCTAssertEqual(result.text, "![](u)\n")
        XCTAssertEqual(result.caret, 7)
        XCTAssertEqual((result.text as NSString).lineRange(for: NSRange(location: result.caret, length: 0)).length, 0)
    }

    func testPastingMidLineOpensAnOwnLineForTheImage() {
        let result = paste("hello", NSRange(location: 5, length: 0))
        XCTAssertEqual(result.text, "hello\n![](u)\n")
        XCTAssertEqual(result.caret, 13)
    }

    func testPastingAtTheStartOfALineAddsNoLeadingBreak() {
        let result = paste("hello", NSRange(location: 0, length: 0))
        XCTAssertEqual(result.text, "![](u)\n\nhello")
        XCTAssertEqual(result.caret, 7, "the caret sits on the blank line, not in front of `hello`")
    }

    func testTheCaretLineIsBlankSoTheImageIsVisibleImmediately() {
        for (text, selection) in [("", NSRange(location: 0, length: 0)),
                                  ("a\n", NSRange(location: 2, length: 0)),
                                  ("a\nb", NSRange(location: 2, length: 0))] {
            let result = paste(text, selection)
            let line = (result.text as NSString).lineRange(for: NSRange(location: result.caret, length: 0))
            XCTAssertEqual(
                (result.text as NSString).substring(with: line).trimmingCharacters(in: .newlines),
                "",
                "the caret must never land on the image's own line"
            )
        }
    }

    func testPastingReplacesTheSelection() {
        let result = paste("keep DROP keep", NSRange(location: 5, length: 4))
        XCTAssertEqual(result.text, "keep \n![](u)\n\n keep")
        XCTAssertFalse(result.text.contains("DROP"))
    }

    func testTheSourceIsWrittenVerbatimIntoTheMarkdown() {
        let source = "sidenote-attachment://a/b.png"
        let edit = MarkdownEditing.imageInsertion(in: "", selection: NSRange(location: 0, length: 0), source: source)
        XCTAssertEqual(edit.replacement, "![](\(source))\n")
        XCTAssertEqual(MarkdownStyler.images(in: edit.replacement).first?.source, source)
    }

    func testAnOutOfRangeSelectionIsClampedRatherThanRaising() {
        let result = paste("ab", NSRange(location: 99, length: 40))
        XCTAssertEqual(result.text, "ab\n![](u)\n")
    }

    /// The round trip the feature actually depends on: what a paste writes is
    /// what the parser reads back.
    func testAPastedImageParsesBackOutOfTheBody() {
        let result = paste("note\n", NSRange(location: 5, length: 0))
        let image = MarkdownStyler.images(in: result.text)
        XCTAssertEqual(image.count, 1)
        XCTAssertEqual(image[0].source, "u")
    }
}

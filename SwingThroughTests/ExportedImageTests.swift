// The images that can leave the app, rendered for real and kept on the result
// bundle, so a CI run's `screens` artifact shows exactly what a golfer would share.
import SwiftUI
import XCTest
@testable import SwingThrough

final class ExportedImageTests: XCTestCase {

    private func keep(_ image: UIImage, named name: String) {
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The card is never shorter than 4:5, and grows rather than clip its last lines.
    @MainActor
    func testShareCardRendersAtFullWidthAndAtLeastFourByFive() throws {
        let demo = try XCTUnwrap(DemoData.load(), "bundled sample missing from the test host")
        let content = ShareCardContent.make(report: demo.report, dateText: "December 10, 2026")
        let image = try XCTUnwrap(ShareCardView.render(content, scale: 2))

        XCTAssertEqual(image.size.width, ShareCardView.size.width, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(image.size.height, ShareCardView.size.height - 0.5)
        XCTAssertLessThan(image.size.height, 640, "four readings and a headline shouldn't need a tall card")
        keep(image, named: "export-share-card")
    }

    /// The contact sheet comes out at the size ContactSheetLayout works out, with a still
    /// for every frame.
    @MainActor
    func testKeyFramesContactSheetRendersAtItsLayoutSize() async throws {
        let demo = try XCTUnwrap(DemoData.load(), "bundled sample missing from the test host")
        let content = KeyFrameContent.make(report: demo.report, dateText: "December 10, 2026", selection: .headline)
        XCTAssertEqual(content.frames.count, 4)

        let generator = KeyFrameLoader.generator(for: demo.videoURL)
        var stills: [Int: UIImage] = [:]
        for frame in content.frames {
            stills[frame.id] = await KeyFrameLoader.still(generator, at: frame.time)
        }
        XCTAssertEqual(stills.count, 4, "every headline frame decodes from the bundled clip")

        let aspect = Double(demo.videoSize.width / demo.videoSize.height)
        let image = try XCTUnwrap(ContactSheetView.render(content: content, stills: stills, aspect: aspect, scale: 2))
        XCTAssertEqual(Double(image.size.width), ContactSheetLayout.width, accuracy: 0.5)
        XCTAssertEqual(Double(image.size.height), ContactSheetLayout.height(count: 4, aspect: aspect), accuracy: 0.5)
        keep(image, named: "export-key-frames")
    }

    /// A finished round: both nines, marks on every hole, at least 4:5.
    @MainActor
    func testRoundCardRendersAFinishedRound() throws {
        let rounds = DemoRounds.season(now: Date(timeIntervalSince1970: 1_800_000_000))
        let finished = try XCTUnwrap(rounds.first { $0.score.isComplete })
        let content = try XCTUnwrap(RoundCardContent.make(finished, dateText: "4 December 2026"))
        XCTAssertEqual(content.rows.count, 2)
        let image = try XCTUnwrap(RoundCardView.render(content, scale: 2))

        XCTAssertEqual(image.size.width, RoundCardView.width, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(image.size.height, RoundCardView.minHeight - 0.5)
        XCTAssertLessThan(image.size.height, 640, "two nines shouldn't need a tall card")
        keep(image, named: "export-round-card")
    }

    /// A round still being played: unplayed holes are dots and part nines have no total.
    @MainActor
    func testRoundCardRendersARoundInProgress() throws {
        let rounds = DemoRounds.season(now: Date(timeIntervalSince1970: 1_800_000_000))
        let playing = try XCTUnwrap(rounds.first { !$0.score.isComplete })
        let content = try XCTUnwrap(RoundCardContent.make(playing, dateText: "8 December 2026"))
        XCTAssertEqual(content.progress, "Thru 11")
        let image = try XCTUnwrap(RoundCardView.render(content, scale: 2))

        XCTAssertEqual(image.size.width, RoundCardView.width, accuracy: 0.5)
        keep(image, named: "export-round-card-in-progress")
    }
}

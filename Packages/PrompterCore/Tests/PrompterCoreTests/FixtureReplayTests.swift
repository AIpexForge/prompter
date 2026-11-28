import Foundation
import XCTest
@testable import PrompterCore

/// Replays recorded (or hand-written) partial-result sequences and checks the cursor tracks the truth.
struct Fixture: Decodable {
    struct Event: Decodable {
        let t: Double
        let epoch: Int
        let text: String
        /// Display-word index George had actually reached (the word he is about to say next).
        let truth: Int
        /// Optional per-event limit. A re-take needs three restarted words before the highlight jumps back,
        /// so its first two events allow more lag; set 0 where the cursor must not move at all.
        let maxLag: Int?
    }
    let name: String
    let script: String
    let maxLagWords: Int
    let events: [Event]
}

final class FixtureReplayTests: XCTestCase {
    func testAllFixtures() throws {
        let dir = try XCTUnwrap(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
        XCTAssertGreaterThanOrEqual(files.count, 3, "a fixture went missing")
        for file in files {
            let fx = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: file))
            let doc = ScriptDocument(text: fx.script)
            var e = FollowEngine(script: doc)
            for ev in fx.events {
                e.ingest(transcript: ev.text, epoch: ev.epoch, at: ev.t)
                let shown = e.state.currentWord ?? doc.words.count
                XCTAssertLessThanOrEqual(abs(shown - ev.truth), ev.maxLag ?? fx.maxLagWords,
                                         "\(fx.name) t=\(ev.t): shown \(shown) truth \(ev.truth)")
            }
        }
    }
}

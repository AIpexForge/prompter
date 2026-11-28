import XCTest
@testable import PrompterCore

final class FollowEngineTests: XCTestCase {
    let doc = ScriptDocument(text: "Today I want to show you how I built a free teleprompter for my Mac.")

    func testPartialsAdvanceAndHighlight() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i", epoch: 0, at: 0.5)
        e.ingest(transcript: "today i want to", epoch: 0, at: 1.0)
        XCTAssertEqual(e.state.cursor, 4)
        XCTAssertEqual(e.state.currentWord, 4)          // "show"
        XCTAssertEqual(e.state.lookAhead, [5, 6, 7, 8]) // you how I built
        XCTAssertFalse(e.state.isPaused)
    }
    func testEpochRotationKeepsCursorAndContext() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want to show you", epoch: 0, at: 1)
        XCTAssertEqual(e.cursor, 6)
        // New task starts; first partial has only one token, previous tail provides context
        e.ingest(transcript: "how", epoch: 1, at: 1.5)
        e.ingest(transcript: "how i built", epoch: 1, at: 2)
        XCTAssertEqual(e.cursor, 9)
    }
    func testRewrittenPartialDoesNotMoveBackward() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want to show you how", epoch: 0, at: 1)
        let c = e.cursor
        e.ingest(transcript: "today I want to so you", epoch: 0, at: 1.2) // recognizer rewrites
        XCTAssertEqual(e.cursor, c)
    }
    func testPauseAfterSilence() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want", epoch: 0, at: 1.0)
        e.audioLevel(dbfs: -20, at: 1.0)
        e.audioLevel(dbfs: -60, at: 1.5)
        e.tick(at: 2.0)
        XCTAssertFalse(e.state.isPaused)
        e.tick(at: 2.3)
        XCTAssertTrue(e.state.isPaused)
        e.ingest(transcript: "today i want to show", epoch: 0, at: 2.5)
        XCTAssertFalse(e.state.isPaused)
    }
    func testManualPauseBlocksAdvance() {
        var e = FollowEngine(script: doc)
        e.setManualPause(true)
        e.ingest(transcript: "today i want to", epoch: 0, at: 1)
        XCTAssertEqual(e.cursor, 0)
        XCTAssertTrue(e.state.isPaused)
    }
    func testTimedMode() {
        var c = FollowEngine.Config(); c.wordsPerMinute = 120
        var e = FollowEngine(script: doc, mode: .timed, config: c)
        e.audioLevel(dbfs: -20, at: 0)
        e.tick(at: 0)
        e.audioLevel(dbfs: -20, at: 1)
        e.tick(at: 1.0) // 2 words
        XCTAssertEqual(e.state.currentWord, 2)
    }
    func testMoveWordsAndFinish() {
        var e = FollowEngine(script: doc, mode: .manual)
        e.moveWords(by: 3)
        XCTAssertEqual(e.state.currentWord, 3)
        e.moveWords(by: -10)
        XCTAssertEqual(e.state.currentWord, 0)
        e.moveWords(by: 100)
        XCTAssertTrue(e.state.isFinished)
        XCTAssertNil(e.state.currentWord)
    }
    func testSkipsPunctuationOnlyWordsInLookAhead() {
        let d = ScriptDocument(text: "One — two three four five")
        let e = FollowEngine(script: d)
        XCTAssertEqual(e.state.currentWord, 0)
        XCTAssertEqual(e.state.lookAhead, [2, 3, 4, 5])
    }
    func testLateResultFromFinishedEpochIsIgnored() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want to show you how", epoch: 1, at: 1)
        e.ingest(transcript: "i built a free", epoch: 2, at: 2)
        XCTAssertEqual(e.cursor, 11)
        // The finished task of epoch 1 delivers its final result after epoch 2 has started.
        e.ingest(transcript: "today i want to show you how", epoch: 1, at: 2.1)
        XCTAssertEqual(e.cursor, 11)
        e.ingest(transcript: "i built a free teleprompter", epoch: 2, at: 2.4)
        XCTAssertEqual(e.cursor, 12)
    }
    func testShrinkingPartialDoesNotMoveBackward() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want to show you how", epoch: 0, at: 1)
        XCTAssertEqual(e.cursor, 7)
        e.ingest(transcript: "today i want to show you", epoch: 0, at: 1.2)
        XCTAssertEqual(e.cursor, 7)
        e.ingest(transcript: "today i want to show", epoch: 0, at: 1.3)
        XCTAssertEqual(e.cursor, 7)
        e.ingest(transcript: "today i want to show you how i built", epoch: 0, at: 1.8)
        XCTAssertEqual(e.cursor, 9)
    }
    func testRetakeInsideOneEpochJumpsBackAfterThreeNewWords() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want to show you how i built a free", epoch: 0, at: 3)
        XCTAssertEqual(e.cursor, 11)
        e.ingest(transcript: "today i want to show you how i built a free i want", epoch: 0, at: 4)
        XCTAssertEqual(e.cursor, 11)   // two restarted words are not enough
        e.ingest(transcript: "today i want to show you how i built a free i want to", epoch: 0, at: 4.3)
        XCTAssertEqual(e.cursor, 4)    // "I want to" restarted: back to "show"
    }
    func testResetSticksUntilNewSpeech() {
        var e = FollowEngine(script: doc)
        let read = "today i want to show you how i built a free teleprompter for my"
        e.ingest(transcript: read, epoch: 0, at: 5)
        XCTAssertEqual(e.cursor, 14)
        e.reset()
        XCTAssertEqual(e.cursor, 0)
        e.ingest(transcript: read + " max", epoch: 0, at: 5.2)   // tail rewrite of words already heard
        XCTAssertEqual(e.cursor, 0)
        e.ingest(transcript: read + " max today i want", epoch: 0, at: 7)
        XCTAssertEqual(e.cursor, 3)
    }
    func testNudgeSticksUntilNewSpeech() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want to show you how i built a free teleprompter", epoch: 0, at: 5)
        XCTAssertEqual(e.cursor, 12)
        e.moveWords(by: -5)
        XCTAssertEqual(e.cursor, 7)
        e.ingest(transcript: "today i want to show you how i built a free teleprompters", epoch: 0, at: 5.2)
        XCTAssertEqual(e.cursor, 7)    // a rewrite of old words does not undo the nudge
        e.ingest(transcript: "today i want to show you how i built a free teleprompters for my", epoch: 0, at: 6)
        XCTAssertEqual(e.cursor, 14)   // new speech wins
    }
    func testLoneFirstWordAdvancesAndANudgedCursorFollowsTheNextWord() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today", epoch: 0, at: 0.4)
        XCTAssertEqual(e.cursor, 1)                    // no second word needed
        e.ingest(transcript: "today i want to show you", epoch: 0, at: 1.5)
        XCTAssertEqual(e.cursor, 6)
        e.moveWords(by: 1)                             // nudge: heard words stop counting
        XCTAssertEqual(e.cursor, 7)
        e.ingest(transcript: "today i want to show you i", epoch: 0, at: 2)
        XCTAssertEqual(e.cursor, 8)                    // the expected word "I", alone, moves on
    }
    // On-device recognition can start a fresh transcript after a pause while the same task runs on. The new,
    // shorter transcript is new speech, not a rewrite below the high-water mark (the "last sentence never moved" bug).
    let fullScript = ScriptDocument(text: "I built my own teleprompter in one weekend with Claude Code. It listens to me on device, "
                                    + "follows my voice, and stops when I stop. Here is how it works.")
    func testTranscriptRestartedAfterAPauseKeepsFollowingToTheEnd() {
        var e = FollowEngine(script: fullScript)
        e.ingest(transcript: "I built my own teleprompter in one weekend with Claude code it listens to me on device "
                 + "follows my voice and stops when I stop", epoch: 0, at: 7)
        XCTAssertEqual(e.state.currentWord, 25)             // "Here"
        e.ingest(transcript: "here", epoch: 0, at: 8.5)     // same task, transcript started over
        XCTAssertEqual(e.state.currentWord, 26)
        e.ingest(transcript: "here is how", epoch: 0, at: 8.9)
        XCTAssertEqual(e.state.currentWord, 28)
        e.ingest(transcript: "here is how it works", epoch: 0, at: 9.3)
        XCTAssertTrue(e.state.isFinished)
    }
    func testShortLastSentenceAfterARestartFinishes() {
        var e = FollowEngine(script: ScriptDocument(text: "This is the whole trick, and it works on any Mac. Try it."))
        e.ingest(transcript: "this is the whole trick and it works on any Mac", epoch: 0, at: 4)
        XCTAssertEqual(e.state.currentWord, 11)             // "Try"
        e.ingest(transcript: "try", epoch: 0, at: 5.5)
        XCTAssertEqual(e.state.currentWord, 12)
        e.ingest(transcript: "try it", epoch: 0, at: 5.8)
        XCTAssertTrue(e.state.isFinished)
    }
    func testRestartThatBeginsWithTheOldFirstWordIsStillNewSpeech() {
        var e = FollowEngine(script: ScriptDocument(text: "I built it in a weekend. I made it free for everyone."))
        e.ingest(transcript: "i built it in a weekend", epoch: 0, at: 3)
        XCTAssertEqual(e.cursor, 6)
        e.ingest(transcript: "i", epoch: 0, at: 4.5)
        XCTAssertEqual(e.cursor, 7)
        e.ingest(transcript: "i made it free", epoch: 0, at: 5)
        XCTAssertEqual(e.cursor, 10)
    }
    func testShrunkRewriteNeitherUndoesANudgeNorCountsAsARestart() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want to show you how i built a free teleprompter", epoch: 0, at: 5)
        XCTAssertEqual(e.cursor, 12)
        e.moveWords(by: -5)
        XCTAssertEqual(e.cursor, 7)
        e.ingest(transcript: "today i want to show you how i built a free", epoch: 0, at: 5.2)
        XCTAssertEqual(e.cursor, 7)    // old words, already heard: the nudge sticks
        e.ingest(transcript: "um", epoch: 0, at: 6)
        XCTAssertEqual(e.cursor, 7)    // a restarted transcript that matches nothing moves nothing
    }
    func testRewriteOfWordsHeardInManualModeIsNotARestart() {
        var e = FollowEngine(script: doc, mode: .manual)
        e.ingest(transcript: "today i want to show you how i built", epoch: 0, at: 1)
        e.setMode(.voice)
        e.ingest(transcript: "today i want to show you how i build", epoch: 0, at: 2)   // same length, rewritten
        XCTAssertEqual(e.cursor, 0)
        e.ingest(transcript: "today i want to show you", epoch: 0, at: 2.2)            // shrunk
        XCTAssertEqual(e.cursor, 0)
    }
    func testDiscardedSpeechNeverCountsLater() {
        // While a take plays back its audio reaches the mic: following is paused and, when the player closes,
        // what was heard meanwhile is thrown away, so the recorded words never move the cursor.
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want", epoch: 0, at: 1)
        e.setManualPause(true)
        e.ingest(transcript: "today i want to show you how i built", epoch: 0, at: 4)
        e.discardHeardSpeech()
        e.setManualPause(false)
        e.ingest(transcript: "today i want to show you how i build", epoch: 0, at: 6)  // late rewrite of playback
        XCTAssertEqual(e.cursor, 3)
    }
    func testRealRestartAfterANudgeIsStillFollowed() {
        var e = FollowEngine(script: fullScript)
        e.ingest(transcript: "I built my own teleprompter in one weekend with Claude code it listens to me on device "
                 + "follows my voice and stops when I stop", epoch: 0, at: 7)
        e.moveWords(by: -1)
        e.moveWords(by: 1)                                   // back and forth: cursor on "Here" again, words discarded
        XCTAssertEqual(e.state.currentWord, 25)
        e.ingest(transcript: "here is how", epoch: 0, at: 8.5)   // transcript restarted after a pause
        XCTAssertEqual(e.state.currentWord, 28)
    }
    // Going back while the recognizer restarts its transcript in the same task (review finding).
    let fullRead = "I built my own teleprompter in one weekend with Claude code it listens to me on device follows my voice "
        + "and stops when I stop here is how it works"
    func testRestartScriptThenReReadingInTheSameTaskFollows() {
        var e = FollowEngine(script: fullScript)
        e.ingest(transcript: fullRead, epoch: 0, at: 9)
        XCTAssertTrue(e.state.isFinished)
        e.reset()                                            // Restart Script (Cmd-0)
        let words = fullRead.split(separator: " ").map(String.init)
        for k in 1...6 {
            e.ingest(transcript: words.prefix(k).joined(separator: " "), epoch: 0, at: 12 + Double(k) * 0.3)
            XCTAssertEqual(e.cursor, k, "after re-reading \(k) words")
        }
    }
    func testSpokenRetakeInARestartedTranscriptJumpsBackOnTheThirdWord() {
        var e = FollowEngine(script: fullScript)
        e.ingest(transcript: "I built my own teleprompter in one weekend with", epoch: 0, at: 3)
        XCTAssertEqual(e.cursor, 9)
        e.ingest(transcript: "i", epoch: 0, at: 5)          // pause, then the sentence again from the top
        e.ingest(transcript: "i built", epoch: 0, at: 5.3)
        XCTAssertEqual(e.cursor, 9)                          // two restarted words are not a re-take yet
        e.ingest(transcript: "i built my", epoch: 0, at: 5.6)
        XCTAssertEqual(e.cursor, 3)
    }
    func testNudgeBackThenReReadingARestartedTranscriptFollows() {
        var e = FollowEngine(script: fullScript)
        e.ingest(transcript: "I built my own teleprompter in one weekend with Claude code it listens to me", epoch: 0, at: 5)
        XCTAssertEqual(e.cursor, 15)
        e.moveWords(by: -10)
        XCTAssertEqual(e.cursor, 5)                          // "in"
        e.ingest(transcript: "in", epoch: 0, at: 7)
        XCTAssertEqual(e.cursor, 6)
        e.ingest(transcript: "in one weekend", epoch: 0, at: 7.5)
        XCTAssertEqual(e.cursor, 8)
    }
    func testFirstWordRewriteWithAShortShrinkIsNotARetake() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want to show you how", epoch: 0, at: 2)
        XCTAssertEqual(e.cursor, 7)
        e.ingest(transcript: "to day i want to show", epoch: 0, at: 2.2)   // recognizer revision, not a restart
        XCTAssertEqual(e.cursor, 7)
    }
    // Re-review findings: a restart comes after a pause, and carries no context.
    func testFastRevisionThatHalvesTheTranscriptIsNotARestart() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want to show you how i built a", epoch: 0, at: 1.0)
        XCTAssertEqual(e.cursor, 10)
        e.ingest(transcript: "today i want to show", epoch: 0, at: 1.1)      // 0.1 s later: a revision
        XCTAssertEqual(e.cursor, 10)
        var r = FollowEngine(script: doc)
        r.ingest(transcript: "today i want to show you how i", epoch: 0, at: 1)
        r.reset()
        r.ingest(transcript: "today i want to", epoch: 0, at: 1.1)            // revision right after Cmd-0
        XCTAssertEqual(r.cursor, 0)
    }
    func testRetakeAfterAPauseNeverJumpsAhead() {
        var e = FollowEngine(script: fullScript)
        e.ingest(transcript: "I built my own teleprompter in one weekend with Claude code", epoch: 0, at: 3)
        e.ingest(transcript: "it listens to me on device follows my voice", epoch: 1, at: 5)
        XCTAssertEqual(e.cursor, 20)
        e.ingest(transcript: "it", epoch: 1, at: 7)          // pause, then the sentence again: "it" also occurs ahead
        XCTAssertEqual(e.cursor, 20)
        e.ingest(transcript: "it listens", epoch: 1, at: 7.3)
        XCTAssertEqual(e.cursor, 20)
        e.ingest(transcript: "it listens to", epoch: 1, at: 7.6)
        XCTAssertEqual(e.cursor, 14)                          // third restarted word: back to "me"
    }
    func testWordsSpokenWhilePausedCatchUpOnResume() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want", epoch: 0, at: 1)
        e.setManualPause(true)
        e.ingest(transcript: "today i want to show you", epoch: 0, at: 2)
        XCTAssertEqual(e.cursor, 3)
        e.setManualPause(false)
        e.ingest(transcript: "today i want to show you how", epoch: 0, at: 2.5)
        XCTAssertEqual(e.cursor, 7)
    }
    func testReadingToTheEndFinishes() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "a free teleprompter for my mac", epoch: 0, at: 1)
        XCTAssertTrue(e.state.isFinished)
        XCTAssertNil(e.state.currentWord)
        XCTAssertEqual(e.state.lookAhead, [])
        e.ingest(transcript: "a free teleprompter for my mac thanks for watching", epoch: 0, at: 2)
        XCTAssertTrue(e.state.isFinished)   // talking past the end changes nothing
    }
    func testTimedModeRunsWithoutMicLevels() {
        var c = FollowEngine.Config(); c.wordsPerMinute = 120
        var e = FollowEngine(script: doc, mode: .timed, config: c)
        e.tick(at: 0)
        e.tick(at: 2.0)   // no audioLevel calls at all: mic missing or denied
        XCTAssertEqual(e.state.currentWord, 4)
        XCTAssertFalse(e.state.isPaused)
    }
    func testTimedModePausesOnQuietMic() {
        var c = FollowEngine.Config(); c.wordsPerMinute = 120
        var e = FollowEngine(script: doc, mode: .timed, config: c)
        e.audioLevel(dbfs: -20, at: 0); e.tick(at: 0)
        e.audioLevel(dbfs: -20, at: 1); e.tick(at: 1)
        XCTAssertEqual(e.state.currentWord, 2)
        for t in stride(from: 1.1, through: 3.0, by: 0.1) { e.audioLevel(dbfs: -70, at: t); e.tick(at: t) }
        XCTAssertTrue(e.state.isPaused)
        XCTAssertEqual(e.state.currentWord, 4)   // ran for pauseAfter (1.2 s) more, then held
        e.audioLevel(dbfs: -20, at: 3.1); e.tick(at: 3.1)
        XCTAssertFalse(e.state.isPaused)
    }
    func testMoveBackSkipsPunctuationOnlyWords() {
        var e = FollowEngine(script: ScriptDocument(text: "One \u{2014} two"), mode: .manual)
        e.moveWords(by: 1)
        XCTAssertEqual(e.state.currentWord, 2)
        e.moveWords(by: -1)
        XCTAssertEqual(e.state.currentWord, 0)
    }
    func testMoveBackFromFinishedOverTrailingDash() {
        var e = FollowEngine(script: ScriptDocument(text: "end \u{2014}"), mode: .manual)
        e.moveWords(by: 1)
        XCTAssertTrue(e.state.isFinished)
        e.moveWords(by: -1)
        XCTAssertEqual(e.state.currentWord, 0)
    }
    func testModeSwitchDiscardsHeardWords() {
        var e = FollowEngine(script: doc, mode: .manual)
        e.ingest(transcript: "today i want to show you how i built", epoch: 0, at: 1)
        XCTAssertEqual(e.cursor, 0)          // manual mode does not advance
        e.setMode(.voice)
        e.ingest(transcript: "today i want to show you how i built", epoch: 0, at: 2)
        XCTAssertEqual(e.cursor, 0)          // unchanged transcript adds nothing new
        // Only the noise word is new evidence; the manual-period words must not count again.
        e.ingest(transcript: "today i want to show you how i built zebra", epoch: 0, at: 2.5)
        XCTAssertEqual(e.cursor, 0)
    }
    func testEmptyAndPunctuationOnlyScriptsAreSafe() {
        var e = FollowEngine(script: ScriptDocument(text: ""))
        e.ingest(transcript: "hello there", epoch: 0, at: 1)
        e.tick(at: 2); e.moveWords(by: 3); e.moveWords(by: -3)
        XCTAssertNil(e.state.currentWord)
        XCTAssertTrue(e.state.isFinished)
        var p = FollowEngine(script: ScriptDocument(text: "\u{2014} ... \u{2014}"), mode: .timed)
        p.tick(at: 0); p.tick(at: 3)
        XCTAssertNil(p.state.currentWord)
    }

    // MARK: Reset when a recording starts ("the teleprompter needs to reset when I start recording")

    func testResetForRecordingGoesBackToTheFirstWord() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want to show you how", epoch: 0, at: 1)
        XCTAssertEqual(e.cursor, 7)
        e.resetForRecording()
        XCTAssertEqual(e.state.cursor, 0)
        XCTAssertEqual(e.state.currentWord, 0)
        XCTAssertFalse(e.state.isFinished)
        // The scroll follows: the first row is the one pinned to the top.
        XCTAssertEqual(ReadingLine.pinnedWord(current: e.state.currentWord, wordCount: doc.words.count), 0)
    }

    func testResetForRecordingClearsAManualPause() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want", epoch: 0, at: 1)
        e.setManualPause(true)
        XCTAssertTrue(e.state.isPaused)
        e.resetForRecording()
        XCTAssertFalse(e.manualPause)
        XCTAssertFalse(e.state.isPaused)
        e.ingest(transcript: "today i", epoch: 1, at: 1.5)   // and it follows the take from the top
        XCTAssertEqual(e.cursor, 2)
    }

    func testResetForRecordingAfterTheScriptWasReadToTheEnd() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want to show you how i built a free teleprompter for my mac", epoch: 0, at: 5)
        XCTAssertTrue(e.state.isFinished)
        e.resetForRecording()
        XCTAssertFalse(e.state.isFinished)
        XCTAssertEqual(e.state.currentWord, 0)
    }

    func testWordsHeardBeforeTheRecordingAreNotEvidence() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want to show you how", epoch: 0, at: 1)
        e.resetForRecording()
        // The task from before revises its transcript and reports late: nothing moves.
        e.ingest(transcript: "today I want to so you how", epoch: 0, at: 1.2)
        e.ingest(transcript: "today i want to show you how", epoch: 0, at: 1.3)
        XCTAssertEqual(e.cursor, 0)
    }

    func testANewTaskGetsNoContextFromBeforeTheRecording() {
        var e = FollowEngine(script: doc)
        e.ingest(transcript: "today i want to show you how", epoch: 0, at: 1)
        e.resetForRecording()
        // A stray "I" in the fresh task. With "show you how" still in mind it would read as the next word of
        // the old place ("... show you how I") and throw the cursor back mid-script.
        e.ingest(transcript: "i", epoch: 1, at: 3)
        XCTAssertEqual(e.cursor, 0)
        e.ingest(transcript: "today i want", epoch: 2, at: 6)
        XCTAssertEqual(e.cursor, 3)
    }

    func testTimedModeStartsOverFromTheFirstWord() {
        var e = FollowEngine(script: doc, mode: .timed)
        e.tick(at: 0); e.tick(at: 2)   // 150 wpm: 5 words in 2 s
        XCTAssertEqual(e.cursor, 5)
        e.tick(at: 2.3)                // three quarters of the next word
        e.resetForRecording()
        XCTAssertEqual(e.cursor, 0)
        e.tick(at: 2.5)                // half a word since the reset: the earlier three quarters are gone
        XCTAssertEqual(e.cursor, 0)
    }
}

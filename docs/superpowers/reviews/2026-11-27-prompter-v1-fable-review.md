# Prompter v1 — Fable xhigh review of the spec and plan

- **Date:** 2026-11-27
- **Reviewer:** Claude Code, Fable 5.2 (xhigh), Superpowers v7.0.2 (`brainstorming` spec self-review and
  `writing-plans` plan self-review checklists)
- **Branch:** `spec/v1-design`. Docs only: no app code, no `Packages/` or `Prompter/` in the repo.
- **Result:** 13 defects fixed in the plan and spec. D1–D15 are unchanged. Two new decisions (D16, D17) need
  George's confirmation. Nothing blocks execution.

## What was reviewed

- `docs/superpowers/specs/2026-11-27-prompter-v1-design.md` (all sections) against the brainstorming spec
  self-review: placeholders, internal consistency, scope, ambiguity.
- `docs/superpowers/plans/2026-11-27-prompter-v1.md` (all 18 tasks) against the writing-plans self-review: spec
  coverage, step scan, type consistency, Review Focus, proportion.
- The PrompterCore code in Tasks 1–7 was **run**, not just read:
  - The code blocks were extracted from the plan into a throwaway directory. They matched the prototype exactly,
    and the original 43 tests passed (Swift 6.4.3, Linux).
  - Probe tests were then written for the cases a real take produces. They exposed the four engine bugs listed
    below.
  - After the fixes the suite is **64 tests, 0 failures**, run on a fresh extract of the edited plan.
  - Each new regression test was also run against the original code, where it fails. So the tests do catch the
    bugs.
- The app code in Tasks 8–16 was read for Swift 6, AppKit, AVFoundation and Speech mistakes. Every app code block
  in the edited plan passes `swiftc -parse`. **It has still not been compiled against the macOS SDK** (the box is
  Linux), so the first build on the Mac may need small fixes.

## Issues found

### Fix applied

| # | Issue | How it was found | Fix |
|---|---|---|---|
| 1 | **A one-paragraph script never scrolled.** The view scrolled when the current *paragraph* changed. A Short pasted as one paragraph (like the built-in sample) is one paragraph, so the highlight ran off the bottom of the panel. | Reading Task 15 against spec §7.5 | The view now lays out one view per word with a wrapping layout and scrolls when the current word moves to a new row. The wrapping maths (`FlowMath`) are in PrompterCore with 4 tests. Each word keeps the width of its bold form, so rows don't re-wrap as the highlight moves. |
| 2 | **A late result from a finished recognition task pulled the highlight back.** When a task is replaced, the old one still delivers its final result. The engine treated it as a new task and jumped back (cursor 11 → 7 in the probe). | Probe test | The engine ignores results for an older epoch; `SpeechFollower` drops them too. Test + fixture. |
| 3 | **A shrinking partial result walked the highlight backwards** (7 → 6 → 5). The recogniser often shortens a partial before extending it. | Probe test | The engine keeps a high-water mark per epoch; only tokens past it can move the cursor. This is what spec §7.6 already promised ("only looks at new tokens") but the code didn't do. Test + fixture. |
| 4 | **"Restart Script" and ↑/↓ didn't stick.** The next rewrite of words already heard put the cursor back (reset at 24 stayed at 24). | Probe test | A manual move discards the words already heard. New speech still decides where the cursor goes. 2 tests. |
| 5 | **Timed mode never moved without mic levels.** Timed scroll is the fallback for when voice isn't available, but with no mic (or mic permission denied) it stayed paused forever. | Probe test | Timed mode waits on a quiet mic only while level readings are arriving. 2 tests. See D16. |
| 6 | **A re-take could be triggered by old words.** Three already-used context words plus one new word could count as a "run of 3" and jump back. | Reading the aligner | The run of 3 must be newly spoken words (`newTokens` parameter). 3 aligner tests. |
| 7 | **The "no network" guard could not see a web URL.** It cut each line at the first `//` to skip comments, which also cut `https://…` before the check ran. A `URL(string: "https://…")` in code passed the test. It also passed silently if it found no files. | Reproduced on Linux | It now checks `http:` / `https:` and more APIs (`URLRequest`, `WKWebView`, `import Network`, …), fails if no source files are found, and has a self-test that proves it catches a URL in code but allows a comment and the System Settings link. |
| 8 | **Thin black line down the vertical copy.** The crop width is rounded to an even pixel (606 at 1080p), and the scale came from the height only, leaving about 3 px uncovered at 1080p and 1 px at 4K. | Arithmetic on `CropMath` | `CropMath.placement` scales to fill and centres. 2 tests over five source sizes. |
| 9 | **The default mic could be the iPhone's.** Every non-built-in mic was "external", first one wins. With the iPhone as the camera its mic is in the list too, so it could beat the DJI receiver. | Reading Task 10 against spec §7.1 | Mics are sorted by transport type: USB, built-in, other. Default order is saved → USB → built-in → first. 7 tests. |
| 10 | **Look-ahead words weren't visibly highlighted.** They were 100% white next to 85% white. "Next few words visibly highlighted" is a must-have. | Reading Task 15 against the brief | With one view per word, look-ahead words now get the tinted background the spec describes. |
| 11 | **Spec and plan disagreed** on the module list (`TimedScroller`, `CountdownView`), the `FollowState` fields, the silence-restart rule, where the crop and file-name tests live, the missing recording timer and "— end —" marker. | Spec/plan cross-read | The spec now says what the plan does; the timer and end marker were added to the plan. |
| 12 | **Smaller plan defects.** (a) Task 9 told the implementer to comment out a test class until Task 10. (b) Task 6's "see it catch a regression" step did not fail on the original fixture (verified). (c) Task 11's smoke code mutated a captured `var` in a `@Sendable` closure, a Swift 6 error. (d) The stop-at-end timer was scheduled ten times a second. (e) Moving a Settings slider reset the script to the start. (f) The audio replay buffer was sized by count, not duration. (g) `Base.xcconfig` claimed a fallback to ad-hoc signing that doesn't happen. (h) The selected device disappearing was not handled. (i) An unused variable warning in `Normalizer`. | Reading + running | All fixed in the tasks they belong to. |
| 13 | **The plan had no Review Focus section** (required by the writing-plans header) and its fixture named a re-take it didn't contain. | Checklist | Added the section with five failure modes, each tied to a named test. Added a second fixture with a real re-take. |

### Leftover (not fixed; each has a manual check and a stated fallback in the plan)

These could not be confirmed on Linux. Rather than change code blind, each task's manual step now checks for it and
says exactly what to do if it shows up.

| # | Leftover | Where it is checked |
|---|---|---|
| L1 | Tasks 8–16 have never been compiled against the macOS SDK. Expect small Swift 6 concurrency or API fixes on the first build. | Every app task's `make test` |
| L2 | Space and ↑/↓ are menu shortcuts with no modifier. They may fire while typing in the script editor. | Task 16 Step 5 (fallback: a local key monitor) |
| L3 | The preview may not be mirrored, because the preview layer has no connection yet when the view is made. | Task 16 Step 5 (fallback: flip the view) |
| L4 | Dragging the panel by its background may not work through the SwiftUI scroll view. | Task 15 Step 3 (fallback: `WindowDragGesture`) |
| L5 | The session may replace the chosen camera format, and the movie's audio may not be AAC 48 kHz by default. | Task 11 Step 3 (fallbacks given) |
| L6 | The test bundle may fail to load with ad-hoc signing under the Hardened Runtime. | Task 8 Step 4 (see Flagged below) |
| L7 | Matching is loose for 4-letter words: "when/then", "that/what", "your/four" count as matches. Two in a row are needed to move the cursor, so the risk is low. | Task 18 Step 3 tunes thresholds against a real take |
| L8 | One long unique word said off-script can pull the cursor up to 12 words ahead. It recovers after three on-script words. | Task 18 Step 3 |
| L9 | If the DJI receiver is plugged in *after* launch, George picks it once in the mic picker. It is not auto-selected. | Documented in spec §7.1 |
| L10 | A numbered list in an imported `.md` keeps its "1." as a word. | Not checked; edit the script |
| L11 | The plan is several times longer than the spec because it carries full code. The checklist discourages that; the brief asks for full code. | Noted in the plan's self-review |
| L12 | `/workspace/prompter-notes/gen_plan.py` and the prototypes there no longer match the plan, which was edited directly. Don't regenerate the plan from them. | For PSE |

## Spec and plan changes

**Spec**

- Header: status is now "Approved" (George, 2026-11-27, 9:45 PM ET). The expired-login process note is replaced by
  a Review subsection.
- §3, §7.6: Timed scroll waits while the mic is quiet (D16).
- §6: module list matches the plan.
- §7.1: mic default order and what happens when the selected device disconnects.
- §7.3: scale to fill.
- §7.4, §7.5: one view per word, scroll by row, fixed word width, trackpad scrolling moves the text (D17).
- §7.6: restart rule (2.5 s silence once the task is 10 s old), late results, high-water mark, re-take needs three
  new words, `FollowState` fields, manual moves.
- §10: test list and guard description.
- §13: retitled "Decisions"; D1–D15 marked approved and locked; D16 and D17 added.

**Plan** (still 18 tasks, same numbering)

- Header: Review line, Review Focus section, D16/D17 in Global Constraints, test count 43 → 64.
- Task 1: unused variable removed.
- Task 4: `align(…, newTokens:)`, `Result.unusedTail`, `Config.retakeRun`; 5 new tests.
- Task 5: stale-epoch guard, high-water mark, manual moves discard heard words, timed mode without mic;
  10 new tests.
- Task 6: second fixture `retake-and-rewrites.json`, optional per-event `maxLag`, a mutation check that really
  fails.
- Task 7: `CropMath.placement`, new `FlowMath`; 6 new tests.
- Task 8: guard test rewritten with a self-test; `make adhoc-test`; signing comment corrected.
- Task 9/10: `DeviceDefaultsTests` moved to Task 10 as its own file (now test-first); mic kinds; `onChange`.
- Task 11: Swift 6-safe smoke code; checks for codec, sample rate and frame size.
- Task 12: uses `CropMath.placement`.
- Task 14: results from replaced tasks dropped; replay buffer kept by duration.
- Task 15: `PrompterView` rewritten (`WordView`, `FlowLayout`, `WordAnchor`, `RecordingBadge`); `AppState` gains
  `settingsChanged()`, `recordingStartedAt`, device-loss handling, stop-at-end once.
- Task 16: Settings no longer reset the script; timer in the main window; extra manual checks.
- Task 17: transcript-dump code written out in full; three acceptance items added.
- Task 18: how to start the app with the dump on (`open --env`, so permissions stay with Prompter).
- Footer self-review rerun.

## Flagged (would change an approved decision)

One item, **not applied as a change**:

- **D8 (Hardened Runtime on).** With ad-hoc signing, a hardened app can refuse to load the unit-test bundle. Task 8
  Step 4 now says: *if* that error appears, turn the Hardened Runtime off for the **Debug** configuration only.
  Release, the build George runs, keeps it on, so D8 holds as approved for the app he uses. It is listed here
  because it touches D8's wording. If George would rather keep it on everywhere, the alternative is to always sign
  tests with his Development identity (`make test`, not `make adhoc-test`).

Nothing else in D1–D15 is affected.

## Decisions for George to confirm

| # | Choice made | Alternatives | Why |
|---|---|---|---|
| D16 | **Timed scroll waits while the mic is quiet** (after the same 1.2 s as Voice mode) and runs while George talks. With no mic it runs at the set words-per-minute without waiting. | Always run at a fixed rate, mic or not. | It starts when he starts and doesn't run away during a pause. The first draft already behaved this way but stalled forever with no mic; that part is fixed. Switching to the alternative is a one-line change in `FollowEngine.autoPaused`. |
| D17 | **Trackpad scrolling moves the text, not the cursor.** The next spoken word, or ↑/↓, brings the view back. | Make scrolling move the cursor (custom scroll-event handling in the panel). | The approved spec said scrolling "moves the cursor by hand", but the plan never implemented it. The plain scroll view needs no extra code, so there is less to go wrong this weekend. ↑/↓ and Restart Script still move the cursor. |

## Blockers

None. Things George's Mac needs before Task 8, none of them new: Xcode 16.3 or later, `brew install xcodegen`,
`Config/Local.xcconfig` with his team ID (never committed), and Dictation enabled once so the on-device speech
model is downloaded.

## Confirmation

D1–D15 are left exactly as George approved them: clean-room build without `morluto/rea`, the name, repo and bundle
ID, landscape master plus 9:16 copy, 30 fps HEVC/AAC `.mov`, the save folder and file names, Apple Development
signing, `SFSpeechRecognizer` on-device only, Hardened Runtime on with no sandbox and no network entitlement,
XcodeGen and `make`, the look-ahead/pause/reading-line/font/highlight defaults, the Carbon global hotkeys, the
520×160 panel at `.statusBar` level with hover-to-pause, building on George's Mac, one autosaved script, and
rehearsal mode.

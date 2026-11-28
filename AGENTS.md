# AGENTS.md

A guide for coding agents (and people) changing this repo. It explains how the code is put together, how to build
and test it, and the mistakes that already cost a Mac build. `README.md` is the user-facing description; read it
first if you do not know what the app does.

Prompter is a private project (AIpexForge/prompter): a free, local-only macOS teleprompter and camera recorder for
George Sapp's vertical Shorts. Target: macOS 15+, Apple Silicon, Swift 6.

## Architecture

There are two halves, and the split decides where new code goes.

**`Packages/PrompterCore`** is a Swift package with no dependencies beyond Foundation (and CoreGraphics types where
noted below). It holds everything that can be decided without the macOS SDK:

| File | What it decides |
| --- | --- |
| `ScriptDocument`, `Normalizer`, `TokenSimilarity` | Parsing a script into display words and spoken tokens; fuzzy token matching |
| `Aligner`, `FollowEngine` | Where the reading cursor is, from partial transcripts, mic level, time and manual moves. A value type fed with explicit timestamps |
| `FlowMath`, `ReadingLine` | Word wrapping, and which row is pinned to the top of the panel |
| `AntiFlicker`, `RecordedAudio` | Camera format and frame rate for the mains frequency; the take's audio format; checks of a finished take |
| `CropMath`, `FileNaming`, `TakePreview` | The 9:16 crop, take file names, which file the preview plays and when it opens |
| `PanelPlacement`, `LevelBallistics` | Saving and restoring the panel's frame across displays; level-meter smoothing |

It builds and tests with `swift test` on Linux and on macOS.

**`Prompter/`** is the app target: SwiftUI + AppKit + AVFoundation + AVKit + Speech + Carbon (global hotkeys). It
only builds on a Mac. It is deliberately thin: `AppState` (main actor, `@Observable`) owns the settings, the
`FollowEngine`, the `CaptureController` (one `AVCaptureSession` for camera, mic, movie file output and a 16 kHz
audio tap) and the `SpeechFollower` (on-device `SFSpeechRecognizer`, rotated in tasks called epochs). Views read
`AppState`; `PrompterPanel` is the floating `NSPanel` that hosts `PrompterView`.

Rule: **put new logic in PrompterCore whenever it can be tested without the macOS SDK**, and keep the app code to
calling it. That is what makes most of the behaviour testable from a Linux box, and it is where the bugs have been
cheap to find. `AntiFlicker.chooseFormat`, for example, takes plain structs that mirror `AVCaptureDevice.Format`;
`CaptureController` only translates.

Data flow while reading: mic buffer -> `CaptureController` audio tap -> `SpeechFollower` (recognition request and
level) -> transcript on the main actor -> `FollowEngine.ingest` -> `AppState.followState` -> `PrompterView`
highlights the word and pins its row (`ReadingLine`).

## Building and testing

On Linux (no Xcode, no macOS SDK):

```
source ~/.local/share/swiftly/env.sh
swift test --package-path Packages/PrompterCore
```

Local helper scripts may exist under `.superpowers/sdd/` (not tracked by git, so they may be missing). The idea is
worth repeating if they are: `swiftc -parse` every file under `Prompter/` and `PrompterTests/`; run the
pure-Foundation source guards (`NoNetworkTests`, `AVKitGuardTests`) in a scratch SwiftPM package against a copy of
the sources; typecheck the Foundation-only app files (`AppState`, `AppSettings`) against small stubs and the real
PrompterCore module.

On a Mac:

```
make core-test     # PrompterCore only
make adhoc-test    # core + app tests, signed ad hoc
make adhoc         # Release build, signed ad hoc
make test          # same tests with the Development identity; needs Config/Local.xcconfig
```

**Never claim that an app file compiles, or that app behaviour works, from Linux.** A parse check and a stub
typecheck are not a build. Say exactly which checks ran, and list what only the Mac can show. Camera, speech,
scrolling, signing and the preview player can only be verified by running the app; `docs/ACCEPTANCE.md` is the
checklist for that, and a change to user-visible behaviour should add or update a line there.

## Conventions

- Swift 6 language mode, strict concurrency. No third-party dependencies.
- No network, no telemetry, no analytics, anywhere in the app. Speech recognition must stay on-device.
- Test-driven for logic: write the failing test first, watch it fail, then write the code. For a bug, the test
  reproduces the bug.
- Two guard tests must stay green. They scan the sources as text, so they also run on Linux:
  - `PrompterTests/NoNetworkTests`: no networking APIs or web URLs in app or core sources.
  - `PrompterTests/AVKitGuardTests`: no SwiftUI `VideoPlayer`, no file that imports AVKit together with SwiftUI,
    and `project.yml` links `AVKit.framework` by name (see gotcha 1).
- Any new AppKit / AVFoundation / SwiftUI call must exist on macOS 15. Many AVFoundation capture APIs are iOS
  only; check before you use one (see gotcha 2).
- Never print or commit a Development Team ID, a certificate name or any credential. `Config/Local.xcconfig` is
  git-ignored for that reason.
- Comments say why, not what. Commit bodies for fixes state the root cause and the evidence.

## Workflow

The project uses the Superpowers skills: `brainstorming` -> `writing-plans` -> `subagent-driven-development` (or
`executing-plans`), with `systematic-debugging` for bugs (root cause before any fix) and
`test-driven-development` for logic.

- Specs: `docs/superpowers/specs/`. The approved v1 design is `2026-11-27-prompter-v1-design.md`. Decisions D1 to
  D15 are locked; D16 and D17 were added in review. Later changes on George's feedback are noted in place (for
  example §7.5: the current row is pinned to the top of the panel, not 30% down).
- Plans: `docs/superpowers/plans/`. Reviews: `docs/superpowers/reviews/`.

## Branches

- Work on feature branches. Open a pull request to **`master`** (not `main`).
- Never push `master` or `main` directly. Never make the repo public.
- `spec/v1-design` is the reviewed spec and plan snapshot. Leave it alone.

## Gotchas we actually hit

Each of these passed every Linux check and failed on the Mac.

### 1. The app aborted when the take preview opened (AVKit not linked)

SwiftUI's `VideoPlayer` lives in the `_AVKit_SwiftUI` overlay, and its view class is a Swift subclass of AVKit's
Objective-C `AVPlayerView`. The app used nothing else from AVKit, so no AVKit symbol was referenced and the linker
dropped the auto-linked `AVKit.framework`. At run time the class was missing, and the first preview after Stop
aborted in `getSuperclassMetadata` ("failed to demangle superclass of VideoPlayerView", Apple bug FB8928032). It
only happens when the app is started from Finder or with `open`; under the Xcode debugger AVKit is loaded anyway,
so it looks fine there.

What the code does now: `TakePlayerNSView` (AppKit + AVKit, no SwiftUI import) wraps `AVPlayerView`;
`TakePreviewSheet` shows it through its own `NSViewRepresentable` and does not import AVKit; `project.yml` lists
`sdk: AVKit.framework`. Do not bring `VideoPlayer` back, and keep `AVKitGuardTests`. Test anything that touches the
preview with a build started by `open`.

### 2. iOS-only AVFoundation

`AVCaptureSession.Preset.inputPriority` and `AVCaptureMovieFileOutput.availableVideoCodecTypes` do not exist on
macOS. So do custom exposure, ISO and `activeMaxExposureDuration`: on a Mac an app cannot set a camera's exposure
time.

What follows from that:

- On macOS the session only leaves a custom `activeFormat` and frame rate alone while the device is locked for
  configuration. `CaptureController` locks the camera when it sets the format and keeps it locked for as long as
  that camera is the session's input (it unlocks at the next configure). Do not "tidy up" by unlocking after
  `startRunning()`.
- HEVC is set directly on the movie output's video connection.
- Anti-flicker is frame rate only: `AntiFlicker` picks a rate that divides the lights' flicker frequency, and the
  UI says "frame rate only". The exposure maths in `AntiFlicker` are tested but not applied.

### 3. CGRect members missing on macOS

In a file that only has `import Foundation`, macOS exposes the C `CGRect` without the Swift overlay: no `minX`, no
`intersection`, no `CGRect(x:y:width:height:)`. Linux Foundation has those members, so the tests passed on Linux
and the Mac build failed. PrompterCore files that use them start with:

```swift
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
```

### 4. The take's audio came out at 16 kHz mono

The speech tap (`AVCaptureAudioDataOutput`) asks for 16 kHz mono float, which is what the recognizer wants. The
movie output had no audio settings of its own, and the recorded file took over the tap's format: AAC 16 kHz mono
at 46 kbit/s. `CaptureController` now calls `setOutputSettings` on the movie output's audio connection on every
configure (AAC, 48 kHz, mono or stereo like the mic; the numbers are in `RecordedAudio`). Keep the two apart: the
movie connection is always set explicitly, and the speech tap stays at 16 kHz.

### Also worth knowing

- **The camera can report one frame rate and deliver another.** The first Mac take was 25 fps although 30 was set,
  and under 60 Hz lights that rolls a band through the picture five times a second. The cause was not found from
  the Linux side. `CaptureController` reads the rate back after start, two seconds later and at take start, and
  `TakeInspector` checks the finished file; a wrong rate or a 16 kHz audio track shows up in the banner. When you
  change capture code, keep those checks, and look at the file (`ffprobe`), not only at what the device says.
- **Recording resets the prompter.** `AppState.startCountdown()` calls `FollowEngine.resetForRecording()` once,
  when Record is pressed. Words heard before that are neither evidence nor context; a test shows why (a stray
  word in the new task used to throw the cursor back to the old place).
- **Transcripts are messy.** The recognizer rewrites partial results, restarts its transcript after a pause inside
  the same task, and reports late from a task that was already replaced. `FollowEngineTests` and the fixtures under
  `Tests/PrompterCoreTests/Fixtures` cover those cases; add a fixture when you see a new one
  (`PROMPTER_DUMP_TRANSCRIPT=1`, see the README).
- **Ad hoc signing and Hardened Runtime.** An ad hoc build may fail to load the test bundle with Hardened Runtime
  on. If that happens, turn it off for Debug only. Ad hoc rebuilds also make macOS ask for camera, mic and speech
  again.
- **Continuity Camera** needs `NSCameraUseContinuityCameraDeviceType` in Info.plist (it is in `project.yml`). An
  iPhone decides its own exposure and may not honor a requested frame rate.
- **Hover pauses following** (a setting). A hover whose end is never reported would pause the prompter for good,
  so `AppState` checks the pointer against the panel's frame on its 0.1 s tick.
- **Objective-C exceptions cannot be caught in Swift.** A frame duration the camera does not list, or an output
  settings dictionary AVFoundation refuses, aborts the app at configure, which is at launch. Only set durations
  taken from the format's own ranges, and keep settings dictionaries to the documented keys.

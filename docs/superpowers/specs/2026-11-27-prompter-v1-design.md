# Prompter v1 — Design Spec

- **Date:** 2026-11-27
- **Status:** Approved. George approved this spec and decisions D1–D15 on 2026-11-27 at 9:45 PM ET. No app code has
  been written yet. The PrompterCore logic in the plan was prototyped, and its 64 unit tests pass with `swift test`
  (Swift 6.4.3, Linux).
- **Owner:** George Sapp (@shipwithgeorge). Written by PSE using the Superpowers `brainstorming` and `writing-plans`
  skills (v7.0.2), then reviewed in Claude Code (see Review below).
- **Repo:** private `AIpexForge/prompter`. Never made public. Work happens on feature branches only.

### Review

- **Date:** 2026-11-27. **Reviewer:** Claude Code on Fable 5.2 (xhigh) with Superpowers v7.0.2, using the
  `brainstorming` spec self-review and the `writing-plans` plan self-review. This is the review George's standing
  rule asks for; it replaces the earlier note that the skills had been run outside Claude Code.
- **Decisions D1–D15 are unchanged.** Two new decisions, D16 and D17, are in §13 for George to confirm.
- **What changed in this spec:**
  - §6: the module list now matches the plan (`CropMath` and `FlowMath` added, timed scrolling lives in
    `FollowEngine`).
  - §7.1: the default mic is a USB mic first, so the iPhone's own mic is never picked over the DJI receiver.
  - §7.3: the vertical copy is scaled to fill 1080×1920, so no black line is left at an edge.
  - §7.4 and §7.5: the script is laid out one view per word and scrolls a row at a time, so a script pasted as one
    paragraph scrolls. Trackpad scrolling moves the text, not the cursor (D17).
  - §7.6: the rules for rewritten partial results, late results from a finished task, re-takes, manual moves and
    Timed mode now say exactly what the engine does (D16 for Timed mode). `FollowState` matches the code.
  - §10: the test list matches the plan, and the "no network" guard is described as it now works.
- **Full report:** `docs/superpowers/reviews/2026-11-27-prompter-v1-fable-review.md`.

## 1. Goal

George needs a free macOS app he builds himself that does two things at once:

1. It records him on camera, with his chosen microphone, to a movie file.
2. It shows his script in a small floating window right under the camera. The script follows his voice: the
   current word is highlighted, the next few words are highlighted ahead of it, and scrolling stops when he stops.

The app replaces Moody ($39, https://moodyteleprompter.com/) for one job: filming YouTube Shorts and other vertical
clips under 30 seconds for @shipwithgeorge. **Success means George can film usable Shorts with it this weekend
(Nov 28–29, 2026).**

### Success criteria (v1 acceptance)

1. George picks the iPhone 17 Pro (Continuity Camera) or the MacBook camera, and the DJI Mic 3 receiver or the
   built-in mic. He presses ⌘R, sees a 3-2-1 countdown, records a 30 s take, and gets a `.mov` file that plays in
   QuickTime with clean audio from the chosen mic.
2. The vertical 9:16 copy of the take is in the same folder, ready to upload as a Short.
3. While he reads a pasted ~80-word script at a normal pace, the highlight stays within about 2 words of his
   voice. Scrolling stops within about 1.5 s of him going quiet and picks up again when he speaks.
4. A few misrecognised words, or one skipped or repeated phrase, don't lose his place. If he starts a sentence
   again, the highlight jumps back to it.
5. The script window opens just under the notch, can be dragged and resized anywhere, and stays on top of other
   apps, full-screen apps and other Spaces.
6. Nothing ever goes over the network.

## 2. Starting point: `morluto/rea`

George suggested https://github.com/morluto/rea as a base or a reference. PSE checked it on 2026-11-27:

- It is **REA, "Reverse Engineer Anything"**. It is an MIT-licensed set of MCP and agent tools for reverse-engineering
  binaries and apps (Hopper, Ghidra and IDA bridges, JS and .NET analysis). It is mostly TypeScript, and the small
  amount of Swift in it is native bridge and test code.
- **It has no teleprompter, camera, recording or speech code.** Nothing in it can serve as a base for this app.
- Its MIT licence would allow reuse, so the licence is not the problem. The problem is that it has nothing relevant
  to reuse.
- The only way it could be used here is to **reverse-engineer Moody's binary**. **We recommend against that.** Moody
  is a paid, proprietary app, and its licence very likely forbids decompiling it. It also isn't needed: every feature
  we want maps onto public, documented Apple APIs (AVFoundation, Speech, AppKit).

**Decision:** we build it clean-room from Moody's *public* feature list only, and REA is not used. (See D1.)

## 3. Scope

### In v1 (must-haves)
- **Recording:** camera + mic to a `.mov` file, with a live preview, camera and mic pickers, hot-plug, and the last
  devices used remembered.
- **Cameras:** iPhone 17 Pro via Continuity Camera, the MacBook's built-in camera, and any other external/USB camera
  that shows up.
- **Microphones:** DJI Mic 3 USB-C receiver (a USB audio device), the built-in mic, and any other input.
- **Vertical copy:** after each take, the app automatically writes a 9:16 centre-cropped copy for Shorts (D3).
- **Floating script window:** an NSPanel that is borderless, rounded, and dark, defaults to just under the notch,
  can be moved and resized, and keeps its frame between launches. It stays on top across Spaces and full-screen
  apps. `sharingType = .none` is set as a best-effort hide (see §7.4 for the caveat).
- **Speech following:** on-device speech recognition and fuzzy alignment drive the current-word and look-ahead
  highlights and the auto-scroll, which stops when George does.

### In v1 (cheap nice-to-haves, included)
- Paste a script, or import a `.txt` or `.md` file (Markdown symbols are stripped). Script editor in the main window.
- Font size, text colour, highlight colour and background opacity, all in Settings.
- Keyboard shortcuts:
  - Inside the app: ⌘R start/stop recording, Space pause/resume following, ↑/↓ nudge the script by a line.
  - Global (work even when Prompter isn't the active app): ⌃⌥⌘R start/stop, ⌃⌥⌘P pause.
- Countdown before recording: 3 s, which can be changed to 0, 3 or 5.
- Manual fallback: scroll with the trackpad over the script, or switch to a "Timed scroll" mode at a fixed
  words-per-minute rate, for when speech recognition isn't available. Timed scroll waits while the mic is quiet
  (D16).
- A small level meter (Moody's "voice beam") in the script window, so George can see the mic is live.

### Out of scope for v1 (explicit)
- Screen recording; an iPhone remote app; cues and sections with jump-to; several scripts or a library (v1 keeps one
  current script, autosaved); in-app trimming and editing; burned-in captions; uploading anywhere; Intel Macs;
  macOS 14 and older; localisation (English only, en-US speech); App Store or notarized distribution; a true DRM-style
  hide from screen capture.

## 4. Platform and constraints

- macOS 15.0 or later (deployment target 15.0), Apple Silicon (arm64 only). Built on George's MacBook Pro.
- Swift 6 language mode, SwiftUI for the main window and settings, and AppKit for the floating panel (NSPanel +
  NSHostingView) and global hotkeys. Frameworks: AVFoundation, Speech, Carbon (for `RegisterEventHotKey`), and
  CoreImage (crop export).
- **No third-party dependencies at all.** Local only: no network calls, no analytics, no crash reporters, no
  accounts. The app is not sandboxed, has no network entitlement, and the plan includes a test that checks the
  source never uses the network.

## 5. Approaches considered

| | Approach | Pros | Cons |
|---|---|---|---|
| **A (chosen)** | Native Swift app: SwiftUI + AppKit + AVFoundation + Speech. The pure logic sits in a Foundation-only Swift package. | Full access to Continuity Camera, NSPanel levels, `sharingType` and on-device speech. Small and fast. The logic can be tested on Linux too. | Building it needs a Mac with Xcode. |
| B | Fork an open-source teleprompter (several small MIT Swift prompters exist, e.g. notch-prompter clones). | Could be quicker for the window. | None we know of records camera video or follows speech the way we need, so we'd end up rewriting most of it. We'd also have to check each one's licence and code quality. |
| C | Electron or Tauri plus a web speech API. | Web UI is familiar. | Continuity Camera support is poor, the hide flag doesn't work on macOS 15 anyway, the bundle is heavy, and Web Speech isn't guaranteed to run on-device. |

We chose A. It is the only one that meets "local only" and "Continuity Camera + external mic" cleanly.

## 6. Architecture

```
Prompter.xcodeproj (generated by XcodeGen from project.yml)
├── App target "Prompter" (macOS app, SwiftUI lifecycle, AppKit where needed)
│   ├── App/        PrompterApp, AppState (@Observable, @MainActor), AppSettings (UserDefaults-backed)
│   ├── Capture/    DeviceCatalog, CaptureController (AVCaptureSession), VerticalExporter, Permissions
│   ├── Speech/     SpeechFollower (SFSpeechRecognizer driver; feeds PrompterCore)
│   ├── Prompter/   PrompterPanel (NSPanel), PrompterView (SwiftUI), NotchGeometry
│   ├── UI/         MainView (preview, pickers, script editor, record button, countdown), SettingsView
│   ├── Input/      HotKeys (Carbon RegisterEventHotKey wrapper)
│   └── Resources/  Info.plist, Prompter.entitlements, Assets
└── Swift package "PrompterCore" (Packages/PrompterCore; Foundation only; builds on macOS AND Linux)
    ├── ScriptDocument   parse raw text/markdown -> [ScriptToken] (display text + normalized form + range)
    ├── Normalizer       lowercase, strip punctuation/apostrophes, number words <-> digits, simple stemming
    ├── TokenSimilarity  normalized Levenshtein + prefix rule -> 0...1
    ├── Aligner          hypothesis tokens + cursor -> new cursor (bounded local alignment)
    ├── FollowEngine     state machine: cursor, highlight window, pause detection, task-restart bookkeeping,
    │                    and the timed (WPM) and manual modes
    ├── CropMath         9:16 crop rect and its placement in the 1080×1920 frame
    ├── FlowMath         word-wrap positions for the script view
    └── FileNaming       take file names
```

**Why a separate package:** the risky part, following speech, is pure logic. If it's Foundation-only it can be
tested with `swift test` on George's Mac and on PSE's Linux box (which can't build the app), using fixture
transcripts that include real misrecognitions. The app target is thin glue around it.

### 6.1 Data flow

```
                 ┌──────────── AVCaptureSession (one session, one mic open) ─────────────┐
 Camera device ─▶│ AVCaptureDeviceInput(video) ─┬─▶ AVCaptureVideoPreviewLayer (preview) │
                 │                              └─▶ AVCaptureMovieFileOutput ──▶ take.mov ─┼─▶ VerticalExporter ─▶ take-vertical.mov
 Mic device ────▶│ AVCaptureDeviceInput(audio) ─┬─▶ AVCaptureMovieFileOutput (audio track)│
                 │                              └─▶ AVCaptureAudioDataOutput (16k mono)   │
                 └──────────────────────────────────────────────┬──────────────────────────┘
                                                                ▼ CMSampleBuffer
                          SpeechFollower: SFSpeechAudioBufferRecognitionRequest.appendAudioSampleBuffer
                                                                ▼ partial transcripts (+ RMS level)
                          PrompterCore.FollowEngine ──▶ FollowState{cursor, highlight, paused}
                                                                ▼ @MainActor
                                                     PrompterView (highlight + scroll)
```

- **One capture session owns the mic**, so we never open the DJI receiver twice. `AVCaptureAudioDataOutput` taps
  the same audio for speech recognition and the level meter. macOS allows a movie file output and data outputs on
  the same session. If that ever fails on George's setup, the fallback (R2) is to replace the movie file output with
  `AVAssetWriter` fed by video and audio data outputs.
- **Speech follows whenever the panel is in "Follow" mode and the session is running**, not only while recording,
  so George can rehearse. Recording and following are independent toggles.

## 7. Components

### 7.1 Devices (DeviceCatalog)
- Video: `AVCaptureDevice.DiscoverySession(deviceTypes: [.continuityCamera, .builtInWideAngleCamera, .external],
  mediaType: .video, position: .unspecified)`.
- Audio: `DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, ...)`. The DJI Mic 3 receiver
  shows up as an external/USB audio device.
- **Info.plist `NSCameraUseContinuityCameraDeviceType = YES` is required.** Without it, macOS doesn't list Continuity
  Camera devices for the app.
- The catalog watches `AVCaptureDevice.wasConnectedNotification` and `wasDisconnectedNotification` (and KVO on
  `devices`) so that pickers update live. If the selected device disconnects during a take, recording stops cleanly,
  the file is kept, a banner says whether the camera or the microphone dropped, and the app switches to the default
  device.
- The selection is saved by `uniqueID` in UserDefaults. At launch:
  - If the saved camera is present, it's used.
  - Otherwise, use the Continuity Camera if present, then the built-in camera.
  - If the saved mic is present, it's used. Otherwise, use a USB mic if present, then the built-in mic.
  - Mics are sorted by how they connect (`AVCaptureDevice.transportType`): USB, built-in, or other. "Other" covers
    the iPhone's own mic (it is listed whenever the iPhone is the Continuity Camera), Bluetooth and virtual devices.
    An "other" mic is only used if George picks it or nothing else exists.
- The default preference for a USB mic means the DJI receiver "just works" if it's plugged in when the app starts.
  If it's plugged in later, it appears in the picker and George selects it once; after that it's the saved mic.

### 7.2 Capture and recording (CaptureController)
- `AVCaptureSession` preset: `.inputPriority`. We pick the device's best format with ≤30 fps at the highest
  resolution (4K if the device offers it, otherwise 1080p) and set `activeFormat` and the frame rate (30 fps; see D4).
- The movie output writes HEVC video (H.264 if HEVC isn't available) and AAC 48 kHz audio to
  `~/Movies/Prompter/YYYY-MM-DD HH.mm.ss.mov` (new folder created if needed). D5.
- The preview is mirrored like a selfie, but **the recording is not mirrored** (text in the shot reads correctly).
  The preview has a 9:16 framing guide overlay, so George can frame for the vertical copy.
- Flow: press record → countdown (if > 0) → `startRecording(to:)` → red dot + timer in the panel and the main window
  → stop → file finalises → VerticalExporter runs → "Saved: <name> · Reveal in Finder".
- Errors (disk full, device lost, permission revoked) are shown in a banner. A partial file is kept if it's
  playable.

### 7.3 Vertical copy (VerticalExporter)
- Continuity Camera and the MacBook camera give **landscape** video on macOS. The iPhone in portrait orientation
  still gives a landscape, zoomed-in feed, so we can't get a true portrait stream through Continuity Camera.
- After each take, an `AVMutableVideoComposition` centre-crops a 9:16 region out of the full frame height and scales
  it to fill 1080×1920. The crop is a whole number of pixels wide, so it is a pixel or two off 9:16; scaling to
  *fill* (and trimming the few pixels of overflow evenly) means no black line is left at an edge. It's exported with
  `AVAssetExportSession` (HEVC, highest quality) to `<name>-vertical.mov`. The audio track is kept. Both files are
  kept.
- At 4K source, the crop is 1214×2160, downscaled to 1080×1920, so it stays sharp. At a 1080p source, the crop is
  606×1080 scaled up, which is softer. The UI shows the source resolution so George knows.
- There's a setting "Make vertical copy" (default on), and a horizontal crop offset slider (−1…1, default 0) in case
  he isn't centred.

### 7.4 Floating script window (PrompterPanel + NotchGeometry)
- `NSPanel` with style `[.borderless, .nonactivatingPanel, .resizable]`:
  - `level = .statusBar` (above normal and floating windows, below system alerts).
  - `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]`.
  - `isMovableByWindowBackground = true`, `hidesOnDeactivate = false`, `becomesKeyOnlyIfNeeded = true`.
  - It has a rounded black background and the SwiftUI `PrompterView` hosted in it.
- **Default frame:** on the built-in display (`NSScreen.screens` where `localizedName` contains "Built-in", else
  `main`), centred horizontally on the notch:
  - The notch centre comes from `auxiliaryTopLeftArea.maxX` and `auxiliaryTopRightArea.minX`.
  - The top sits right under the menu bar and notch (`frame.maxY - safeAreaInsets.top`).
  - The default size is 520×160 pt. If there's no notch, it's centred under the menu bar.
- The frame is saved with `setFrameAutosaveName("PrompterPanel")`. There's also a menu item "Reset position to
  notch".
- **Hide from capture:** `panel.sharingType = .none`. **Caveat, stated in the UI and the README:**
  - On macOS 15 and later, Apple treats `.none` as a legacy setting.
  - Recorders built on ScreenCaptureKit (QuickTime, the system screenshot tool, newer Zoom and Meet clients, OBS) can
    still capture the window. Only old CoreGraphics-based capture honours it.
  - There's no public API that reliably hides a window from every recorder.
  - For George's use (camera recording, not screen recording) this doesn't matter. We keep the flag as best-effort
    and don't promise it.
- Interaction:
  - Hovering over the panel pauses following, like Moody (setting, default on).
  - Scrolling with the trackpad over it scrolls the text by hand. It doesn't move the cursor: the next word George
    says (or ↑/↓) brings the view back to the cursor (D17).
  - A small toolbar shows on hover: ▶︎/⏸ follow, mode (Voice / Timed / Manual), font −/+. While recording, a red
    dot and the elapsed time show in the panel's corner.

### 7.5 Script view (PrompterView)
- Each word is its own SwiftUI view, placed by a wrapping layout (`FlowMath` works out the rows), inside a
  `ScrollViewReader`. Every word is a scroll anchor. The script is short (Shorts: under 200 words), so a view per
  word is fine.
- Each word always takes up the room its bold form needs, so rows don't re-wrap as the bold highlight moves along.
- Three styles, colours configurable:
  - Spoken words (before the cursor) are dimmed to 45% opacity.
  - The **current word** is bold, in the highlight colour (default yellow `#FFD60A`), with an underline bar.
  - The **look-ahead** words (the next N, default 4) are full white with a subtle highlight background.
  - Everything after that is regular white at 85% opacity.
- The current word's row is pinned to the **top of the script area** (changed 2026-11-28 on George's feedback: "the
  top line is the line I need to read"; it was 30% down the panel before). The script area starts 18 pt below the
  panel's top edge, under the grip strip, so the pinned row is not clipped. A 0.18 s ease-out animation runs each
  time the cursor moves to a new row. "Row" means a row as wrapped on screen, not a paragraph, so a script pasted
  as one long paragraph scrolls too. While paused the cursor does not move, and the row stays pinned. The maths
  are `ReadingLine` in PrompterCore.
- Font: SF Pro Rounded, size 18–72 pt (default 34), line spacing 1.25×.

### 7.6 Speech following (SpeechFollower + PrompterCore)

**Recognizer.** `SFSpeechRecognizer(locale: en-US)`. We need `supportsOnDeviceRecognition == true` and set
`request.requiresOnDeviceRecognition = true`, `shouldReportPartialResults = true`, `taskHint = .dictation`,
`addsPunctuation = false`. We pass `contextualStrings` with up to 100 of the script's distinctive words (proper nouns
and rare words, e.g. "Decimopus", "herdr"), which improves recognition of jargon. If on-device recognition isn't
supported or the model isn't downloaded, voice mode is disabled with a message ("Enable Dictation in System Settings
to download the on-device model"), and Timed and Manual modes still work. **Audio is never sent to a server.**
- macOS 26 `SpeechAnalyzer`/`SpeechTranscriber` is **not used in v1** (D7). SFSpeechRecognizer works on macOS 15
  and 26, and Shorts are short. A `SpeechAnalyzer` backend can be added later behind the same `TranscriptSource`
  protocol, under `if #available(macOS 26, *)`.

**Task rotation (the ~1-minute limit).** One recognition task can last about a minute, and its partial transcript
is rewritten as it goes. SpeechFollower:
1. Starts a task with a new **epoch** number. Each partial result is the *entire* transcript of that epoch so far.
2. Ends the task and starts a new epoch when any of these happens: after 50 s; when `isFinal` arrives; on an error
   (with backoff 0.25 s, 0.5 s, 1 s, up to 3 tries a minute, then it falls back to Timed mode with a banner);
   or after a 2.5 s silence once the task is at least 10 s old (a natural break, so the restart is never
   mid-sentence, and a long silence doesn't restart the task over and over).
3. While the new task spins up (about 100–300 ms), it keeps the last second of audio and replays it into the new
   request, so no words are lost. Words heard twice because of the replay land on the same cursor position, so they
   change nothing.
4. A task that has been replaced still delivers its final result afterwards. SpeechFollower drops results from any
   task but the current one, and the FollowEngine ignores a result whose epoch is lower than the newest it has seen.
5. The FollowEngine keeps the cursor across epochs. For each epoch it keeps a **high-water mark**: how many of the
   epoch's tokens have already been used to move the cursor. Only tokens past the mark are *new*. Older tokens still
   give the aligner context, but they can't move the cursor again. So when the recogniser shortens or rewrites a
   partial result, nothing happens until it has grown past the mark again. The last 6 tokens of the previous epoch
   are kept as context for the first words of the next one.

**Normalisation (Normalizer).** Same function for script tokens and recognised tokens:
- Lowercase, fold diacritics, remove apostrophes ("don't"→"dont").
- Split on whitespace and hyphens; strip leading and trailing punctuation.
- Number handling: "3"↔"three", "30"↔"thirty", "2026"↔"twenty twenty six" (the matching handles multi-token
  numbers by expanding digit tokens in the script to their spoken-word sequence when the script is tokenised; the
  display stays as written). Symbols: "%"→"percent", "&"→"and", "$5"→"five dollars".
- A token that normalises to empty (for example "—") is shown but skipped for matching.

**Similarity (TokenSimilarity).** `sim(a, b)` in 0...1:
- 1.0 if equal.
- 0.9 if one is a prefix of the other and the shorter one is at least 4 characters long ("ship"/"shipping").
- Otherwise `1 - levenshtein(a, b) / max(len)`.
- A **match** means `sim ≥ 0.75`. Words of 3 characters or fewer must match exactly (so "a", "the", "to" don't
  spread false matches).

**Alignment (Aligner).** Inputs: the script's normalised tokens `S`, the current `cursor` (index of the next word
George is expected to say), `H`, the last K=6 hypothesis tokens, and how many of those are new (past the high-water
mark).
- Search window: `S[cursor-B ..< cursor+F]` with B=15 back (a sentence, for re-takes) and F=40 ahead (clamped).
- For each candidate end position `j` in the window, compute a **local alignment score** of `H` against the
  script ending at `j` (Smith–Waterman style):
  - match +2 × sim; mismatch −1; gap in either sequence −1.
  - Skipped script words count as gaps, so George can skip a few words. Extra spoken words ("um", a re-take) count
    as gaps too.
- A candidate must end on a matched pair, and on a **new** token. It must use the newest hypothesis token, or the
  one before it with a −1 penalty, because the newest token is often still partial or misrecognised.
- **Accept** the best candidate when all of these hold:
  - the score is ≥ 3.0 with ≥ 2 matched tokens, **or** it's a single match of the newest token that is
    ≥ 6 characters, unique within the window, with a score ≥ 1.8;
  - a forward jump (`j+1 - cursor`) of more than 12 tokens needs ≥ 3 matched tokens;
  - **going backwards** (`j+1 < cursor`) needs a run of ≥ 3 consecutive matched tokens ending at the candidate,
    and all 3 must be new tokens. That's the re-take case: the highlight jumps back when George clearly restarts a
    phrase (after his third restarted word). It doesn't jump back on noise or when the recogniser rewrites an
    earlier partial.
- If accepted, `cursor = j + 1`. Otherwise the cursor stays put. Ties go to the candidate nearest to (and at or
  after) the cursor. Running the aligner again on the same hypothesis never moves the cursor (idempotent).
- This is O(K × window), about 6 × 48, per partial result, so it's trivial.

**Follow state (FollowEngine).** It publishes `FollowState { cursor, currentWord: Int?, lookAhead: [Int], isPaused,
isFinished, mode }`. `cursor` counts spoken tokens; `currentWord` and `lookAhead` are indexes of displayed words.
- `currentWord` = the displayed word that holds the token at `cursor` (nil when finished or the script is empty).
  `lookAhead` = the next N words after it that have something to say (a lone "—" is skipped, so the list isn't
  always a continuous range). N = 4 by default (setting 2–8).
- **Pause detection:** `isPaused` becomes true when both of these hold:
  - (a) no new hypothesis tokens arrived for `pauseAfter` = 1.2 s, and
  - (b) the RMS level stayed under the silence threshold (default −45 dBFS, adjustable as "mic sensitivity").
  It becomes false as soon as new tokens arrive. While paused, the cursor and scroll don't move, and the highlight
  dims slightly so George sees it's paused. A manual pause (Space, hover, or the toolbar) overrides this.
- **End of script:** when the cursor reaches the end, the state is `finished`, shown with a subtle "— end —". If
  "Stop recording at end of script" is on (default off), recording stops 1.5 s later.
- **Timed mode:** the cursor moves forward at `wpm` (default 150) while not paused. While the mic is delivering
  level readings, a quiet mic (rule (b) above, for `pauseAfter`) pauses it, so it starts when George starts talking
  and waits when he stops. If no level readings arrive (no mic, or mic permission denied), it just runs at `wpm`
  (D16).
- **Manual mode:** the cursor only moves with ↑/↓. The text can also be scrolled freely with the trackpad.
- **Manual moves in any mode** (↑/↓, Restart Script): the words already heard stop counting, so the move stays put
  until George says something new. In Voice mode, what he says next then decides where the cursor goes.

### 7.7 Hotkeys (HotKeys)
- In-app shortcuts are done with SwiftUI `.keyboardShortcut` and menu commands.
- Global ones use Carbon `RegisterEventHotKey`. This needs **no Accessibility permission** (unlike event taps), so
  it doesn't add another permission prompt. The defaults are ⌃⌥⌘R and ⌃⌥⌘P. Remapping them is out of scope for v1.

### 7.8 Settings (persisted in UserDefaults)
Camera ID, mic ID, font size, text/highlight/background colours, background opacity, look-ahead N, pause delay,
silence threshold, countdown seconds, make vertical copy, crop offset, hover-to-pause, stop at end of script, follow
mode, WPM, save folder (default `~/Movies/Prompter`), and the current script text (autosaved, debounced at 1 s).

## 8. Permissions, entitlements and signing

- **Info.plist:**
  - `NSCameraUsageDescription`: "Prompter records video from the camera you choose."
  - `NSMicrophoneUsageDescription`: "Prompter records audio and follows your voice to scroll your script."
  - `NSSpeechRecognitionUsageDescription`: "Prompter uses on-device speech recognition to follow your script. Audio
    never leaves your Mac."
  - `NSCameraUseContinuityCameraDeviceType` = YES
  - `LSMinimumSystemVersion` = 15.0
  - `LSApplicationCategoryType` = public.app-category.video
- **Entitlements (`Prompter.entitlements`):** `com.apple.security.device.camera` = YES and
  `com.apple.security.device.audio-input` = YES. These are needed because we turn on the **Hardened Runtime** (it
  costs nothing and matches a normal app). **No App Sandbox** (D8):
  - It avoids sandbox file-access friction for the save folder.
  - There's nothing to distribute, so there's no need for it.
  - There's no network entitlement either way. We never add `com.apple.security.network.client`, so the "no
    network" rule is also documented in the entitlements.
- **First run:** an onboarding sheet asks for the three permissions in order (camera → mic → speech) with
  `AVCaptureDevice.requestAccess` and `SFSpeechRecognizer.requestAuthorization`. A permission that was denied shows
  an inline row with an "Open System Settings" button (deep link to Privacy & Security → Camera / Microphone /
  Speech Recognition).
- **Signing for local use (D6):** sign with **George's "Apple Development" identity** (automatic signing with his
  team ID, which is set in a git-ignored `Local.xcconfig`, so the team ID isn't committed). Reasons:
  - macOS privacy permissions (camera, mic, speech) are tied to the app's code signature.
  - An ad-hoc signature (`CODE_SIGN_IDENTITY = "-"`) changes on every build, so macOS may ask for permissions again
    (or quietly deny them) after each rebuild.
  - A stable development identity keeps the grants.
  - No notarization is needed, because the app is built and run on the same Mac and never downloaded, so Gatekeeper
    quarantine doesn't apply.
  - **Fallback:** if there's no Development identity, ad-hoc works. Then run `tccutil reset Camera
    com.aipexforge.prompter` (and the same for Microphone and SpeechRecognition) if prompts misbehave after a rebuild.
- **Bundle ID:** `com.aipexforge.prompter`.

## 9. Build toolchain

- **XcodeGen** (`project.yml` checked in; `Prompter.xcodeproj` generated and git-ignored) (D9):
  - The project is plain text, easy to review and merge, and Claude Code can edit it reliably. A hand-edited `.pbxproj`
    can't be reviewed.
  - SwiftPM alone can't produce a proper `.app` with Info.plist, entitlements and asset catalogs without a custom
    bundling script.
  - Installing it is one command: `brew install xcodegen`.
- **Xcode 16.3+ or 26.x** on George's Mac (Swift 6 toolchain). The command-line build goes through `make`:
  - `make bootstrap`: `brew install xcodegen` (if missing), then `xcodegen generate`.
  - `make core-test`: `swift test --package-path Packages/PrompterCore` (works on macOS and Linux).
  - `make build`: `xcodebuild -project Prompter.xcodeproj -scheme Prompter -configuration Release -destination
    'platform=macOS,arch=arm64' -derivedDataPath .build/xcode build`.
  - `make test`: `xcodebuild test`, which runs the PrompterCore tests and the app's unit tests.
  - `make run`: build, then `open .build/xcode/Build/Products/Release/Prompter.app`.
  - `make install`: copy `Prompter.app` to `~/Applications/`.

## 10. Testing

1. **PrompterCore unit tests (`swift test`, macOS + Linux), the bulk of the testing:**
   - Normalizer: case, punctuation, apostrophes, numbers both ways, symbols, empty tokens.
   - TokenSimilarity: exact, prefix, edit distance, short-word strictness.
   - Aligner: exact reading; misrecognitions ("decimal opus" for "Decimopus", "hurdle" for "herdr"); skipped words;
     inserted filler ("um", "so"); re-take backtrack; noise that must NOT move the cursor; no jumping to a repeated
     phrase further ahead; end of script.
   - FollowEngine: epoch rotation; a late result from a finished task is ignored; a shrinking or rewritten partial
     doesn't move the cursor; a re-take jumps back after three new words; Restart Script and ↑/↓ stick until new
     speech; pause/resume timing (injected clock); manual override; timed mode with and without mic levels; finished
     state; empty script.
   - File naming, the 9:16 crop rect and its fill placement, and the word-wrap maths (all pure functions).
   - **Fixture transcripts:** `Tests/Fixtures/*.json`, each a script plus a sequence of timed partial results. Two
     are hand-written (one with misrecognitions and an epoch restart; one with a shrinking partial, a re-take and a
     late result from a finished task). One more is taken from real SFSpeech output on George's Mac in the
     acceptance run. The test replays them and checks the highlighted word is within 2 words of the true position at
     every step (a re-take is allowed more for its first two words, before the jump back).
2. **App unit tests (`xcodebuild test`, Mac only):** NotchGeometry frame maths with stubbed screen values; settings
   round-trip; default camera and mic choice, including "USB mic beats the iPhone's mic".
3. **"No network" guard test:** a test that scans the app and core sources and fails on networking APIs
   (`URLSession`, `URLRequest`, `NWConnection`, `CFSocket`, `WKWebView`, `import Network` and similar) and on
   `http:` / `https:` URLs outside comments. It also fails if it finds no source files to scan, and a second test
   proves the scan catches a web URL in code while allowing the System Settings link (`x-apple.systempreferences:`),
   the one URL the app opens.
4. **Manual acceptance checklist (George, on his Mac, ~15 min):** `docs/ACCEPTANCE.md`
   - Permissions flow; pickers list the iPhone 17 Pro, the MacBook camera, the DJI Mic 3 and the built-in mic.
   - Unplug the DJI receiver during preview: the picker updates and nothing crashes.
   - 30 s take on iPhone + DJI: the file plays in QuickTime, audio is from the DJI, and the `-vertical.mov` is
     1080×1920.
   - Speech follow on the sample script: the highlight tracks, a pause stops scrolling, a re-take jumps back.
   - A script pasted as one paragraph scrolls a row at a time.
   - With the iPhone as the camera and the DJI receiver plugged in, a fresh install picks the DJI as the mic.
   - Panel: default under the notch; move and resize persist after a relaunch; stays on top of a full-screen app;
     shows on another Space.
   - Hide check (informational only): a screenshot with ⌘⇧4 and a QuickTime screen recording. Record whether the
     panel shows up.
   - Global hotkeys work while another app is in front.

## 11. Build and run approach (recommendation)

- **Recommended: build and test on George's MacBook Pro.**
  - The Superpowers execution pass (Claude Code, Opus) runs on the Mac, or runs on PSE's box for the code plus
    PrompterCore tests on Linux, then George's Mac does `make bootstrap test run`.
  - It's free, runs real hardware (Continuity Camera, DJI mic, notch) that no CI runner has, and fits "film this
    weekend".
  - The box (Linux) can write all the code and run the PrompterCore tests with `swift test` (Swift 6 for Linux), but
    it **can't** compile AppKit/AVFoundation code or produce the `.app`.
- **Fallback: a GitHub Actions `macos-15` runner on the private repo, manual `workflow_dispatch` only**
  (`.github/workflows/mac-build.yml`), never on push:
  - It runs `make bootstrap build test` and uploads the unsigned `.app` as an artifact.
  - Cost: on private repos macOS minutes cost about 10× Linux minutes, so expect about 8–12 billed minutes per run.
  - It's only used if George's Mac isn't available. It needs George's OK on the Actions budget before the first run.
  - It can't test the camera, mic or speech; it only checks that the code compiles and the tests pass.

## 12. Risks and mitigations

| # | Risk | Mitigation |
|---|---|---|
| R1 | On-device speech is slow or inaccurate on jargon | contextualStrings from the script; fuzzy aligner; 6-token window; Timed/Manual fallback; tune thresholds with real fixtures from the first take |
| R2 | Movie file output + audio data output conflict on one session | Tested in the first app task. Fallback: AVAssetWriter with video+audio data outputs (task in plan, used only if needed) |
| R3 | Continuity Camera gives only 1080p → soft vertical copy | Prefer 4K formats when offered; show the source resolution; George can also crop in his editor |
| R4 | `sharingType = .none` doesn't hide the panel from ScreenCaptureKit recorders on macOS 15+ | Documented as best-effort; irrelevant for camera-only Shorts |
| R5 | TCC re-prompts after rebuilds | Stable Apple Development signing (D6); `tccutil reset` documented |
| R6 | Recognition task limit / errors mid-take | Epoch rotation at 50 s, at silences, and on errors, with audio replay; fallback to Timed mode |
| R7 | DJI receiver at a 48 kHz stereo format the speech request doesn't like | The audio data output is set to 16 kHz mono Float32 for speech, separate from the movie's audio |
| R8 | Weekend timeline | Tight scope; logic-first TDD; the plan is ordered so that a usable "record + manual scroll" build exists after about half the tasks |

## 13. Decisions

**D1–D15 were approved by George on 2026-11-27 and are locked.** D16 and D17 were added by the review on the same
day and are **waiting for George to confirm**; the plan follows them in the meantime, and either can be changed
without touching the rest.

| # | Decision made | Alternatives | Why |
|---|---|---|---|
| D1 | **Clean-room build; don't use `morluto/rea`** and don't decompile Moody | Use REA to reverse-engineer Moody | REA is a reverse-engineering toolkit with no teleprompter code. Decompiling Moody probably breaks its licence and isn't needed |
| D2 | **App name "Prompter", repo `AIpexForge/prompter` (private), bundle ID `com.aipexforge.prompter`** | Another name | Short and neutral; easy to rename later |
| D3 | **Record native landscape at the highest resolution and auto-export a 9:16 centre crop (1080×1920) next to it** | Crop live while recording (AVAssetWriter, more complex); landscape only | Continuity Camera can't give true portrait video on macOS; post-export is simple and keeps a master |
| D4 | **30 fps, HEVC, AAC 48 kHz, `.mov`** | 60 fps; H.264; `.mp4` | Talking-head Shorts don't need 60 fps; HEVC files are about half the size; YouTube accepts HEVC `.mov` |
| D5 | **Save to `~/Movies/Prompter/` with names like `2026-11-28 14.03.12.mov`** | Ask every time; Desktop | No dialog between takes |
| D6 | **Sign with George's Apple Development identity** (team ID in a git-ignored `Local.xcconfig`); ad-hoc as fallback; no notarization | Ad-hoc only | Keeps camera, mic and speech permissions from being asked again after each rebuild |
| D7 | **SFSpeechRecognizer (on-device) only in v1**; SpeechAnalyzer (macOS 26) deferred behind a protocol | Use SpeechAnalyzer on 26 now | One path to build and test this weekend; works on macOS 15 and 26 |
| D8 | **Hardened Runtime on, App Sandbox off, no network entitlement** | Sandboxed | Fewer file-access problems; still no network |
| D9 | **XcodeGen `project.yml` + `make` targets** | Checked-in `.xcodeproj`; SwiftPM + bundle script | Reviewable plain-text project; proper `.app` with plist and entitlements |
| D10 | **Look-ahead = 4 words; pause after 1.2 s silence; current row pinned to the top (was a reading line 30% from the top until 2026-11-28); default font 34 pt; yellow highlight** | Other defaults | Matches Moody's feel; all adjustable in Settings |
| D11 | **Global hotkeys ⌃⌥⌘R (record) and ⌃⌥⌘P (pause) using Carbon (no Accessibility permission)**; no remapping in v1 | Remappable; other keys | No extra permission; few clashes |
| D12 | **Default panel 520×160 pt centred under the notch at `.statusBar` level; hover pauses following** | Other size; no hover pause | Matches Moody's notch placement and its hover-to-pause |
| D13 | **Build and test on George's MacBook (recommended)**; macOS Actions runner only as manual fallback with his budget OK | CI-first | Free; real hardware; the CI runner can't test the camera, mic or speech |
| D14 | **One current script, autosaved; paste or import `.txt`/`.md`** | A script library | YAGNI for v1 |
| D15 | **The speech engine runs whenever Follow mode is on (also when not recording)**, so George can rehearse | Only while recording | Rehearsal is useful and costs nothing extra |
| D16 (new, to confirm) | **Timed scroll waits while the mic is quiet** (after the same 1.2 s as Voice mode) and runs while George talks. With no mic, or mic permission denied, it runs at the set words-per-minute without waiting | Always run at a fixed rate, mic or not | It starts when he starts and doesn't run away during a pause. The first draft's code already behaved this way, but with no mic it never moved at all; that is fixed. The alternative is a one-line change |
| D17 (new, to confirm) | **Trackpad scrolling moves the text, not the cursor.** The next spoken word, or ↑/↓, brings the view back to the cursor | Make scrolling move the cursor (needs custom scroll-event handling in the panel) | The plain scroll view does this with no extra code, so there's less to go wrong this weekend. The approved spec said scrolling "moves the cursor by hand"; ↑/↓ and Restart Script still do that |

## 14. Open questions (non-blocking)

- Does George want the vertical copy to be the *only* output (to save disk space)? The default is to keep both.
- Does he want burned-in captions later? Out of scope; the transcript is already available, so this is a cheap v2.

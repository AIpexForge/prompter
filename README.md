# Prompter

A free, local-only macOS teleprompter and camera recorder for vertical Shorts. A floating script panel sits under the
notch, follows your voice (on-device speech recognition), and records your camera and mic to a take. It can also
write a 1080x1920 vertical copy. No cloud, no telemetry, no network calls.

## Requirements

- macOS 15 or later, Apple Silicon
- Xcode 16.3 or later
- XcodeGen: `brew install xcodegen`

## One-time setup

Create `Config/Local.xcconfig` (git-ignored) with your signing team:

```
DEVELOPMENT_TEAM = <your 10-character team ID>
```

No Apple Development identity? Skip this file and use the ad hoc targets below.

## Build, test, run

| Command | What it does |
| --- | --- |
| `make test` | Runs the PrompterCore tests, then the app tests |
| `make run` | Builds a Release app and opens it |
| `make install` | Builds and copies `Prompter.app` to `~/Applications` |
| `make adhoc` | Release build signed ad hoc (no team ID needed) |
| `make adhoc-test` | Tests with ad hoc signing |

If camera, microphone or speech prompts misbehave (for example after ad hoc rebuilds), reset them and relaunch:

```
tccutil reset Camera com.aipexforge.prompter
tccutil reset Microphone com.aipexforge.prompter
tccutil reset SpeechRecognition com.aipexforge.prompter
```

## Where takes are saved

`~/Movies/Prompter` by default (changeable in Settings). The vertical copy is saved next to the take with a
`-vertical` suffix. A take is HEVC video with AAC 48 kHz audio (128 kbit/s mono, or 192 kbit/s for a stereo mic).

## Shortcuts

| Shortcut | Action |
| --- | --- |
| Ctrl-Option-Cmd-R | Start/stop recording (works from any app) |
| Ctrl-Option-Cmd-P | Pause/resume following (works from any app) |
| Cmd-R | Start/stop recording |
| Cmd-O | Import a script |
| Cmd-0 | Restart script |
| Space | Pause/resume following (when you're not typing in a text field) |
| Up / Down | Script back / forward one line (when you're not typing in a text field) |

## The prompter panel

The line to read is always the top line: in Voice and Timed mode the row with the highlighted word is pinned to
the top of the panel and the text moves up a row at a time. In Manual mode the trackpad scrolls the text and the
Up / Down keys move the highlight.

Pressing Record puts the prompter back at the first word of the script and lifts a pause, so every take starts from
the top.

Hover the panel to show its toolbar and the grip at its top edge. Drag the grip to put the panel anywhere: over
the menu bar and the notch, or on another display. It comes back at the same place and size on the same display
after a relaunch, and under the notch if that display is gone. Double-click the grip, or choose Recording > Snap
Prompter to Notch, to put it back under the notch.

## Light flicker (Anti-flicker)

Room lights on mains power flicker at twice the mains frequency (120 Hz on 60 Hz mains). A camera frame rate that
does not divide that frequency shows it as a dark band rolling through the picture: 25 fps under 60 Hz lights
rolls five times a second. Settings > Recording > Anti-flicker picks the frame rate that keeps the bands still:

| Setting | Camera frame rate |
| --- | --- |
| 60 Hz (default; North America) | 30 fps (60 if the camera has no 30) |
| 50 Hz | 25 fps (50 if the camera has no 25) |
| Auto (by region) | 60 Hz or 50 Hz from the Mac's region |

The line under the camera picker shows what the camera reports, for example "Source 1920×1080 · 30 fps ·
Anti-flicker 60 Hz: frame rate only". After each take the file's real frame rate is checked, and the banner says
so if it would roll.

Limits. macOS gives apps no control over a camera's exposure time (that part of AVFoundation is iOS only), so the
frame rate is the only thing Prompter sets: still, faint stripes can remain under strong flicker when the camera
chooses a very short exposure in a bright room. An iPhone used as Continuity Camera, and virtual cameras, decide
their own exposure and may not honor the requested frame rate; the banner after the take tells you when that
happened. Dimming the flickering light, or adding daylight, helps in that case.

## Playing a take

After you stop recording, a preview of the take opens and plays (the vertical copy once it is written, otherwise
the original). "Play Last Take" opens it again; "Reveal in Finder" shows the files. Turn off "Show preview after
recording" in Settings to stop it from opening by itself. Following waits while a take plays, so the prompter does
not follow its own audio.

## Speech following

Enable Dictation once (System Settings > Keyboard) so the on-device speech model is downloaded. After that,
recognition runs fully on your Mac.

## Hiding the panel from screen capture

The panel sets `sharingType = .none`, which is best-effort only. On macOS 15 and later Apple treats it as a legacy
setting: recorders built on ScreenCaptureKit (QuickTime, the system screenshot tool, newer Zoom and Meet clients,
OBS) can still capture the window. There is no public API that reliably hides a window from every recorder. For
camera recording this does not matter.

## Exporting a transcript fixture

For replay tests, start the app with the dump switched on, read two sentences, then quit:

```
open --env PROMPTER_DUMP_TRANSCRIPT=1 ~/Applications/Prompter.app
```

A `transcript-*.jsonl` file appears in `~/Movies/Prompter/`, one JSON line `{t, epoch, text}` per partial result.
Started normally, nothing is written.

## Privacy

Local only. No network calls, no telemetry, no third-party analytics. A test scans the sources and fails on
networking APIs.

## CI

`.github/workflows/mac-build.yml` is manual-only (`workflow_dispatch`); macOS runner minutes are expensive on a
private repo. Run it only with George's OK.

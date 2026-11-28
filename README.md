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
`-vertical` suffix.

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

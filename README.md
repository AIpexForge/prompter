# Prompter

A free, local-only macOS teleprompter and camera recorder for short vertical videos (Shorts under 30 seconds).
A floating script panel sits under the notch, next to the camera, and follows your voice with on-device speech
recognition. The app records the camera and mic you pick to a take, and can write a 1080x1920 vertical copy next
to it. No cloud, no telemetry, no network calls.

## What it does

- **Floating script panel.** Borderless, always on top (also over full-screen apps and on every Space). It starts
  under the notch, can be dragged anywhere on any display, and comes back where you left it.
- **The line to read is the top line.** The row with the highlighted word is pinned to the top of the panel and
  the text moves up one row at a time.
- **Three ways to follow.** *Voice*: on-device speech recognition matches what you say to the script, pauses when
  you pause, and jumps back when you restart a sentence. *Timed*: a steady pace in words per minute. *Manual*: you
  move it with the arrow keys or the trackpad.
- **Camera and mic pickers.** An iPhone as Continuity Camera, the built-in camera, USB cameras; a USB mic such as
  the DJI Mic 3 receiver, the built-in mic. The lists update when you plug things in.
- **Recording.** HEVC video with AAC 48 kHz audio into `~/Movies/Prompter`, with an optional countdown.
- **Vertical copy.** A 1080x1920 centre crop of each take (the crop can be shifted left or right), saved next to it.
- **Play Last Take.** After Stop the take opens in a preview with the usual player controls.
- **Anti-flicker.** The camera's frame rate is chosen so mains-powered lights do not roll a dark band through the
  picture.
- **Level meter.** A smoothed mic level bar on the panel's bottom edge and in the main window.
- **Shortcuts,** including two that work while another app is in front.

## Requirements

- macOS 15 or later, Apple Silicon
- Xcode 16.3 or later (Xcode 27 is fine)
- XcodeGen: `brew install xcodegen` (`make bootstrap` installs it if it is missing)

## Building

The Xcode project is not checked in. XcodeGen generates `Prompter.xcodeproj` from `project.yml`; every make target
that builds does that first.

### Signing

Create `Config/Local.xcconfig` (git-ignored) with one line:

```
DEVELOPMENT_TEAM = <your 10-character team ID>
```

Never commit this file or paste a team ID anywhere in the repo. Without it, `make build`, `make test`, `make run`
and `make install` stop with a signing error. Use the ad hoc targets instead: they sign "to run locally" and need
no team.

### Make targets

| Command | What it does |
| --- | --- |
| `make bootstrap` | Installs XcodeGen if needed and generates `Prompter.xcodeproj` |
| `make core-test` | Runs the PrompterCore package tests (`swift test`; also works on Linux) |
| `make test` | `core-test`, then the app's tests (Debug). Needs `Local.xcconfig` |
| `make adhoc-test` | The same tests, signed ad hoc |
| `make build` | Release build. Needs `Local.xcconfig` |
| `make adhoc` | Release build signed ad hoc |
| `make run` | `build`, then opens the app. Needs `Local.xcconfig` |
| `make install` | `build`, then copies `Prompter.app` to `~/Applications`. Needs `Local.xcconfig` |
| `make clean` | Removes `.build` and the generated project |

After `make adhoc`, start the app with:

```
open .build/xcode/Build/Products/Release/Prompter.app
```

## First run: permissions

macOS asks three times, in this order: camera, microphone, speech recognition. Voice following needs all three;
without speech recognition the app says so and uses Timed scroll.

Enable Dictation once (System Settings > Keyboard) so the on-device speech model is downloaded. After that,
recognition runs fully on your Mac.

macOS remembers these answers per code signature. An ad hoc build gets a new signature every time it is rebuilt,
so the prompts can come back after each rebuild. A build signed with an Apple Development identity keeps them.

## Using it

1. **Script.** Type or paste it into the main window, or import a `.txt` / `.md` file with Cmd-O. Markdown markers
   are stripped. Hashtags (`#shorts`) are shown but not expected to be read.
2. **Devices.** Pick the camera and the mic above the preview. The dashed frame over the preview shows what the
   vertical copy will keep. The line under the pickers shows what the camera reports, for example
   `Source 1920×1080 · 30 fps · Anti-flicker 60 Hz: frame rate only`.
3. **Panel.** Put the prompter panel where you want it (see below) and choose Voice, Timed or Manual in its
   toolbar.
4. **Record** (Cmd-R). The prompter goes back to the first word of the script and any pause is lifted, so every
   take starts from the top. Then the countdown runs (3 s by default) and recording starts.
5. **Read.** The highlighted word follows your voice; the row you are on stays at the top of the panel.
6. **Stop** (Cmd-R again). The take is saved, the vertical copy is written, and the preview opens and plays it.

### Where takes go

`~/Movies/Prompter` by default (changeable in Settings). A take is named after the time it started, for example
`2026-11-28 14.03.12.mov`; its vertical copy is `2026-11-28 14.03.12-vertical.mov`. A take is HEVC video with AAC
48 kHz audio (128 kbit/s mono, or 192 kbit/s for a stereo mic).

### The prompter panel

In Voice and Timed mode the row with the highlighted word is pinned to the top of the panel. In Manual mode the
trackpad scrolls the text and the Up / Down keys move the highlight.

Hover the panel to show its toolbar and the grip at its top edge. Drag the grip to put the panel anywhere: over
the menu bar and the notch, or on another display. It comes back at the same place and size on the same display
after a relaunch, and under the notch if that display is gone. Double-click the grip, or choose Recording > Snap
Prompter to Notch, to put it back under the notch.

By default, hovering the panel pauses following (a setting). Pressing Record lifts that pause too, so a pointer
left resting on the panel does not hold up the take.

### Playing a take

After you stop recording, a preview of the take opens and plays (the vertical copy once it is written, otherwise
the original). "Play Last Take" opens it again; "Reveal in Finder" shows the files. Turn off "Show preview after
recording" in Settings to stop it from opening by itself. Following waits while a take plays, so the prompter does
not follow its own audio.

## Shortcuts

| Shortcut | Action |
| --- | --- |
| Ctrl-Option-Cmd-R | Start/stop recording (works from any app) |
| Ctrl-Option-Cmd-P | Pause/resume following (works from any app) |
| Cmd-R | Start/stop recording |
| Cmd-O | Import a script |
| Cmd-0 | Restart script (back to the first word) |
| Space | Pause/resume following (when you're not typing in a text field) |
| Up / Down | Script back / forward one line (when you're not typing in a text field) |

Recording > Snap Prompter to Notch and Recording > Show Prompter are in the menu bar.

## Settings worth knowing

- **Prompter:** font size, text / highlight / background colours, background opacity, how many look-ahead words
  are lit, whether hovering the panel pauses it.
- **Voice follow:** how long a silence counts as a pause (1.2 s by default), mic sensitivity for that, and the
  Timed-scroll pace in words per minute.
- **Recording:** countdown (Off / 3 s / 5 s), make the vertical copy, vertical crop offset, stop recording at the
  end of the script, show the preview after recording, Anti-flicker, save folder.

### Anti-flicker

Room lights on mains power flicker at twice the mains frequency (120 Hz on 60 Hz mains). A camera frame rate that
does not divide that frequency shows it as a dark band rolling through the picture: 25 fps under 60 Hz lights
rolls five times a second. Anti-flicker picks the frame rate that keeps the bands still:

| Setting | Camera frame rate |
| --- | --- |
| 60 Hz (default; North America) | 30 fps (60 if the camera has no 30) |
| 50 Hz | 25 fps (50 if the camera has no 25) |
| Auto (by region) | 60 Hz or 50 Hz from the Mac's region |

The line under the camera picker shows what the camera reports. After each take the file's real frame rate is
checked, and the banner says so if it would roll.

Limits. macOS gives apps no control over a camera's exposure time (that part of AVFoundation is iOS only), so the
frame rate is the only thing Prompter sets; the caption says "frame rate only". Faint stripes that stand still
can remain under strong flicker when the camera chooses a very short exposure in a bright room. An iPhone used as
Continuity Camera, and virtual cameras, decide their own exposure and may not honor the requested frame rate; the
banner after the take tells you when that happened. Dimming the flickering light, or adding daylight, helps then.

## Privacy

Local only. Speech recognition runs on the Mac (the app requires on-device recognition and never falls back to a
server). There are no network calls, no telemetry and no third-party code. The app's entitlements are camera and
microphone, nothing else. A test scans the sources and fails on networking APIs.

### Hiding the panel from screen capture

The panel sets `sharingType = .none`, which is best-effort only. On macOS 15 and later Apple treats it as a legacy
setting: recorders built on ScreenCaptureKit (QuickTime, the system screenshot tool, newer Zoom and Meet clients,
OBS) can still capture the window. There is no public API that reliably hides a window from every recorder. For
camera recording this does not matter.

## Troubleshooting

- **Permission prompts keep coming back, or a permission seems stuck** (typical after ad hoc rebuilds). Reset them
  and relaunch:

  ```
  tccutil reset Camera com.aipexforge.prompter
  tccutil reset Microphone com.aipexforge.prompter
  tccutil reset SpeechRecognition com.aipexforge.prompter
  ```

- **The Dock or Finder shows an old or generic icon.** The icon cache is stale: `touch` the `.app` bundle, or run
  `killall Dock`.
- **A dark band rolls through the picture.** The take's frame rate does not suit the lights. Check the caption
  under the camera picker (it should say 30 fps with Anti-flicker on 60 Hz) and the file itself:

  ```
  ffprobe -v error -select_streams v:0 -show_entries stream=r_frame_rate,avg_frame_rate -of csv=p=0 <take>.mov
  ```

  `30/1,30/1` is right for 60 Hz lights; `25/1` rolls. The app's log shows the camera's formats, the rate it chose
  and what the camera reported:

  ```
  log show --last 10m --predicate 'subsystem == "com.aipexforge.prompter"'
  ```

- **The take sounds like a phone call.** Its audio should be AAC at 48 kHz:

  ```
  ffprobe -v error -select_streams a:0 -show_entries stream=codec_name,sample_rate,channels,bit_rate -of csv=p=0 <take>.mov
  ```

  `aac,48000,…` is right. If the banner after a take says "audio recorded at 16 kHz", that is a bug: report it.
- **The app quits when the preview opens after Stop.** That was a bug in early builds (the take player did not
  load AVKit) and only happened when the app was started from Finder or with `open`, never under the Xcode
  debugger. Test with `open`, not only from Xcode. If it happens again, keep the crash report.
- **Voice following does nothing.** Check that Speech Recognition is allowed and Dictation is enabled; the main
  window says when it had to fall back to Timed scroll. Check that the pointer is not resting on the panel (hover
  pauses following unless that setting is off).

## Exporting a transcript fixture

For replay tests, start the app with the dump switched on, read two sentences, then quit:

```
open --env PROMPTER_DUMP_TRANSCRIPT=1 ~/Applications/Prompter.app
```

A `transcript-*.jsonl` file appears in `~/Movies/Prompter/`, one JSON line `{t, epoch, text}` per partial result.
Started normally, nothing is written.

## Repo layout

| Path | What is there |
| --- | --- |
| `Prompter/` | The app: `App/` (state, settings), `Capture/` (camera, mic, recording, vertical export), `Speech/`, `Prompter/` (the floating panel and script view), `UI/` (main window, settings, take preview), `Input/` (global hotkeys) |
| `Packages/PrompterCore/` | Pure Swift package with the logic and its tests: follow engine and aligner, script parsing, scroll, crop, anti-flicker, panel placement, level meter maths |
| `PrompterTests/` | App-side tests, including the no-network and AVKit source guards |
| `Config/` | Shared build settings; `Local.xcconfig` (git-ignored) holds the signing team |
| `project.yml`, `Makefile` | XcodeGen project definition and the build commands |
| `docs/ACCEPTANCE.md` | The manual checklist run on a Mac before a build is called good |
| `docs/superpowers/` | Design spec, implementation plan and reviews |
| `design/` | The app icon master |
| `AGENTS.md` | How the code is organised and what to watch out for, for people and coding agents changing it |

## CI

`.github/workflows/mac-build.yml` is manual-only (`workflow_dispatch`); macOS runner minutes are expensive on a
private repo. Run it only with George's OK.

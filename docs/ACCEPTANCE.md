# Acceptance checklist

Manual run on George's Mac, about 15 minutes. Build and install first: `make test && make install`.

- [ ] Permissions flow works; the pickers list the iPhone 17 Pro, the MacBook camera, the DJI Mic 3 and the built-in mic.
- [ ] Unplug the DJI receiver during preview: the picker updates and nothing crashes. During a take the camera and
      mic pickers are greyed out.
- [ ] 30 s take on iPhone + DJI: the file plays in QuickTime, audio is from the DJI, and the `-vertical.mov` is 1080x1920.
- [ ] Take audio is AAC 48 kHz, with the DJI and again with the built-in mic, while Voice follow still works:
      `mdls -name kMDItemAudioSampleRate -name kMDItemAudioChannelCount -name kMDItemAudioBitRate <take>.mov` shows
      48000, and `ffprobe -v error -select_streams a:0 -show_entries stream=codec_name,sample_rate,channels,bit_rate -of csv=p=0 <take>.mov`
      prints `aac,48000,1,…` (or `,2,` for a stereo mic) with a bit rate near 128000 (192000 stereo), not
      `aac,16000,1,46501`. The `-vertical.mov` has an AAC track at 44.1 or 48 kHz (the export preset decides its
      channel count and bit rate), not 16 kHz. The sound is really full range, not 16 kHz blown up:
      `ffmpeg -hide_banner -i <take>.mov -af "highpass=f=9000,volumedetect" -f null - 2>&1 | grep mean_volume` is
      well above -80 dB for a take with speech (about -91 dB would mean nothing above 8 kHz). The banner has no
      "audio recorded at 16 kHz" warning.
- [ ] Speech follow on the sample script: the highlight tracks, a pause stops scrolling, a re-take jumps back.
- [ ] Tracking latency: read the sample script at a normal pace. The highlighted word stays within about one word of
      your voice (no visible pile-up of two or more words), the very first word moves on its own, and a row change
      scrolls quickly (about 0.2 s) without stutter. Watch for the same while the mic meter is moving.
- [ ] Last sentence completes: read the sample script and pause for about a second before "Here is how it works."
      The highlight walks through the last sentence and "— end —" appears. Repeat with a script whose last sentence
      is short ("... on any Mac. Try it.") and with one ending in hashtags and an emoji ("Follow for more! #shorts
      🚀"): both reach "— end —" after the last spoken word.
- [ ] Going back: mid-script, pause about a second, then restart the sentence from its first word: the highlight jumps
      back on the third restarted word. Press Cmd-0 and re-read at once: it follows from the top. Press ↑ and re-read
      that line: it follows. (With `PROMPTER_DUMP_TRANSCRIPT=1`, note whether the transcript restarts after pauses.)
- [ ] Top line is the line to read (Voice): paste a script of 10 or more rows and read it. The row with the highlighted
      word is always the top row of the panel, just below the grip strip and not cut off. When the highlight reaches a
      new row, that row moves up to the top in about 0.2 s; rows already read are gone. The first row is at the top
      before you start. The last row reaches the top too, with "— end —" under it.
- [ ] The same in Timed mode: the text moves up one row at a time at the set pace, the current row on top.
- [ ] Re-pin: scroll the text away with the trackpad, then press Cmd-0: the first row is back on top. Press ↓ and ↑:
      the row with the highlight is on top each time. Change the font size and resize the panel: still on top.
- [ ] Record starts from the top: read to the middle of the script (highlight mid-script, text scrolled), press Space
      to pause, then press Record. At once, before the countdown's first number is gone, the highlight is on the
      first word, the first row is at the top of the panel and the prompter is no longer paused; reading the first
      line after the countdown is followed. The same with Cmd-R, with Ctrl-Option-Cmd-R from another app, with the
      countdown set to Off, in Timed mode (it starts over at the first word), and after a take that reached
      "— end —". With the pointer resting on the panel when Record is pressed, the take is still followed.
      Stop does not move the reading place; cancelling the countdown leaves it at the first word.
- [ ] Manual mode: the trackpad scrolls the text freely and it stays where you leave it; ↑ / ↓ move the highlight and
      put its row on top.
- [ ] Hover: with "Hovering over the prompter pauses it" on, the highlight stops while the pointer is over the panel
      and the current row stays on top; move the pointer away and it follows again. Hover the panel, switch to another
      app with Cmd-Tab, move the pointer away, then read: the prompter follows (it is not stuck paused).
- [ ] A script pasted as one paragraph scrolls row by row while reading.
- [ ] With the iPhone as the camera and the DJI receiver plugged in, a fresh install (`defaults delete com.aipexforge.prompter`) picks the DJI Mic 3 as the mic.
- [ ] Panel: default under the notch; stays on top of a full-screen app; shows on another Space.
- [ ] Free placement: hover the panel, drag the grip at its top edge. It moves anywhere, including up over the menu bar
      and the notch, and onto a second display. Resize it. Quit and relaunch: it comes back at the same place and size
      on the same display. Disconnect that display and relaunch: it comes back under the notch. Double-click the grip,
      and Recording > Snap Prompter to Notch: both put it back under the notch.
- [ ] No crash after Stop: install with `make install` and start the app from Finder or with `open` (not from Xcode: the
      crash of 2026-11-28 never happens under the debugger). Record 15 s and press Stop. A few seconds later the
      preview opens and plays; the app keeps running. Do it three times in a row, and once with "Make 9:16 vertical
      copy" off. `otool -L ~/Applications/Prompter.app/Contents/MacOS/Prompter | grep AVKit` lists AVKit.framework.
- [ ] No rolling band (60 Hz lights): with Settings > Recording > Anti-flicker on "60 Hz" (the default), the line under
      the camera picker reads "Source 1920×1080 · 30 fps · Anti-flicker 60 Hz: frame rate only" (size depends on the
      camera). Record 15 s under the room lights with the iPhone, and again with the MacBook camera. In both takes
      no dark band travels up or down the picture, and the banner has no "recorded at … fps" warning.
      `ffprobe -v error -select_streams v:0 -show_entries stream=r_frame_rate,avg_frame_rate -of csv=p=0 <take>.mov`
      prints `30/1,30/1` (or 30000/1001), not `25/1`.
- [ ] Anti-flicker setting: switch it to "50 Hz": the caption changes to 25 fps at once (the picker is greyed out
      during a take); a take is 25 fps and its vertical copy too. Switch back to "60 Hz": 30 fps again. Quit and
      relaunch: the setting is kept. "Auto (by region)" gives 30 fps on a Mac set to the United States.
- [ ] If a take still comes out at 25 fps: the banner says "recorded at 25 fps: under 60 Hz lights a band rolls through
      the picture". Send the output of
      `log show --last 10m --predicate 'subsystem == "com.aipexforge.prompter"'` (camera formats, chosen rate, and
      what the camera reported after start, 2 s later and at take start).
- [ ] Play Last Take: after Stop, the preview opens by itself and plays the vertical copy (the window is 9:16) once
      it is written. Close it (Esc), then "Play Last Take" opens it again; the player controls play, pause and scrub; "Reveal in Finder"
      selects the take and its vertical copy. With "Make 9:16 vertical copy" off, the original plays. With "Show
      preview after recording" off, nothing opens by itself. Start the next take: the preview closes and the new
      take records normally; the prompter did not follow the playback audio. After closing the preview the take can
      be renamed or moved to the Trash in Finder at once (the player let go of the file).
- [ ] Smooth meter: talk normally. The green level bars (panel bottom edge and main window) rise quickly, fall
      smoothly, show a small peak tick, and drop to empty in silence. A pause is still detected after the usual 1.2 s.
- [ ] Hide check (informational only): a screenshot with Cmd-Shift-4 and a QuickTime screen recording. Record whether the panel shows up.
- [ ] Global hotkeys work while another app is in front.
- [ ] Export a real transcript fixture (see "Exporting a transcript fixture" in the README).

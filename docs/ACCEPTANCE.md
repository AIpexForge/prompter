# Acceptance checklist

Manual run on George's Mac, about 15 minutes. Build and install first: `make test && make install`.

- [ ] Permissions flow works; the pickers list the iPhone 17 Pro, the MacBook camera, the DJI Mic 3 and the built-in mic.
- [ ] Unplug the DJI receiver during preview: the picker updates and nothing crashes.
- [ ] 30 s take on iPhone + DJI: the file plays in QuickTime, audio is from the DJI, and the `-vertical.mov` is 1080x1920.
- [ ] Speech follow on the sample script: the highlight tracks, a pause stops scrolling, a re-take jumps back.
- [ ] A script pasted as one paragraph scrolls row by row while reading.
- [ ] With the iPhone as the camera and the DJI receiver plugged in, a fresh install (`defaults delete com.aipexforge.prompter`) picks the DJI Mic 3 as the mic.
- [ ] Panel: default under the notch; move and resize persist after a relaunch; stays on top of a full-screen app; shows on another Space.
- [ ] Hide check (informational only): a screenshot with Cmd-Shift-4 and a QuickTime screen recording. Record whether the panel shows up.
- [ ] Global hotkeys work while another app is in front.
- [ ] Export a real transcript fixture (see "Exporting a transcript fixture" in the README).

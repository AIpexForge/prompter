import PrompterCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        @Bindable var s = app.settings
        Form {
            Section("Prompter") {
                Slider(value: $s.fontSize, in: 18...72, step: 1) { Text("Font size \(Int(s.fontSize))") }
                TextField("Text colour (#RRGGBB)", text: $s.textColorHex)
                TextField("Highlight colour (#RRGGBB)", text: $s.highlightColorHex)
                TextField("Background colour (#RRGGBB)", text: $s.backgroundColorHex)
                Slider(value: $s.backgroundOpacity, in: 0.3...1) { Text("Background opacity") }
                Stepper("Look-ahead words: \(s.lookAheadCount)", value: $s.lookAheadCount, in: 2...8)
                Toggle("Hovering over the prompter pauses it", isOn: $s.hoverPauses)
                Text("The prompter is hidden only from older screen recorders. On macOS 15 and later, QuickTime, screenshots, OBS and newer Zoom or Meet can still capture it.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Voice follow") {
                Slider(value: $s.pauseAfter, in: 0.6...3, step: 0.1) { Text("Pause after \(s.pauseAfter, specifier: "%.1f") s") }
                Slider(value: $s.silenceThresholdDBFS, in: -70 ... -20, step: 1) { Text("Mic sensitivity \(Int(s.silenceThresholdDBFS)) dBFS") }
                Slider(value: $s.wordsPerMinute, in: 80...220, step: 5) { Text("Timed scroll \(Int(s.wordsPerMinute)) wpm") }
            }
            Section("Recording") {
                Picker("Countdown", selection: $s.countdownSeconds) { Text("Off").tag(0); Text("3 s").tag(3); Text("5 s").tag(5) }
                Toggle("Make 9:16 vertical copy", isOn: $s.makeVerticalCopy)
                Slider(value: $s.cropOffset, in: -1...1) { Text("Vertical crop offset") }
                Toggle("Stop recording at end of script", isOn: $s.stopAtEnd)
                Toggle("Show preview after recording", isOn: $s.showPreviewAfterRecording)
                Picker("Anti-flicker (room lights)", selection: $s.antiFlicker) {
                    Text("Auto (by region)").tag(AntiFlickerSetting.auto)
                    Text("60 Hz").tag(AntiFlickerSetting.hz60)
                    Text("50 Hz").tag(AntiFlickerSetting.hz50)
                }
                .disabled(app.isRecording || app.countdown != nil)   // changing it rebuilds the camera input
                Text("Sets the camera's frame rate so light flicker does not roll through the picture: 30 fps on 60 Hz mains (North America), 25 fps on 50 Hz. macOS gives apps no control over a camera's exposure time, so the frame rate is the only setting; the line under the camera picker shows what the camera reports.")
                    .font(.caption).foregroundStyle(.secondary)
                TextField("Save folder", text: $s.saveFolderPath)
            }
        }
        .formStyle(.grouped).frame(width: 460).padding()
        .onChange(of: s.lookAheadCount) { app.settingsChanged() }
        .onChange(of: s.pauseAfter) { app.settingsChanged() }
        .onChange(of: s.silenceThresholdDBFS) { app.settingsChanged() }
        .onChange(of: s.wordsPerMinute) { app.settingsChanged() }
        .onChange(of: s.antiFlicker) { app.antiFlickerChanged() }
    }
}

@preconcurrency import AVFoundation
import PrompterCore
import SwiftUI

struct MainView: View {
    @Environment(AppState.self) private var app
    @State private var draft = ""

    var body: some View {
        HSplitView {
            VStack(spacing: 10) {
                ZStack {
                    CameraPreview(session: app.capture.session).background(.black)
                    VerticalGuide(offset: app.settings.cropOffset)
                    if let n = app.countdown {
                        Text("\(n)").font(.system(size: 120, weight: .bold, design: .rounded)).foregroundStyle(.white)
                    }
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                HStack {
                    Picker("Camera", selection: Binding(get: { app.settings.cameraID ?? "" }, set: { app.selectCamera($0) })) {
                        ForEach(app.devices.cameras) { Text($0.name).tag($0.id) }
                    }
                    Picker("Mic", selection: Binding(get: { app.settings.micID ?? "" }, set: { app.selectMic($0) })) {
                        ForEach(app.devices.mics) { Text($0.name).tag($0.id) }
                    }
                }
                // Switching devices rebuilds the session inputs, which would end a take in progress.
                .disabled(app.isRecording || app.countdown != nil)
                // Format, the frame rate the camera reports, and the anti-flicker state (its own line: it is long).
                if let res = app.sourceResolution {
                    Text("Source \(res)").font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack {
                    // ⌘R comes from the Recording menu (one binding only).
                    Button(app.isRecording ? "Stop" : (app.countdown != nil ? "Cancel" : "Record")) { app.toggleRecording() }
                        .buttonStyle(.borderedProminent).controlSize(.large).tint(app.isRecording ? .red : .accentColor)
                    if app.isRecording { RecordingBadge(since: app.recordingStartedAt).foregroundStyle(.primary) }
                    LevelBeam(monitor: app.level).frame(height: 6)
                    if app.lastSavedURL != nil {
                        Button { app.playLastTake() } label: { Label("Play Last Take", systemImage: "play.circle") }
                            .buttonStyle(.bordered).controlSize(.large)
                            .help("Play the last recording (vertical copy if available)")
                            .disabled(app.isRecording || app.countdown != nil)   // its sound would be recorded
                        Button("Reveal in Finder") { app.revealLastTake() }
                            .help("Show the last take in Finder")
                    }
                }
                if let banner = app.banner {
                    HStack { Text(banner).font(.callout); Spacer(); Button("✕") { app.dismissBanner() }.buttonStyle(.borderless) }
                        .padding(8).background(.yellow.opacity(0.2), in: RoundedRectangle(cornerRadius: 8))
                }
                PermissionRows()
            }
            .padding().frame(minWidth: 480)
            VStack(alignment: .leading) {
                Text("Script").font(.headline)
                TextEditor(text: $draft).font(.system(size: 14))
                    .onAppear { draft = app.settings.scriptText }
                    .onChange(of: app.settings.scriptText) { _, new in if draft != new { draft = new } }
                    .onChange(of: draft) { _, new in
                        if new == app.settings.scriptText { return }
                        app.settings.scriptText = new   // saved at once, so a quit right after typing keeps it
                        Task { @MainActor in
                            try? await Task.sleep(for: .seconds(1))
                            if draft == new { app.setScript(new) }
                        }
                    }
            }
            .padding().frame(minWidth: 280)
        }
        .sheet(isPresented: Binding(get: { app.previewURL != nil }, set: { if !$0 { app.closePreview() } })) {
            if let url = app.previewURL {
                // A new identity per file: a newer take gets a fresh player, and the old one is torn down.
                TakePreviewSheet(url: url, onClose: { app.closePreview() }, onReveal: { app.revealLastTake() })
                    .id(url)
            }
        }
    }
}

/// 9:16 framing guide over the 16:9 preview, where the vertical copy's crop will be (follows the crop offset; the
/// preview is mirrored, the recording is not).
struct VerticalGuide: View {
    let offset: Double
    var body: some View {
        GeometryReader { g in
            let guide = CropMath.previewGuide(sourceWidth: 1920, sourceHeight: 1080, offset: offset, mirrored: true)
            Rectangle().stroke(.white.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                .frame(width: g.size.width * guide.width, height: g.size.height)
                .position(x: g.size.width * (guide.x + guide.width / 2), y: g.size.height / 2)
        }
    }
}

/// Mirrored live preview (the recording itself is not mirrored).
struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspect
        if let c = layer.connection, c.isVideoMirroringSupported {
            c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = true
        }
        v.layer = layer
        v.wantsLayer = true
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

struct PermissionRows: View {
    @Environment(AppState.self) private var app
    var body: some View {
        let p = app.permissions
        VStack(alignment: .leading, spacing: 4) {
            if p.camera == .denied { row("Camera access is off.", "Privacy_Camera") }
            if p.microphone == .denied { row("Microphone access is off.", "Privacy_Microphone") }
            if p.speech == .denied { row("Speech Recognition is off (voice follow disabled).", "Privacy_SpeechRecognition") }
        }
    }
    private func row(_ text: String, _ pane: String) -> some View {
        HStack { Text(text); Button("Open System Settings") { Permissions.openSettings(pane) } }
    }
}

import PrompterCore
import SwiftUI

/// Renders the script one view per word, wrapped by `FlowLayout`, and keeps the row of the current word pinned to
/// the top of the script area: the top line is the line to read. Scrolling follows the current *word*, so a script
/// pasted as one long paragraph still scrolls row by row.
struct PrompterView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        let s = app.settings
        let state = app.followState
        let doc = app.document
        GeometryReader { geo in
            let viewport = ReadingLine.viewportHeight(panelHeight: Double(geo.size.height))
            ZStack(alignment: .topTrailing) {
                Color(hex: s.backgroundColorHex).opacity(s.backgroundOpacity)
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: s.fontSize * 0.5) {
                            ForEach(lines(doc), id: \.index) { line in
                                FlowLayout(spacing: s.fontSize * 0.28, lineSpacing: s.fontSize * 0.25) {
                                    ForEach(line.words, id: \.self) { w in
                                        WordView(text: doc.words[w].display, style: style(w, state),
                                                 paused: state.isPaused, settings: s)
                                            .id(WordAnchor(word: w))
                                    }
                                }
                            }
                            if state.isFinished, !doc.words.isEmpty {
                                Text("\u{2014} end \u{2014}")
                                    .font(.system(size: s.fontSize * 0.6, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.5))
                                    .frame(maxWidth: .infinity)
                            }
                            // Room below the script, so its last row can be pinned at the top as well. A row is
                            // taller than the font size, so this is a little more than needed, never less.
                            Color.clear.frame(height: CGFloat(ReadingLine.bottomPadding(viewportHeight: viewport,
                                                                                         rowHeight: s.fontSize)))
                        }
                        .padding(.horizontal, 20)
                    }
                    // The script area starts below the grip strip. No padding inside the content: the first row
                    // then sits exactly where every later row is pinned.
                    .padding(.top, CGFloat(ReadingLine.topInset))
                    // Words on the same visual row share their top, so the script only moves when the row changes.
                    // Hover or Space pauses the cursor, not the pinning: the position stays right while paused.
                    .onChange(of: state.currentWord, initial: true) { _, _ in pin(proxy, animated: true) }
                    .onChange(of: app.scrollRequest) { _, _ in pin(proxy, animated: true) }   // Restart, nudge, mode
                    // Back from a peek ahead once reading goes on. Not in Manual mode: there the text stays where
                    // the trackpad left it (hovering the panel changes the pause state too).
                    .onChange(of: state.isPaused) { _, _ in if app.followState.mode != .manual { pin(proxy, animated: true) } }
                    .onChange(of: doc) { _, _ in repin(proxy) }
                    .onChange(of: s.fontSize) { _, _ in repin(proxy) }
                    .onChange(of: geo.size) { _, _ in repin(proxy) }
                }
                PanelGrip(visible: app.isHoveringPanel)   // drag to move; double-click snaps to the notch
                PrompterToolbar().padding(.top, 12).opacity(app.isHoveringPanel ? 1 : 0)   // below the grip strip
            }
        }
        .overlay(alignment: .topLeading) {
            if app.isRecording {
                RecordingBadge(since: app.recordingStartedAt).foregroundStyle(.white).padding(8).allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) { LevelBeam(monitor: app.level).frame(height: 3) }
        .onHover { app.setHoveringPanel($0) }
    }

    /// Pins the row of the current word to the top of the script area (`ReadingLine`). A word's top is its row's
    /// top, so `anchor: .top` on the word pins the row. A short ease-out keeps the row change snappy; a new scroll
    /// while one is still running retargets it instead of queueing behind it.
    private func pin(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let word = ReadingLine.pinnedWord(current: app.followState.currentWord,
                                                wordCount: app.document.words.count) else { return }
        if animated {
            withAnimation(.easeOut(duration: ReadingLine.scrollDuration)) {
                proxy.scrollTo(WordAnchor(word: word), anchor: .top)
            }
        } else {
            proxy.scrollTo(WordAnchor(word: word), anchor: .top)
        }
    }

    /// The layout changed (new script, font size, panel size): pin at once, and again once the new layout is in.
    private func repin(_ proxy: ScrollViewProxy) {
        pin(proxy, animated: false)
        Task { @MainActor in pin(proxy, animated: false) }
    }

    struct Line { let index: Int; let words: [Int] }

    private func lines(_ doc: ScriptDocument) -> [Line] {
        Dictionary(grouping: doc.words.indices, by: { doc.words[$0].lineIndex })
            .map { Line(index: $0.key, words: $0.value.sorted()) }
            .sorted { $0.index < $1.index }
    }

    private func style(_ index: Int, _ state: FollowState) -> WordView.Style {
        guard let current = state.currentWord else { return .spoken }   // finished: everything has been read
        if index < current { return .spoken }
        if index == current { return .current }
        return state.lookAhead.contains(index) ? .lookAhead : .upcoming
    }
}

/// Scroll target for one word. Its own type, so it cannot collide with the paragraph indices used by `ForEach`.
struct WordAnchor: Hashable { let word: Int }

/// One script word. Spoken 45%, current bold + highlight colour + underline, look-ahead full colour on a
/// highlight tint, upcoming 85% (spec §7.5).
struct WordView: View {
    enum Style { case spoken, current, lookAhead, upcoming }
    let text: String
    let style: Style
    let paused: Bool
    let settings: AppSettings

    var body: some View {
        // The hidden bold copy fixes the word's footprint, so lines do not re-wrap as the bold highlight moves.
        Text(text).bold().hidden()
            .overlay(alignment: .leading) { visible.fixedSize() }
            .font(.system(size: settings.fontSize, design: .rounded))
            .padding(.horizontal, 2)
            .background(style == .lookAhead ? Color(hex: settings.highlightColorHex).opacity(0.22) : .clear,
                        in: RoundedRectangle(cornerRadius: 5))
    }

    @ViewBuilder private var visible: some View {
        let base = Color(hex: settings.textColorHex)
        let highlight = Color(hex: settings.highlightColorHex)
        switch style {
        case .spoken: Text(text).foregroundStyle(base.opacity(0.45))
        case .current:
            Text(text).bold().underline(true, color: highlight)
                .foregroundStyle(highlight.opacity(paused ? 0.7 : 1))
        case .lookAhead: Text(text).foregroundStyle(base)
        case .upcoming: Text(text).foregroundStyle(base.opacity(0.85))
        }
    }
}

/// Wraps its subviews left to right. The row maths are `FlowMath.place` in PrompterCore (unit-tested).
struct FlowLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let (placement, sizes) = arrange(subviews, width: width)
        let used = zip(placement.x, sizes).map { CGFloat($0) + $1.width }.max() ?? 0
        return CGSize(width: width.isFinite ? width : used, height: CGFloat(placement.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (placement, _) = arrange(subviews, width: bounds.width)
        for (i, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + CGFloat(placement.x[i]), y: bounds.minY + CGFloat(placement.y[i])),
                       anchor: .topLeading, proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (FlowMath.Placement, [CGSize]) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let rowHeight = sizes.map(\.height).max() ?? 0
        let placement = FlowMath.place(widths: sizes.map { Double($0.width) }, rowHeight: Double(rowHeight),
                                       maxWidth: Double(width), spacing: Double(spacing), lineSpacing: Double(lineSpacing))
        return (placement, sizes)
    }
}

/// Red dot plus elapsed time, shown while recording (a Short must stay under its length limit).
struct RecordingBadge: View {
    let since: Date?
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(.red).frame(width: 10, height: 10)
            if let since {
                TimelineView(.periodic(from: since, by: 1)) { context in
                    let seconds = max(0, Int(context.date.timeIntervalSince(since)))
                    Text(String(format: "%d:%02d", seconds / 60, seconds % 60)).monospacedDigit()
                }
            }
        }
        .font(.system(size: 13, weight: .semibold, design: .rounded))   // colour from the call site (panel vs window)
    }
}

/// Hover toolbar: follow on/off, mode, font size.
struct PrompterToolbar: View {
    @Environment(AppState.self) private var app
    var body: some View {
        HStack(spacing: 8) {
            Button { app.toggleManualPause() } label: { Image(systemName: app.isManuallyPaused ? "play.fill" : "pause.fill") }
            Picker("", selection: Binding(get: { app.settings.followMode }, set: { app.setMode($0) })) {
                Text("Voice").tag(FollowMode.voice); Text("Timed").tag(FollowMode.timed); Text("Manual").tag(FollowMode.manual)
            }.pickerStyle(.segmented).frame(width: 180)
            Button { app.settings.fontSize = max(18, app.settings.fontSize - 2) } label: { Image(systemName: "textformat.size.smaller") }
            Button { app.settings.fontSize = min(72, app.settings.fontSize + 2) } label: { Image(systemName: "textformat.size.larger") }
        }
        .buttonStyle(.borderless).padding(6).background(.ultraThinMaterial, in: Capsule()).padding(6)
    }
}

extension Color {
    /// "#RRGGBB" -> Color (falls back to white).
    init(hex: String) {
        let v = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0xFFFFFF
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

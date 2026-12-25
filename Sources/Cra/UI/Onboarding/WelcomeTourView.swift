import SwiftUI

// The tour after the last page, or from Help ▸ Welcome to Cra: three things Cra does, each tried by hand in a small
// browser drawn on the picture. Show Me has a pointer do it. The rules (order, colours, sounds) are WelcomeWindow's and
// WelcomeSound's in CraCore; the pages in the small browser are made up.

struct WelcomeTourView: View {
    let model: ImportFlowModel
    let c: ImportColors

    var body: some View {
        let chapter = model.chapter
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 12) {
                Text(chapter.title)
                    .font(.system(size: WelcomeLook.chapterTitle, weight: .regular, design: .serif))
                    .tracking(-0.6)
                    .foregroundStyle(c.title)
                    .comesIn(0)
                Text(chapter.text)
                    .foregroundStyle(c.body)
                    .comesIn(1)
                Text(model.chapterTried ? chapter.afterwards : chapter.task)
                    .fontWeight(.medium)
                    .foregroundStyle(c.title)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: Design.Motion.fade), value: model.chapterTried)
                    .comesIn(2)
            }
            .font(.system(size: WelcomeLook.chapterText))
            .lineSpacing(2.5)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: WelcomeLook.chapterWidth, alignment: .leading)
            .offset(x: ImportMetrics.inset, y: 140)
            .id(chapter)
            .transition(.asymmetric(insertion: .identity, removal: .opacity))

            HStack(spacing: 6) {
                if !model.chapterTried {
                    SecondaryButton(title: L10n.tr("Show Me"), c: c, key: .space) { model.showHow() }
                }
                Spacer(minLength: 0)
                PrimaryButton(title: chapter.next == nil ? L10n.tr("Start browsing") : L10n.tr("Continue"), c: c, enabled: true, width: 172) {
                    model.continueFromChapter()
                }
            }
            .frame(width: WelcomeLook.chapterWidth)
            .offset(x: ImportMetrics.inset, y: ImportMetrics.buttonTop)

            TourBrowser(model: model, chapter: chapter, c: c)
                .frame(width: WelcomeWindow.demo.width, height: WelcomeWindow.demo.height)
                .offset(x: WelcomeWindow.demo.minX, y: WelcomeWindow.demo.minY)
                .id(chapter)
                .transition(.opacity)
        }
    }
}

private extension WelcomeWindow.Chapter {
    var title: String {
        switch self {
        case .clear: L10n.tr("Tabs that don’t pile up")
        case .together: L10n.tr("Two pages, one tab")
        case .chat: L10n.tr("Ask the page you’re on")
        }
    }

    var text: String {
        switch self {
        case .clear: L10n.tr("They sit at the side. Pinned ones stay. The rest are only recent.")
        case .together: L10n.tr("What belongs together can stay together, side by side.")
        case .chat: L10n.tr("The chat runs on the AI tool you already have, such as Claude Code or Codex. It gets only what you add.")
        }
    }

    var task: String {
        switch self {
        case .clear: L10n.tr("Press Clear in the window.")
        case .together: L10n.tr("Drag Flights onto the Lisbon tab.")
        case .chat: L10n.tr("Press the arrow to ask.")
        }
    }

    var afterwards: String {
        switch self {
        case .clear: L10n.tr("They went into search, at the top. Type a word and any of them is back.")
        case .together: L10n.tr("The trip and its flights are one tab now. Take one out whenever you like.")
        case .chat: L10n.tr("It read both pages in the tab to answer.")
        }
    }
}

// MARK: - The small browser

/// A page in the small browser's sidebar.
private struct TourPage: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let colour: Color

    static var mail: TourPage { TourPage(id: "mail", name: L10n.tr("Mail"), symbol: "envelope.fill", colour: Color(hex: "#3f6df5")) }
    static var plan: TourPage { TourPage(id: "plan", name: L10n.tr("Week plan"), symbol: "note.text", colour: Color(hex: "#e6a51c")) }
    static var lisbon: TourPage { TourPage(id: "lisbon", name: L10n.tr("Lisbon"), symbol: "suitcase.fill", colour: Color(hex: "#f0574f")) }
    static var flights: TourPage { TourPage(id: "flights", name: L10n.tr("Flights"), symbol: "airplane", colour: Color(hex: "#2f9fd8")) }
    static var stew: TourPage { TourPage(id: "stew", name: L10n.tr("Fish stew"), symbol: "fork.knife", colour: Color(hex: "#3fa76c")) }
    static var trains: TourPage { TourPage(id: "trains", name: L10n.tr("Train times"), symbol: "tram.fill", colour: Color(hex: "#8f63e8")) }
    static var museum: TourPage { TourPage(id: "museum", name: L10n.tr("Tile museum"), symbol: "photo.fill", colour: Color(hex: "#d9589a")) }
}

/// Where the small browser's parts are, in its own points, for the pointer and for what flies.
private enum TourPlace {
    static let space = "tourBrowser"
    static let side: CGFloat = WelcomeLook.demoSide
    static let inset: CGFloat = 8
    static let pinnedTitle: CGFloat = 42
    static let recentsTitle: CGFloat = 136
    static let search = CGPoint(x: inset + side - 14, y: 21)
    static let clear = CGPoint(x: inset + side - 25, y: recentsTitle + 12)
    static let panes = CGRect(x: inset + side + inset, y: WelcomeLook.demoMargin,
                              width: WelcomeWindow.demo.width - side - 2 * inset - WelcomeLook.demoMargin,
                              height: WelcomeWindow.demo.height - 2 * WelcomeLook.demoMargin)
    static let ask = CGPoint(x: panes.maxX - 25, y: panes.maxY - 27)
    static let pointerStart = CGPoint(x: 330, y: 350)

    static func pinned(_ i: Int) -> CGFloat { pinnedTitle + 24 + CGFloat(i) * WelcomeLook.demoRow }
    static func recent(_ i: Int) -> CGFloat { recentsTitle + 26 + CGFloat(i) * WelcomeLook.demoRow }
    static func recentIcon(_ i: Int) -> CGPoint { CGPoint(x: inset + 16, y: recent(i) + WelcomeLook.demoRow / 2) }
    static let lisbon = CGRect(x: inset, y: recent(0), width: side, height: WelcomeLook.demoRow)
}

private struct TourBrowser: View {
    let model: ImportFlowModel
    let chapter: WelcomeWindow.Chapter
    let c: ImportColors
    /// Where Flights is while it is dragged, by hand or by the pointer.
    @State private var drag: CGPoint?
    @State private var pointer: CGPoint?
    @State private var pressing = false

    private var tried: Bool { model.chapterTried }
    private var overLisbon: Bool { drag.map { TourPlace.lisbon.insetBy(dx: 0, dy: -8).contains($0) || TourPlace.panes.contains($0) } ?? false }
    private var recents: [TourPage] {
        switch chapter {
        case .clear: [.lisbon, .flights, .stew, .trains, .museum]
        case .together: [.lisbon, .flights, .stew]
        case .chat: [.lisbon, .stew]
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: WelcomeLook.demoCorner, style: .continuous)
        let accent = Color(hex: chapter == .chat ? LightWaves.markColours[3] : chapter.colour)
        ZStack(alignment: .topLeading) {
            shape.fill(c.background)
            shape.fill(accent.opacity(WelcomeLook.demoTint))
            shape.strokeBorder(c.rowBorder, lineWidth: 0.5)
            sidebar(accent)
            TourPanes(chapter: chapter, tried: tried, accent: accent, c: c) { model.tried() }
                .frame(width: TourPlace.panes.width, height: TourPlace.panes.height)
                .offset(x: TourPlace.panes.minX, y: TourPlace.panes.minY)
            if chapter == .clear { flyers }
            if let drag {
                TourRow(pages: [.flights], open: true, c: c)
                    .frame(width: 104)
                    .position(drag)
                    .allowsHitTesting(false)
            }
            if let pointer {
                Image(nsImage: NSCursor.arrow.image)
                    .scaleEffect(pressing ? 0.85 : 1.2, anchor: .topLeading)
                    .offset(x: pointer.x, y: pointer.y)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
        .compositingGroup()
        .shadow(color: .black.opacity(Design.Shadow.popover.opacity), radius: WelcomeLook.demoShadow, y: WelcomeLook.demoShadow / 2)
        .coordinateSpace(name: TourPlace.space)
        .onChange(of: model.showingHow) { _, on in if on { Task { await showHow() } } }
    }

    private func sidebar(_ accent: Color) -> some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 6) {
                ForEach(["#FF5F57", "#FEBC2E", "#28C840"], id: \.self) { Circle().fill(Color(hex: $0)).frame(width: 9, height: 9) }
            }
            .offset(x: TourPlace.inset + 6, y: 17)
            Image(systemName: "magnifyingglass")
                .font(.system(size: WelcomeLook.demoText, weight: .semibold))
                .foregroundStyle(c.title)
                .modifier(Landing(count: tried && chapter == .clear ? recents.count - 1 : 0))
                .position(TourPlace.search)
            title(L10n.tr("Pinned")).offset(x: TourPlace.inset + 7, y: TourPlace.pinnedTitle)
            ForEach(Array([TourPage.mail, .plan].enumerated()), id: \.element.id) { i, page in
                TourRow(pages: [page], open: false, c: c).offset(x: TourPlace.inset, y: TourPlace.pinned(i))
            }
            title(L10n.tr("Recents")).offset(x: TourPlace.inset + 7, y: TourPlace.recentsTitle)
            if chapter == .clear {
                Button { model.tried() } label: {
                    Text(L10n.tr("Clear")).font(.system(size: WelcomeLook.demoSmall, weight: .semibold)).foregroundStyle(c.title)
                        .frame(width: 48, height: 22)
                        .background(RoundedRectangle(cornerRadius: WelcomeLook.keyCorner, style: .continuous).fill(c.secondaryFill))
                }
                .buttonStyle(.plain)
                .modifier(Nudge(on: !tried, corner: WelcomeLook.keyCorner, colour: accent))
                .position(TourPlace.clear)
            }
            ForEach(Array(recents.enumerated()), id: \.element.id) { i, page in
                let paired = page.id == "lisbon" && (chapter == .chat || chapter == .together && tried)
                TourRow(pages: paired ? [page, .flights] : [page], open: i == 0, c: c)
                    .overlay {
                        if i == 0, overLisbon {
                            RoundedRectangle(cornerRadius: WelcomeLook.demoRowCorner, style: .continuous).strokeBorder(accent, lineWidth: WelcomeLook.ringWidth)
                        }
                    }
                    .modifier(Nudge(on: chapter == .together && page.id == "flights" && !tried && drag == nil,
                                    corner: WelcomeLook.demoRowCorner, colour: accent))
                    .opacity(opacity(of: page))
                    .offset(x: TourPlace.inset, y: TourPlace.recent(row(of: page, at: i)))
                    .animation(ReduceMotion.isOn ? nil : .spring(Design.Motion.settle), value: tried)
                    .gesture(dragFlights, including: chapter == .together && page.id == "flights" && !tried ? .gesture : .none)
                    .accessibilityAction { if chapter == .together, page.id == "flights" { model.tried() } }
            }
        }
    }

    private func title(_ s: String) -> some View {
        Text(s).font(.system(size: WelcomeLook.demoSmall, weight: .semibold)).foregroundStyle(c.body).frame(height: 24)
    }

    /// Cleared tabs leave, and Flights once it is in Lisbon's tab; while it is dragged it stays, faded.
    private func opacity(of page: TourPage) -> Double {
        if tried, chapter == .clear, page.id != "lisbon" { return 0 }
        guard chapter == .together, page.id == "flights" else { return 1 }
        return tried ? 0 : drag == nil ? 1 : WelcomeLook.demoLifted
    }

    /// The row under Flights closes up once it has gone.
    private func row(of page: TourPage, at i: Int) -> Int { chapter == .together && tried && i > 1 ? i - 1 : i }

    private var flyers: some View {
        ForEach(Array(recents.enumerated().dropFirst()), id: \.element.id) { i, page in
            TourIcon(page: page)
                .modifier(Flight(from: TourPlace.recentIcon(i), to: TourPlace.search, progress: tried ? 1 : 0))
                .animation(ReduceMotion.isOn || !tried ? nil : .linear(duration: WelcomeLook.flight).delay(Double(i - 1) * WelcomeLook.flightStagger),
                           value: tried)
                .allowsHitTesting(false)
        }
    }

    private var dragFlights: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(TourPlace.space))
            .onChanged { drag = $0.location }
            .onEnded { _ in
                let landed = overLisbon
                drag = nil
                if landed { model.tried() }
            }
    }

    /// The pointer comes in, goes to the thing, and does it.
    private func showHow() async {
        let still = ReduceMotion.isOn
        func go(to p: CGPoint, over seconds: Double) async {
            withAnimation(still ? nil : .timingCurve(0.45, 0, 0.15, 1, duration: seconds)) {
                pointer = p
                if drag != nil { drag = p }
            }
            try? await Task.sleep(for: .seconds(seconds))
        }
        let target = switch chapter {
        case .clear: TourPlace.clear
        case .together: TourPlace.recentIcon(1)
        case .chat: TourPlace.ask
        }
        withAnimation(.easeOut(duration: Design.Motion.fade)) { pointer = TourPlace.pointerStart }
        await go(to: target, over: WelcomeLook.pointerMove)
        withAnimation(.easeOut(duration: Design.Motion.press)) { pressing = true }
        try? await Task.sleep(for: .seconds(WelcomeLook.pointerPress))
        // Done by hand meanwhile: the pointer has nothing left to show.
        if chapter == .together, !tried {
            drag = target
            await go(to: CGPoint(x: TourPlace.lisbon.midX, y: TourPlace.lisbon.midY), over: WelcomeLook.pointerDrag)
            drag = nil
        }
        if model.chapter == chapter { model.tried() }
        withAnimation(.easeOut(duration: Design.Motion.press)) { pressing = false }
        try? await Task.sleep(for: .seconds(WelcomeLook.pointerMove))
        withAnimation(.easeOut(duration: Design.Motion.fade)) { pointer = nil }
    }
}

private struct TourIcon: View {
    let page: TourPage
    var body: some View {
        Image(systemName: page.symbol)
            .font(.system(size: WelcomeLook.demoIcon, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 16, height: 16)
            .background(RoundedRectangle(cornerRadius: Design.Radius.badge, style: .continuous).fill(page.colour))
    }
}

/// A tab of one page, or of two.
private struct TourRow: View {
    let pages: [TourPage]
    let open: Bool
    let c: ImportColors
    var body: some View {
        HStack(spacing: 7) {
            HStack(spacing: -5) { ForEach(pages) { TourIcon(page: $0) } }
            Text(pages[0].name).font(.system(size: WelcomeLook.demoText)).foregroundStyle(c.title).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(width: open && pages.count == 1 && pages[0].id == "flights" ? nil : TourPlace.side, height: WelcomeLook.demoRow)
        .background {
            if open { RoundedRectangle(cornerRadius: WelcomeLook.demoRowCorner, style: .continuous).fill(c.background) }
        }
        .contentShape(Rectangle())
    }
}

// MARK: - The small browser's pages

private struct TourPanes: View {
    let chapter: WelcomeWindow.Chapter
    let tried: Bool
    let accent: Color
    let c: ImportColors
    let ask: () -> Void

    var body: some View {
        let gap = WelcomeLook.demoMargin
        let two = chapter == .chat || chapter == .together && tried
        let half = (TourPlace.panes.width - gap) / 2
        HStack(spacing: two ? gap : 0) {
            pane { if chapter == .chat { flights } else { lisbon } }
                .frame(width: two ? half : TourPlace.panes.width)
            pane { if chapter == .chat { TourChat(tried: tried, accent: accent, c: c, ask: ask) } else { flights } }
                .frame(width: two ? half : 0)
                .opacity(two ? 1 : 0)
        }
        .animation(ReduceMotion.isOn ? nil : .spring(Design.Motion.settle), value: two)
    }

    private func pane(@ViewBuilder _ content: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: WelcomeLook.demoPaneCorner, style: .continuous)
        return content()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(shape.fill(c.background))
            .clipShape(shape)
            .overlay(shape.strokeBorder(c.rowBorder, lineWidth: 0.5))
    }

    private func words(_ title: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: WelcomeLook.demoTitle, weight: .regular, design: .serif)).foregroundStyle(c.title)
            ForEach(lines, id: \.self) { Text($0).font(.system(size: WelcomeLook.demoText)).foregroundStyle(c.body) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var lisbon: some View {
        VStack(alignment: .leading, spacing: 12) {
            TourHouses().frame(height: 92)
                .clipShape(RoundedRectangle(cornerRadius: Design.Radius.dialogButton, style: .continuous))
            words(L10n.tr("Three days in Lisbon"),
                  [L10n.tr("Alfama on foot, the tile museum, then the ferry to Cacilhas for dinner."), L10n.tr("Hotel check-in is from noon.")])
        }
        .padding(12)
    }

    private var flights: some View {
        VStack(alignment: .leading, spacing: 8) {
            words(L10n.tr("To Lisbon"), [L10n.tr("Friday")])
            HStack { Text(L10n.tr("Leaves")); Spacer(); Text(L10n.tr("Lands")) }.foregroundStyle(c.body)
            ForEach([("07:10", "10:05"), ("09:40", "12:35"), ("14:20", "17:15")], id: \.0) { leaves, lands in
                Rectangle().fill(c.rowBorder).frame(height: 0.5)
                HStack { Text(verbatim: leaves); Spacer(); Text(verbatim: lands).fontWeight(.semibold) }.foregroundStyle(c.title)
            }
        }
        .font(.system(size: WelcomeLook.demoText))
        .lineLimit(1)
        .padding(12)
    }
}

/// Lisbon in flat shapes: a sky, the river, three houses on a quay.
private struct TourHouses: View {
    var body: some View {
        Canvas { ctx, size in
            func fill(_ points: [CGPoint], _ hex: String) {
                var p = Path()
                p.addLines(points)
                p.closeSubpath()
                ctx.fill(p, with: .color(Color(hex: hex)))
            }
            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ hex: String) {
                ctx.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(Color(hex: hex)))
            }
            box(0, 0, size.width, size.height, "#ffd9a0")
            ctx.fill(Path(ellipseIn: CGRect(x: size.width * 0.72 - 17, y: 17, width: 34, height: 34)), with: .color(Color(hex: "#fff4d6")))
            box(0, 58, size.width, size.height - 58, "#6fa8d6")
            for (x, y, w) in [(24.0, 44.0, 26.0), (54, 34, 22), (80, 48, 30)] {
                box(x, y, w, 76 - y, "#ffffff")
                fill([CGPoint(x: x - 4, y: y + 1), CGPoint(x: x + w / 2, y: y - 11), CGPoint(x: x + w + 4, y: y + 1)], "#e2694f")
            }
            fill([CGPoint(x: 0, y: 74), CGPoint(x: 134, y: 74), CGPoint(x: 156, y: size.height), CGPoint(x: 0, y: size.height)], "#cf8a5a")
        }
        .accessibilityHidden(true)
    }
}

/// The chat beside the page: the question goes up as a message, dots while it thinks, then the answer word by word.
private struct TourChat: View {
    let tried: Bool
    let accent: Color
    let c: ImportColors
    let ask: () -> Void
    @State private var answering: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Spacer(minLength: 0)
            if tried {
                Text(question)
                    .foregroundStyle(c.title)
                    .padding(.horizontal, 11).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: WelcomeLook.demoBubble, style: .continuous).fill(accent.opacity(WelcomeLook.demoBubbleTint)))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .transition(ReduceMotion.isOn ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                if let answering { answer(since: answering) } else { ProgressView().controlSize(.mini).frame(height: 18) }
            }
            HStack(alignment: .bottom, spacing: 6) {
                Text(tried ? L10n.tr("Ask about this tab") : question)
                    .foregroundStyle(tried ? c.body : c.title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: ask) {
                    Image(systemName: "arrow.up").font(.system(size: WelcomeLook.demoSmall, weight: .bold)).foregroundStyle(c.primaryText)
                        .frame(width: 24, height: 24)
                        .background(RoundedRectangle(cornerRadius: Design.Radius.dialogButton, style: .continuous).fill(c.primaryFill))
                }
                .buttonStyle(.plain)
                .disabled(tried)
                .accessibilityLabel(L10n.tr("Ask"))
            }
            .padding(8)
            .overlay(RoundedRectangle(cornerRadius: WelcomeLook.demoRowCorner, style: .continuous).strokeBorder(c.rowBorder, lineWidth: 1))
            .modifier(Nudge(on: !tried, corner: WelcomeLook.demoRowCorner, colour: accent))
        }
        .font(.system(size: WelcomeLook.demoText))
        .fixedSize(horizontal: false, vertical: false)
        .padding(7)
        .animation(ReduceMotion.isOn ? .easeOut(duration: Design.Motion.fade) : .spring(Design.Motion.settle), value: tried)
        .task(id: tried) {
            guard tried else { return }
            try? await Task.sleep(for: .seconds(WelcomeLook.think))
            if !Task.isCancelled { answering = Date() }
        }
    }

    private var question: String { L10n.tr("Which flight lands before check-in?") }

    private func answer(since start: Date) -> some View {
        let words = L10n.tr("The 07:10. It lands at 10:05, two hours before your hotel opens check-in at noon.").split(separator: " ").map(String.init)
        return TimelineView(.animation) { context in
            let t = ReduceMotion.isOn ? .infinity : context.date.timeIntervalSince(start)
            words.enumerated().reduce(Text(verbatim: "")) { text, word in
                let shown = min(max((t - Double(word.offset) * WelcomeLook.word) / WelcomeLook.wordFade, 0), 1)
                return text + Text(verbatim: word.element + " ").foregroundColor(c.ink.opacity(shown))
            }
            .lineSpacing(1.5)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Movements

/// A cleared tab's icon on its way to the search button.
private struct Flight: ViewModifier, Animatable {
    let from: CGPoint
    let to: CGPoint
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(1.15 - 0.65 * progress)
            .position(WelcomeWindow.flight(from: from, to: to, progress))
            .opacity(progress > 0 && progress < 0.95 ? 1 : 0)
    }
}

/// The search button gives a little as each tab arrives.
private struct Landing: ViewModifier {
    let count: Int
    @State private var arrived = 0

    func body(content: Content) -> some View {
        content
            .symbolEffect(.bounce, options: .speed(2), value: arrived)
            .task(id: count) {
                guard count > 0, !ReduceMotion.isOn else { return }
                try? await Task.sleep(for: .seconds(WelcomeLook.flight))
                for _ in 0..<count where !Task.isCancelled {
                    arrived += 1
                    try? await Task.sleep(for: .seconds(WelcomeLook.flightStagger))
                }
            }
    }
}

/// What to press next, with a ring that breathes round it; a still ring with Reduce Motion on.
private struct Nudge: ViewModifier {
    let on: Bool
    let corner: CGFloat
    let colour: Color
    @State private var wide = false

    func body(content: Content) -> some View {
        content.overlay {
            if on {
                RoundedRectangle(cornerRadius: corner + WelcomeLook.ringGap, style: .continuous)
                    .strokeBorder(colour, lineWidth: WelcomeLook.ringGap)
                    .padding(-WelcomeLook.ringGap)
                    .opacity(wide || ReduceMotion.isOn ? WelcomeLook.nudge : 0)
                    .allowsHitTesting(false)
                    .onAppear {
                        guard !ReduceMotion.isOn else { return }
                        withAnimation(.easeInOut(duration: WelcomeLook.nudgeBeat).repeatForever(autoreverses: true)) { wide = true }
                    }
            }
        }
    }
}

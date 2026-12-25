import SwiftUI

/// The welcome window and the import: one picture under everything (LightPicture), which fills the window on the cover and
/// the last page and draws aside for the words in between.
struct ImportFlowView: View {
    @Bindable var model: ImportFlowModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = ImportColors(dark: scheme == .dark)
        ZStack(alignment: .topLeading) {
            LightPicture(colour: model.pictureColour, dark: c.dark, intro: model.intro)
            if let intro = model.intro {
                // The first launch's intro over the cover (#1877): the cover's words wait under it and come in as the
                // intro's mark lands in the cover's own mark's place.
                TimelineView(.animation) { context in
                    let frame = intro.frame(at: context.date)
                    ZStack(alignment: .topLeading) {
                        flow(c)
                            .environment(\.coverReveal, frame.cover)
                            .disabled(frame.cover.button < 1)
                        FirstLaunchIntroView(player: intro, frame: frame)
                    }
                }
            } else {
                flow(c)
            }
        }
        .frame(width: ImportWindowController.size.width, height: ImportWindowController.size.height)
        .coordinateSpace(name: ChoiceFrames.space)
        .onPreferenceChange(ChoiceFrames.self) { [keys = model.keys] choices in
            MainActor.assumeIsolated { keys.choices = choices }
        }
        .environment(model.keys)
        .environment(\.getsReady, model.purpose != .importOnly)
        .ignoresSafeArea()
        // Back from System Settings with Full Disk Access on: read the picked browser again.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.recheckFullDiskAccess()
        }
    }

    /// The picture drawing aside or opening, and the mark with it.
    private var turn: Animation? {
        ReduceMotion.isOn ? nil : .timingCurve(0.5, 0, 0.1, 1, duration: WelcomeWindow.turn)
    }

    private func flow(_ c: ImportColors) -> some View {
        let page = model.page
        let wait = model.turning && !ReduceMotion.isOn ? WelcomeWindow.wordsAfterTurn : 0
        let late = AnyTransition.opacity.animation(.easeOut(duration: WelcomeWindow.artFade).delay(wait))
        return ZStack(alignment: .topLeading) {
            // The column slides in over the picture, so the waves never stop or jump.
            c.background
                .frame(width: WelcomeWindow.column(.step), height: ImportWindowController.size.height)
                .offset(x: WelcomeWindow.column(page) - WelcomeWindow.column(.step))
                .animation(turn, value: page)
            switch page {
            case .whole:
                Group {
                    if model.step == .cover { CoverStep(model: model, c: c) } else { OutroStep(model: model, c: c) }
                }
                .transition(.asymmetric(insertion: late, removal: .opacity))
            case .step:
                ImportArtPanel(model: model, colors: c)
                    .frame(width: ImportWindowController.size.width - ImportMetrics.artX, height: ImportWindowController.size.height)
                    .offset(x: ImportMetrics.artX)
                    .transition(.asymmetric(insertion: late, removal: .opacity))
                step(c)
                    .frame(width: ImportMetrics.columnWidth + 2, height: ImportWindowController.size.height, alignment: .topLeading)
                    .offset(x: ImportMetrics.inset)
                    .environment(\.wordsWait, wait)
                    .environment(\.besideMark, model.purpose != .importOnly)
                    .id(model.step)
                    .transition(.asymmetric(insertion: late, removal: .opacity.combined(with: .offset(x: model.forward ? -16 : 16))))
            case .tour:
                WelcomeTourView(model: model, c: c)
                    .environment(\.wordsWait, wait)
                    .transition(.asymmetric(insertion: late, removal: .opacity))
            }
            if model.purpose != .importOnly {
                WelcomeMark(place: WelcomeWindow.mark(page)).animation(turn, value: page)
                if let done = model.progress { ProgressLine(done: done, c: c).transition(.opacity) }
            }
            if model.step == .tour && model.firstRun {
                SecondaryButton(title: L10n.tr("Skip"), c: c, key: .escape, onPicture: true) { model.finish() }
                    .frame(width: 92)
                    .offset(x: ImportWindowController.size.width - 92 - 16, y: 16)
                    .transition(.opacity)
            } else if !model.firstRun && model.intro == nil && (model.step != .progress || model.finished) {
                CloseButton(c: c) { model.onClose() }
                    .offset(x: 887, y: 16)
            }
        }
        .frame(width: ImportWindowController.size.width, height: ImportWindowController.size.height)
    }

    @ViewBuilder private func step(_ c: ImportColors) -> some View {
        switch model.step {
        case .defaultBrowser: DefaultBrowserStep(model: model, c: c)
        case .privacy: PrivacyStep(model: model, c: c)
        case .source: SourceStep(model: model, c: c)
        case .safariExport, .passwordsFile: ExportedFileStep(model: model, c: c)
        case .unlock: UnlockStep(model: model, c: c)
        case .spaces: SpacesStep(model: model, c: c)
        case .extensions: ExtensionsStep(model: model, c: c)
        case .progress: ProgressStep(model: model, c: c)
        case .credentialsResult: CredentialsResultStep(model: model, c: c)
        case .pinnedTabs: PinnedTabsStep(model: model, c: c)
        case .personalization: PersonalizationStep(model: model, c: c)
        case .cover, .outro, .tour: EmptyView()
        }
    }
}

/// The app's mark: large in the middle of the picture, small in the column's corner. The intro draws it until it lands.
private struct WelcomeMark: View {
    let place: CGRect
    @Environment(\.coverReveal) private var reveal

    var body: some View {
        let size = FirstLaunchIntro.coverMark.width
        BrandMark(size: size)
            .scaleEffect(place.width / size)
            .position(x: place.midX, y: place.midY)
            .opacity(reveal.mark)
            .allowsHitTesting(false)
    }
}

/// How far along the setup or the tour is.
private struct ProgressLine: View {
    let done: Double
    let c: ImportColors

    var body: some View {
        let line = WelcomeLook.progress
        ZStack(alignment: .leading) {
            Capsule().fill(c.secondaryFill)
            Capsule().fill(c.title).frame(width: line.width * done)
        }
        .frame(width: line.width, height: line.height)
        .animation(ReduceMotion.isOn ? nil : .spring(Design.Motion.settle), value: done)
        .offset(x: line.minX, y: line.minY)
        .accessibilityHidden(true)
    }
}

private struct BesideMarkKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// The mark stands in the column's corner: Back goes to its right.
    var besideMark: Bool {
        get { self[BesideMarkKey.self] }
        set { self[BesideMarkKey.self] = newValue }
    }
}

extension Animation {
    /// One of the design system's springs.
    static func spring(_ s: Design.Spring) -> Animation { .spring(response: s.response, dampingFraction: s.damping) }
}

// MARK: - Steps

struct StepHeader: View {
    let title: String
    let subtitle: String
    let c: ImportColors
    var body: some View {
        // Dia sets these in Exposure; New York is the closest face macOS ships.
        Text(title)
            .font(.system(size: 29, weight: .regular, design: .serif))
            .tracking(-0.6)
            .foregroundStyle(c.title)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: ImportMetrics.columnWidth, height: 36, alignment: .leading)
            .offset(y: ImportMetrics.titleTop)
            .comesIn(0)
        Text(subtitle)
            .font(.system(size: 15))
            .lineSpacing(2.5)
            .foregroundStyle(c.body)
            .frame(width: 431, height: 46, alignment: .topLeading)
            .offset(y: ImportMetrics.subtitleTop)
            .comesIn(1)
    }
}

/// Dia's NewDefaultBrowserView: its DefaultBrowserCheckboxRows (title and subtitle over the rebrand row background)
/// under a two-line title, without Dia's Add to Dock row, which restarted the Dock (#1962).
private struct DefaultBrowserStep: View {
    @Bindable var model: ImportFlowModel
    let c: ImportColors
    var body: some View {
        let system = model.system
        ZStack(alignment: .topLeading) {
            Text(L10n.tr("Fast, secure, and packed with all your browser essentials"))
                .font(.system(size: 29, weight: .regular, design: .serif))
                .tracking(-0.6)
                .foregroundStyle(c.title)
                .lineLimit(2)
                .lineSpacing(1)
                .frame(width: ImportMetrics.columnWidth, alignment: .topLeading)
                .offset(y: ImportMetrics.titleTop)
                .comesIn(0)
            VStack(alignment: .leading, spacing: 8) {
                SelectableRow(c: c, checked: system.isDefaultBrowser || model.setAsDefault, disabled: system.isDefaultBrowser,
                              toggle: { model.setAsDefault.toggle() }) {
                    RowTitle(title: L10n.tr("Set Cra as default browser"),
                             caption: system.isDefaultBrowser ? L10n.tr("Cra already opens your links") : L10n.tr("Open links and web pages in Cra by default"), c: c)
                }
                SelectableRow(c: c, checked: model.launchAtLogin.isOn(current: system.launchesAtLogin),
                              toggle: { model.launchAtLogin.toggle(current: system.launchesAtLogin) }) {
                    RowTitle(title: L10n.tr("Open Cra at login"), caption: L10n.tr("Automatically open Cra when you sign in"), c: c)
                }
            }
            .frame(width: ImportMetrics.columnWidth)
            .offset(y: ImportMetrics.listTop)
            .comesIn(1)
            if let err = model.systemError {
                Text(err).font(.system(size: 12)).foregroundStyle(.red.opacity(0.8))
                    .frame(width: ImportMetrics.columnWidth, alignment: .leading)
                    .offset(y: ImportMetrics.buttonTop - 28)
            }
            HStack(spacing: 6) {
                SecondaryButton(title: L10n.tr("Skip"), c: c, key: model.firstRun ? .escape : nil) { model.continueFromDefaultBrowser(applying: false) }
                    .frame(width: 146)
                PrimaryButton(title: system.isPromptingDefault ? L10n.tr("Confirm in the macOS dialog") : L10n.tr("Continue"),
                              c: c, enabled: !model.applyingSystemOptions, width: 290) { model.continueFromDefaultBrowser() }
            }
            .frame(width: ImportMetrics.columnWidth + 2)
            .offset(x: -1, y: ImportMetrics.buttonTop)
        }
    }
}

private struct SourceStep: View {
    let model: ImportFlowModel
    let c: ImportColors
    var body: some View {
        ZStack(alignment: .topLeading) {
            StepHeader(title: L10n.tr("Import now to get connected"),
                       subtitle: L10n.tr("Import once and stay in your flow. Your spaces, tabs, folders and extensions come with you."), c: c)
            let cols = [GridItem(.fixed(ImportMetrics.card.width), spacing: ImportMetrics.gap),
                        GridItem(.fixed(ImportMetrics.card.width))]
            // Three rows of cards fit, and a fourth shows its top past the soft edge, so the list reads as one that
            // scrolls (#1917).
            ImportList(bottom: 8, rise: ImportMetrics.sourceListRise) {
                LazyVGrid(columns: cols, alignment: .leading, spacing: ImportMetrics.gap) {
                    ForEach(model.listedSources) { s in
                        BrowserCard(source: s, model: model, c: c)
                    }
                }
            }
            if model.needsFullDiskAccess, let name = model.source?.rawValue {
                Text(L10n.tr("macOS keeps \(name)'s data from other apps. Turn on Cra in Full Disk Access, then come back here. If Cra is already on, quit and reopen Cra."))
                    .font(.system(size: 12)).foregroundStyle(c.body)
                    .frame(width: ImportMetrics.columnWidth, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: ImportMetrics.columnWidth, height: 44, alignment: .bottomLeading)
                    .offset(y: ImportMetrics.buttonTop - 52)
            } else if let err = model.loadError {
                Text(err).font(.system(size: 12)).foregroundStyle(.red.opacity(0.8))
                    .offset(y: ImportMetrics.buttonTop - 28)
            }
            // A browser macOS keeps from Cra turns Continue into the way to Full Disk Access.
            let title = model.needsFullDiskAccess ? L10n.tr("Open Full Disk Access") : L10n.tr("Continue")
            let enabled = model.needsFullDiskAccess || model.canContinueFromSource
            let action = { model.needsFullDiskAccess ? model.openFullDiskAccessSettings() : model.continueFromSource() }
            if model.firstRun {
                // Dia's onboarding offers "skip the importing process" beside Continue.
                HStack(spacing: 6) {
                    SecondaryButton(title: L10n.tr("Skip"), c: c, key: model.firstRun ? .escape : nil) { model.skipImport() }.frame(width: 146)
                    PrimaryButton(title: title, c: c, enabled: enabled, width: 290, action: action)
                }
                .frame(width: ImportMetrics.columnWidth + 2)
                .offset(x: -1, y: ImportMetrics.buttonTop)
            } else {
                PrimaryButton(title: title, c: c, enabled: enabled, action: action)
                    .offset(x: -1, y: ImportMetrics.buttonTop)
            }
        }
    }
}

private struct SpacesStep: View {
    @Bindable var model: ImportFlowModel
    let c: ImportColors
    var body: some View {
        let plan = model.plan
        let name = model.source?.rawValue ?? "Arc"
        ZStack(alignment: .topLeading) {
            BackLink(c: c) { model.go(.source) }
            StepHeader(title: L10n.tr("Select spaces to import"),
                       subtitle: model.source?.kind == .bookmarksFile ? L10n.tr("Your bookmarks come over as one space, with their folders.")
                           : L10n.tr("We'll import your \(name) spaces, tabs, and folders to Cra."), c: c)
            ImportList {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array((plan?.spaces ?? []).enumerated()), id: \.offset) { i, sp in
                        SelectableRow(c: c, checked: model.selectedSpaces.contains(i),
                                      onHover: { if $0 { model.previewSpace = i } },
                                      toggle: { model.toggleSpace(i) }) {
                            // An Icon-tab glyph (Arc, Ardia, Yab) shows as its symbol, else the emoji.
                            Group {
                                if let symbol = sp.symbol { SpaceSymbolImage(name: symbol, size: 15).foregroundStyle(c.body) }
                                else { Text(sp.emoji).font(.system(size: 18)) }
                            }
                            .frame(width: 24)
                            RowTitle(title: sp.title, caption: L10n.plural("%lld tabs", sp.itemCount), c: c)
                        }
                    }
                    if let plan, !plan.favorites.isEmpty || !plan.archive.isEmpty || model.includeSettings {
                        Text(L10n.tr("Also bring over"))
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(c.caption)
                            .padding(.top, 8).padding(.leading, 2)
                        if !plan.favorites.isEmpty {
                            SelectableRow(c: c, checked: model.includeFavorites, toggle: { model.includeFavorites.toggle() }) {
                                RowSymbol(name: "star.fill", c: c)
                                RowTitle(title: L10n.tr("Favorites"), caption: L10n.tr("\(plan.favorites.count) in your current space"), c: c)
                            }
                        }
                        if !plan.archive.isEmpty {
                            SelectableRow(c: c, checked: model.includeArchive, toggle: { model.includeArchive.toggle() }) {
                                RowSymbol(name: "archivebox.fill", c: c)
                                RowTitle(title: L10n.tr("Archived Tabs"), caption: L10n.tr("\(plan.archive.count) tabs"), c: c)
                            }
                        }
                        if !plan.settings.isEmpty {
                            SelectableRow(c: c, checked: model.includeSettings, toggle: { model.includeSettings.toggle() }) {
                                RowSymbol(name: "gearshape.fill", c: c)
                                RowTitle(title: L10n.tr("Settings"), caption: plan.settings.linkRoutes.isEmpty ? L10n.tr("Auto-archive, sidebar width and toolbar") : L10n.tr("Auto-archive, toolbar and Air Traffic Control"), c: c)
                            }
                        }
                    }
                }
            }
            PrimaryButton(title: L10n.tr("Continue"), c: c, enabled: model.hasAnythingSelected) { model.continueFromSpaces() }
                .offset(x: -1, y: ImportMetrics.buttonTop)
        }
    }
}

private struct ExtensionsStep: View {
    let model: ImportFlowModel
    let c: ImportColors
    var body: some View {
        ZStack(alignment: .topLeading) {
            BackLink(c: c) { model.go(.spaces) }
            StepHeader(title: L10n.tr("Import your extensions"),
                       subtitle: L10n.tr("Pick your essentials. You can always add more extensions later as you settle in with Cra."), c: c)
            ImportList {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(model.extensions) { e in
                        let installed = ExtensionStore.isInstalled(id: e.id)
                        // Arc keeps extensions per profile: say which profiles it goes to (#131).
                        let profiles = model.profileNames(of: e).map { " · " + L10n.list($0) } ?? ""
                        SelectableRow(c: c, checked: model.selectedExtensions.contains(e.id), toggle: { model.toggleExtension(e.id) }) {
                            ExtensionIcon(image: e.icon, size: 24, c: c)
                            RowTitle(title: e.name,
                                     caption: installed ? L10n.tr("Already in Cra · \(e.version)")
                                        : (e.isEnabled ? e.version + profiles : L10n.tr("Turned off in \(model.source?.rawValue ?? "Arc")")),
                                     c: c)
                        }
                    }
                }
            }
            HStack(spacing: 6) {
                SecondaryButton(title: L10n.tr("Skip"), c: c, key: model.firstRun ? .escape : nil) { model.startImport(withExtensions: false) }
                    .frame(width: 146)
                PrimaryButton(title: model.selectedExtensions.isEmpty ? L10n.tr("Continue") : L10n.plural("Import %lld Extensions", model.selectedExtensions.count),
                              c: c, enabled: true, width: 290) { model.startImport(withExtensions: true) }
            }
            .frame(width: ImportMetrics.columnWidth + 2)
            .offset(x: -1, y: ImportMetrics.buttonTop)
        }
    }
}

private struct ProgressStep: View {
    let model: ImportFlowModel
    let c: ImportColors
    var body: some View {
        ZStack(alignment: .topLeading) {
            Text(model.finished ? L10n.tr("Imported from \(model.source?.rawValue ?? "Arc")") : L10n.tr("Importing from \(model.source?.rawValue ?? "Arc")"))
                .font(.system(size: 29, weight: .regular, design: .serif))
                .tracking(-0.6)
                .foregroundStyle(c.title)
                .frame(width: ImportMetrics.columnWidth, height: 36, alignment: .leading)
                .offset(y: ImportMetrics.titleTop)
            HStack(spacing: 8) {
                if !model.finished { ProgressView().controlSize(.small) }
                Text(model.finished ? (model.failures.isEmpty ? L10n.tr("Everything is in place.") : L10n.tr("Some import steps failed:")) : L10n.tr("Hold on while we fetch your data"))
                    .font(.system(size: 15)).foregroundStyle(model.finished ? c.body : c.loading)
            }
            .frame(height: 22)
            .offset(y: ImportMetrics.subtitleTop)
            // Up to eight tiles: a fourth row only fits above the notes and the button when the
            // tiles are shorter.
            let compact = model.categories.count > 6
            let gap: CGFloat = compact ? 8 : ImportMetrics.gap
            let cols = [GridItem(.fixed(ImportMetrics.card.width), spacing: ImportMetrics.gap),
                        GridItem(.fixed(ImportMetrics.card.width))]
            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(columns: cols, alignment: .leading, spacing: gap) {
                    ForEach(model.categories) { CategoryTile(category: $0, c: c, height: compact ? 52 : 64) }
                }
                // The notes follow the grid, so they never run into the tiles.
                if model.finished {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(model.failures, id: \.self) { Text($0).lineLimit(2) }
                        if model.importedExtensionCount > 0 {
                            Text(L10n.tr("Cra restarts once to load your extensions. Their settings and sign-ins stay in \(model.source?.rawValue ?? "Arc")."))
                        } else if model.credentialsStaged {
                            Text(L10n.tr("Cra restarts once to bring in your passwords and sign-ins."))
                        }
                    }
                    .font(.system(size: 12)).foregroundStyle(c.caption)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(width: ImportMetrics.columnWidth, alignment: .topLeading)
            .offset(y: ImportMetrics.listTop - 8)
            PrimaryButton(title: model.needsRelaunch && !model.firstRun && !model.credentialsAttempted ? L10n.tr("Restart Cra") : L10n.tr("Continue"),
                          c: c, enabled: model.finished) { model.continueFromProgress() }
                .offset(x: -1, y: ImportMetrics.buttonTop)
        }
    }
}

// MARK: - Controls

/// Dia's ImportBrowserItemView: logo, name, radio; the selected card shows how
/// many spaces will come over, which opens the space picker.
private struct BrowserCard: View {
    let source: ImportSource
    let model: ImportFlowModel
    let c: ImportColors
    @State private var hover = false

    /// The picked browser only: asking means reading inside its folder, which waits for the pick (#757).
    private var blocked: Bool { model.source == source && model.needsFullDiskAccess }
    /// The bookmarks .html of any browser (#928): no browser's name, so its tile says what it takes.
    private var isBookmarksFile: Bool { source.kind == .bookmarksFile }

    var body: some View {
        let selected = model.source == source
        // Listed but not on this Mac (or nothing to bring over): shown dimmed, not pickable.
        let available = model.sources.contains(source)
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        ZStack(alignment: .topLeading) {
            shape.fill(hover && available ? c.cardHover : .clear)
            shape.strokeBorder(selected ? c.cardBorderSelected : c.cardBorder, lineWidth: 0.5)
            Image(nsImage: source.icon)
                .resizable().interpolation(.high)
                .frame(width: 52, height: 52)
                .saturation(available ? 1 : 0.2)
                .opacity(available ? 1 : 0.45)
                .offset(x: 19, y: 14)
            VStack(alignment: .leading, spacing: 2) {
                // One line, a little smaller if it must: 80 pt beside the dot broke "Bookmarks File" mid-word, and
                // "Bookmarks" alone ran into the dot (#928).
                Text(isBookmarksFile ? L10n.tr("Bookmarks") : source.rawValue).font(.system(size: 16, weight: .medium)).foregroundStyle(c.title)
                    .lineLimit(1).minimumScaleFactor(0.85)
                    .frame(maxWidth: isBookmarksFile ? 72 : nil, alignment: .leading)
                    .opacity(available ? 1 : 0.45)
                if isBookmarksFile && available {
                    Text(L10n.tr("An HTML file")).font(.system(size: 11)).foregroundStyle(c.caption).lineLimit(1)
                } else if !available {
                    Text(source.isInstalled ? L10n.tr("Nothing to import") : L10n.tr("Not on this Mac"))
                        .font(.system(size: 11)).foregroundStyle(c.caption).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                } else if blocked {
                    Text(L10n.tr("Needs Full Disk Access")).font(.system(size: 11)).foregroundStyle(c.body)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                } else if selected, let plan = model.plan, !plan.spaces.isEmpty {
                    Button { model.continueFromSource() } label: {
                        Text(L10n.tr("\(model.selectedSpaces.count) of \(plan.spaces.count) spaces"))
                            .font(.system(size: 11)).foregroundStyle(c.body).underline(hover)
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity)
                }
            }
            .frame(width: available ? 80 : 120, height: ImportMetrics.card.height, alignment: .leading)
            .offset(x: 82)
            if available {
                RadioDot(on: selected, c: c)
                    .offset(x: 161.5, y: 28)
            }
        }
        .frame(width: ImportMetrics.card.width, height: ImportMetrics.card.height)
        .contentShape(shape)
        .onHover { hover = $0 }
        .onTapGesture { withAnimation(.easeOut(duration: 0.18)) { model.select(source) } }
        .keyChoice(corner: 22, enabled: available) { withAnimation(.easeOut(duration: Design.Motion.fade)) { model.select(source) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(available ? source.rawValue : L10n.tr("\(source.rawValue), \(source.isInstalled ? L10n.tr("Nothing to import") : L10n.tr("Not on this Mac"))"))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { withAnimation(.easeOut(duration: 0.18)) { model.select(source) } }
    }
}

/// 24 pt ring (1.5 pt); selected adds a 17.5 pt disc.
struct RadioDot: View {
    let on: Bool
    let c: ImportColors
    var body: some View {
        ZStack {
            Circle().strokeBorder(on ? c.ink.opacity(0.98) : c.radioRing, lineWidth: 1.5)
            if on { Circle().fill(c.ink.opacity(0.98)).frame(width: 17.5, height: 17.5).transition(.scale.combined(with: .opacity)) }
        }
        .frame(width: 24, height: 24)
    }
}

/// Dia's rebrand_checkbox: 18 pt rounded square, filled with a tick when on.
struct CheckBox: View {
    let on: Bool
    let c: ImportColors
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        ZStack {
            if on {
                shape.fill(c.ink.opacity(0.9))
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(c.background)
            } else {
                shape.strokeBorder(c.ink.opacity(0.3), lineWidth: 1.5)
            }
        }
        .frame(width: 18, height: 18)
    }
}

/// Dia's ImportSelectableCheckBox / SpaceCheckboxView row.
struct SelectableRow<Content: View>: View {
    let c: ImportColors
    let checked: Bool
    /// Already true on this Mac: shown ticked, not changeable.
    var disabled = false
    var onHover: (Bool) -> Void = { _ in }
    let toggle: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var hover = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        HStack(spacing: 12) {
            content()
            Spacer(minLength: 8)
            CheckBox(on: checked, c: c).opacity(disabled ? 0.45 : 1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .frame(minHeight: 52)
        .background(shape.fill(hover && !disabled ? c.rowFillHover : c.rowFill))
        .overlay(shape.strokeBorder(c.rowBorder, lineWidth: 0.5))
        .contentShape(shape)
        .onHover { hover = $0; onHover($0) }
        .onTapGesture { if !disabled { withAnimation(.easeOut(duration: 0.15)) { toggle() } } }
        .keyChoice(corner: 14, enabled: !disabled) { withAnimation(.easeOut(duration: Design.Motion.fade)) { toggle() } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(checked ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { if !disabled { withAnimation(.easeOut(duration: 0.15)) { toggle() } } }
    }
}

struct RowTitle: View {
    let title: String
    let caption: String
    let c: ImportColors
    /// Two lines: a caption has to be read whole, however long its translation is.
    private static let captionLines = 2
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(c.title).lineLimit(1)
            Text(caption).font(.system(size: 12)).foregroundStyle(c.caption).lineLimit(Self.captionLines)
        }
    }
}

struct RowSymbol: View {
    let name: String
    let c: ImportColors
    var body: some View {
        Image(systemName: name).font(.system(size: 14)).foregroundStyle(c.body).frame(width: 24)
    }
}

struct ExtensionIcon: View {
    let image: NSImage?
    let size: CGFloat
    let c: ImportColors
    var body: some View {
        if let image {
            Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit).frame(width: size, height: size)
        } else {
            Image(systemName: "puzzlepiece.extension.fill").font(.system(size: size * 0.6)).foregroundStyle(c.body).frame(width: size, height: size)
        }
    }
}

/// A progress tile; one with skipped items opens their list when clicked.
struct CategoryTile: View {
    let category: ImportCategory
    let c: ImportColors
    var height: CGFloat = 64
    @State private var hover = false
    @State private var showsSkipped = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let report = category.report.flatMap { $0.skipped.isEmpty ? nil : $0 }
        HStack(spacing: 12) {
            Image(systemName: category.symbol).font(.system(size: 15)).foregroundStyle(c.body).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(category.title).font(.system(size: 14, weight: .medium)).foregroundStyle(c.title)
                if let report {
                    ViewThatFits(in: .horizontal) {
                        Text("\(category.detail) ›")
                        Text("\(report.shortSummary) ›")
                    }
                    .font(.system(size: 12)).foregroundStyle(c.caption).lineLimit(1).underline(hover)
                } else {
                    Text(category.detail).font(.system(size: 12)).foregroundStyle(c.caption).lineLimit(2)
                }
            }
            Spacer(minLength: 4)
            Group {
                switch category.state {
                case .waiting: Circle().strokeBorder(c.radioRing, lineWidth: 1.5).frame(width: 18, height: 18)
                case .working: ProgressView().controlSize(.small)
                case .done: Image(systemName: "checkmark.circle.fill").font(.system(size: 18)).foregroundStyle(c.ink.opacity(0.9))
                case .failed: Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 15)).foregroundStyle(.orange)
                }
            }
            .frame(width: 22, height: 22)
            .transition(.scale.combined(with: .opacity))
        }
        .padding(.horizontal, 14)
        .frame(width: ImportMetrics.card.width, height: height)
        .background(shape.fill(hover && report != nil ? c.cardHover : .clear))
        .overlay(shape.strokeBorder(c.tileBorder, lineWidth: 1))
        .animation(.easeOut(duration: 0.2), value: category.state)
        .contentShape(shape)
        .onHover { hover = $0 }
        .onTapGesture { if report != nil { showsSkipped = true } }
        .modifier(OpensSkipped(on: report != nil) { showsSkipped = true })
        .popover(isPresented: $showsSkipped, arrowEdge: .bottom) {
            if let report { SkippedList(report: report, c: c) }
        }
    }
}

/// VoiceOver reads a tile with skipped items as one button that opens them; other tiles stay as they were.
private struct OpensSkipped: ViewModifier {
    let on: Bool
    let open: () -> Void
    func body(content: Content) -> some View {
        if on {
            content.accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { open() }
        } else {
            content
        }
    }
}

/// Full-width primary button with Dia's return-key glyph.
struct PrimaryButton: View {
    let title: String
    let c: ImportColors
    let enabled: Bool
    var width: CGFloat = ImportMetrics.columnWidth + 2
    let action: () -> Void
    @State private var hover = false
    /// Its step has arrived. Only how it looks: Return and a click work from the start.
    @State private var arrived = false
    @Environment(\.getsReady) private var getsReady
    @Environment(\.wordsWait) private var wait

    var body: some View {
        let ready = arrived || !getsReady
        let ink = !ready ? c.title : enabled ? c.primaryText : c.primaryTextDisabled
        let shape = RoundedRectangle(cornerRadius: ImportMetrics.buttonCorner, style: .continuous)
        Button { if enabled { action() } } label: {
            HStack(spacing: 10) {
                Text(title).font(.system(size: 13, weight: .semibold))
                KeyCap(key: .enter, ink: ink)
            }
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity)
            .frame(height: ImportMetrics.buttonHeight)
            .background {
                // Pale on a ground of its own, since on the cover it stands over the picture.
                shape.fill(c.background)
                shape.fill(!ready ? c.secondaryFill : hover && enabled ? c.primaryFillHover : c.primaryFill)
            }
            .background { if getsReady && arrived && enabled { ReadyRing(ink: c.primaryFill, corner: ImportMetrics.buttonCorner) } }
            .contentShape(Rectangle())
        }
        .onAppear {
            withAnimation(.easeOut(duration: WelcomeLook.ready).delay(ReduceMotion.isOn ? 0 : wait + WelcomeWindow.wordsIn)) { arrived = true }
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.defaultAction)
        .onHover { hover = $0 }
        .accessibilityLabel(title)
        .frame(width: width)
    }
}

struct SecondaryButton: View {
    let title: String
    let c: ImportColors
    /// The key that presses it, drawn on it.
    var key: KeyCap.Key?
    /// Over the picture it has a ground of its own.
    var onPicture = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        let ink = onPicture ? c.title : c.body
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if let key { KeyCap(key: key, ink: ink) }
            }
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity)
                .frame(height: ImportMetrics.buttonHeight)
                .background {
                    let shape = RoundedRectangle(cornerRadius: ImportMetrics.buttonCorner, style: .continuous)
                    shape.fill(onPicture ? c.background : .clear)
                    shape.fill(hover ? c.secondaryFillHover : onPicture ? .clear : c.secondaryFill)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(key?.shortcut)
        .onHover { hover = $0 }
        .accessibilityLabel(title)
    }
}

struct BackLink: View {
    let c: ImportColors
    let action: () -> Void
    @State private var hover = false
    @Environment(\.besideMark) private var besideMark
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                Text(L10n.tr("Back")).font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(hover ? c.title : c.body)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .offset(x: besideMark ? WelcomeWindow.mark(.step).maxX + 10 - ImportMetrics.inset : 0, y: besideMark ? 19 : 22)
    }
}

private struct CloseButton: View {
    let c: ImportColors
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: 15, weight: .light))
                .foregroundStyle(c.dark ? .white.opacity(hover ? 0.95 : 0.7) : .black.opacity(hover ? 0.8 : 0.5))
                .shadow(color: .black.opacity(c.dark ? 0.3 : 0), radius: 2)
                .frame(width: 26, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .onHover { hover = $0 }
        .accessibilityLabel(L10n.tr("Close"))
    }
}

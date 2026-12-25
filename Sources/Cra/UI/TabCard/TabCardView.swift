import CraCore
import SwiftUI

/// The tab's card (TabCard): its name, color and icon, a search that also finds tabs and notes to add, and what is in it.
struct TabCardView: View {
    let store: SidebarStore
    let window: UUID
    let accent: Color
    /// The chat is in the app, so each thing says whether it reads it.
    let chatReads: Bool
    let favicons: FaviconCache
    let pictures: TabCardController.Pictures
    let open: (UUID) -> Void
    let takeOut: (UUID) -> Void
    let add: () -> Void

    @State private var name = ""
    @State private var query = ""
    @State private var showsColors = false
    @State private var showsIcons = false
    /// nil until Find Related Pages is pressed.
    @State private var related: [TabContents.Addition]?
    @State private var finding = false
    @FocusState private var focus: Field?

    private enum Field { case name, search }

    private var current: UUID? { store.selectedTabID(window: window) }
    /// What the name, the icon and the color are on: the split, or a lone tab itself.
    private var item: SidebarItem? { current.flatMap { store.splitContaining($0) ?? store.item($0) } }
    private var contents: [TabContent] { current.map { store.tabContents(of: $0) } ?? [] }
    private var color: GroupColor? { item?.split?.color ?? item?.tabColor }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.leading, TabCard.inset).padding(.trailing, TabCard.edge + 2).frame(height: 56)
            search.padding(.horizontal, TabCard.edge)
            ScrollView { list.padding(.vertical, 8) }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: TabCard.listHeight)
            if TabCardController.relatedPages != nil, let current, !store.isIncognito(item: current) { fullPicture }
        }
        .frame(width: TabCard.width)
        .background(LinearGradient(colors: [(color.map { Color(nsColor: NSColor(displayP3: $0.swatch(dark: false))) } ?? accent).opacity(TabCard.Tone.wash), .clear],
                                   startPoint: .topLeading, endPoint: .center))
        .onAppear {
            name = item?.title ?? ""
            focus = .search
        }
        .onDisappear(perform: rename)
    }

    // MARK: Name, color, icon

    private var header: some View {
        HStack(spacing: 4) {
            TextField(SplitName.offered(contents.map(\.title)) ?? L10n.tr("Name"), text: $name)
                .textFieldStyle(.plain)
                .font(.system(size: Design.TypeSize.dialogTitle, weight: .semibold))
                .focused($focus, equals: .name)
                .onSubmit { rename(); focus = .search }
                .accessibilityLabel(L10n.tr("Name"))
            if item?.isSplit == true || store.settings.tabColors {
                if showsColors { swatches.transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity)) } else { ring }
            }
            TabCardButton(symbol: "face.dashed", help: L10n.tr("Change Icon…")) { showsIcons = true }
                .popover(isPresented: $showsIcons, arrowEdge: .bottom) { iconPicker }
            TabCardButton(symbol: "plus", help: L10n.tr("Add"), action: add)
        }
    }

    private func rename() {
        guard let item, name != item.title ?? "" else { return }
        store.rename(item.id, to: name)
    }

    private var ring: some View {
        Button { move { showsColors = true } } label: {
            Group {
                if let color, color != .neutral {
                    Circle().fill(Color(nsColor: NSColor(displayP3: color.swatch(dark: false))))
                } else {
                    Circle().strokeBorder(AngularGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple, .red], center: .center), lineWidth: 2)
                }
            }
            .frame(width: TabCard.swatch, height: TabCard.swatch)
            .frame(width: TabCard.button, height: TabCard.button)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L10n.tr("Color"))
        .accessibilityLabel(L10n.tr("Color"))
    }

    private var swatches: some View {
        HStack(spacing: 0) {
            ForEach(GroupColor.dias, id: \.self) { choice in
                let picked = choice == (color ?? .neutral)
                Button { pick(choice) } label: {
                    Circle().fill(Color(nsColor: NSColor(displayP3: choice.swatch(dark: false))))
                        .overlay(Circle().strokeBorder(.primary.opacity(TabCard.Tone.field), lineWidth: 1))
                        .frame(width: TabCard.swatch, height: TabCard.swatch)
                        .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 2).padding(-3).opacity(picked ? 1 : 0))
                        .frame(width: TabCard.swatchPitch, height: TabCard.button)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(choice.title)
                .accessibilityAddTraits(picked ? .isSelected : [])
            }
        }
    }

    private func pick(_ choice: GroupColor) {
        guard let item else { return }
        let new = choice == .neutral ? nil : choice
        if item.isSplit { store.setSplitColor(new, for: item.id) } else { store.setTabColor(new, for: item.id) }
        move { showsColors = false }
    }

    private var iconPicker: some View {
        let split = item?.split
        let set: (SpaceIcon) -> Void = { icon in
            guard let item else { return }
            if item.isSplit { store.setSplitIcon(item.id, icon) } else { TabIconPicker.apply(icon, to: item.id, store: store, favicons: favicons) }
            showsIcons = false
        }
        return SpaceIconPicker(current: split?.emoji ?? "", currentSymbol: split?.symbol, showsImage: false, startsOnIcons: true,
                               onPick: { set(.emoji($0)) }, onPickSymbol: { set(.symbol($0)) }, onRemove: { set(.none) })
    }

    // MARK: Search and list

    private var search: some View {
        TextField(L10n.tr("Search or Add Tabs and Notes"), text: $query)
            .textFieldStyle(.plain)
            .font(.system(size: Design.TypeSize.body))
            .focused($focus, equals: .search)
            .onSubmit(take)
            .padding(.horizontal, 14)
            .frame(height: TabCard.search)
            .background(Capsule().fill(.background.opacity(0.7)))
            .overlay(Capsule().strokeBorder(focus == .search ? accent.opacity(TabCard.Tone.focus) : .primary.opacity(TabCard.Tone.field), lineWidth: focus == .search ? 2 : 1))
            .animation(.easeOut(duration: Design.Motion.hover), value: focus)
    }

    private var found: [TabContent] {
        contents.filter { TabContents.matches(query, title: $0.title, address: $0.address) }
    }

    private var additions: [TabContents.Addition] {
        guard let current, contents.count < TabContents.limit else { return [] }
        let space = store.focusedSpace(window: window), incognito = store.isIncognito(item: current)
        let tabs: [TabContents.Pane] = store.tabs(under: space.todayContainerID).compactMap { item in
            item.tab.map { (id: item.id, title: item.displayTitle, address: $0.url) }
        }
        return TabContents.additions(query, tabs: tabs, notes: incognito || query.isEmpty ? [] : NoteFiles.all(), holding: contents)
    }

    /// Return: the first thing found, or the first that can be added.
    private func take() {
        guard !query.isEmpty else { return }
        if let first = found.first { open(first.id) } else if let first = additions.first { keep(first) }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(found) { thing in
                TabCardRow(thing: thing, taken: pictures.taken, accent: accent, chatReads: chatReads && thing.isReadable, canLeave: contents.count > 1,
                           open: { open(thing.id) }, takeOut: { move { takeOut(thing.id) } },
                           setRead: { store.setRead($0, thing.id) })
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
            if !additions.isEmpty {
                heading(L10n.tr("Add to This Tab"))
                ForEach(additions) { offer in TabCardOffer(offer: offer, icon: icon(offer)) { keep(offer) } }
            }
            if let related, query.isEmpty {
                heading(related.isEmpty ? L10n.tr("No Related Pages") : L10n.tr("Related Pages"))
                ForEach(related) { offer in TabCardOffer(offer: offer, icon: icon(offer)) { keep(offer) } }
            }
        }
        .padding(.horizontal, TabCard.edge)
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.system(size: Design.TypeSize.caption, weight: .semibold)).foregroundStyle(.secondary)
            .padding(.leading, TabCard.inset - TabCard.edge).padding(.top, 10).padding(.bottom, 4)
    }

    private func icon(_ offer: TabContents.Addition) -> NSImage? {
        if let tab = offer.tab { return TabIcons.icon(tab) }
        if Note.id(fromURL: offer.address) != nil { return SpaceListView.noteGlyph }
        return AppSettings.siteKey(for: offer.address).flatMap { favicons.image(forKey: $0) }
    }

    private func keep(_ offer: TabContents.Addition) {
        guard let current else { return }
        move {
            store.keep(offer, in: current, window: window)
            related?.removeAll { $0.id == offer.id }
            query = ""
        }
    }

    // MARK: Related pages

    private var fullPicture: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.tr("See the whole picture")).font(.system(size: Design.TypeSize.body, weight: .semibold))
                Text(L10n.tr("Finds pages from your tabs and history that belong here. You pick what to add."))
                    .font(.system(size: Design.TypeSize.tooltip)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(action: find) {
                Text(finding ? L10n.tr("Finding…") : L10n.tr("Find Pages")).font(.system(size: Design.TypeSize.body, weight: .medium))
                    .padding(.horizontal, 12).frame(height: 32)
                    .background(RoundedRectangle(cornerRadius: Design.Radius.dialogButton, style: .continuous).fill(.primary.opacity(TabCard.Tone.hover)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(finding)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: Design.Radius.tile, style: .continuous).fill(.background.opacity(0.6)))
        .padding(8)
    }

    private func find() {
        guard let current, let search = TabCardController.relatedPages else { return }
        finding = true
        Task { @MainActor in
            let pages = await search(current)
            move {
                related = pages
                finding = false
            }
        }
    }

    private func move(_ change: () -> Void) {
        withAnimation(ReduceMotion.isOn ? .easeOut(duration: Design.Motion.fade) : .shared(Design.Motion.settle), change)
    }
}

extension Animation {
    /// One of the shared springs (`Design.Motion.quick`, `.settle`, `.lively`).
    static func shared(_ spring: Design.Spring) -> Animation { .spring(response: spring.response, dampingFraction: spring.damping) }
}

/// A round button in the card's header.
private struct TabCardButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: Design.TypeSize.rowTitle, weight: .medium))
                .frame(width: TabCard.button, height: TabCard.button)
                .background(Circle().fill(.primary.opacity(hovered ? TabCard.Tone.buttonHover : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: Design.Motion.hover), value: hovered)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// One thing in the tab: its page small, with its icon on the corner, its title and where it is from.
private struct TabCardRow: View {
    let thing: TabContent
    let taken: Int
    let accent: Color
    let chatReads: Bool
    let canLeave: Bool
    let open: () -> Void
    let takeOut: () -> Void
    let setRead: (Bool) -> Void
    @State private var hovered = false

    var body: some View {
        HStack(spacing: 16) {
            page
                .scaleEffect(moves ? TabCard.growth : 1)
                .rotationEffect(.degrees(moves ? TabCard.lean : 0))
            VStack(alignment: .leading, spacing: 3) {
                Text(thing.title).font(.system(size: Design.TypeSize.rowTitle, weight: .semibold)).lineLimit(1)
                Text(thing.subtitle).font(.system(size: Design.TypeSize.body)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if chatReads, hovered || !thing.read {
                TabCardButton(symbol: thing.read ? "eye" : "eye.slash",
                              help: thing.read ? L10n.tr("Hide from the Chat") : L10n.tr("Let the Chat Read It")) { setRead(!thing.read) }
            }
            if canLeave, hovered { TabCardButton(symbol: "xmark", help: L10n.tr("Move Out of This Tab"), action: takeOut) }
        }
        .padding(.horizontal, TabCard.inset - TabCard.edge)
        .frame(height: TabCard.row)
        .background(RoundedRectangle(cornerRadius: Design.Radius.tile, style: .continuous).fill(.primary.opacity(hovered ? TabCard.Tone.hover : 0)))
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .onHover { hovered = $0 }
        .animation(.shared(Design.Motion.quick), value: hovered)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(thing.title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, open)
    }

    private var moves: Bool { hovered && !ReduceMotion.isOn }

    private var page: some View {
        let shape = RoundedRectangle(cornerRadius: TabCard.thumbnailRadius, style: .continuous)
        return Group {
            if thing.kind == .page, let picture = PanePictures.page(thing.id) {
                Image(nsImage: picture).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: TabCard.thumbnail.width, height: TabCard.thumbnail.height, alignment: .top)
            } else {
                Text(thing.kind == .page ? "" : thing.title)
                    .font(.system(size: Design.TypeSize.badge, weight: .medium)).multilineTextAlignment(.center)
                    .foregroundStyle(.primary.opacity(TabCard.Tone.tileText)).padding(4)
                    .frame(width: TabCard.thumbnail.width, height: TabCard.thumbnail.height)
                    .background(thing.kind == .page ? Color.primary.opacity(TabCard.Tone.blank) : accent.opacity(TabCard.Tone.tile))
            }
        }
        .background(Color.white)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.primary.opacity(TabCard.Tone.hairline), lineWidth: 0.5))
        .shadow(color: .black.opacity(SidebarRowShadow.layerOpacity), radius: SidebarRowShadow.layerRadius, y: SidebarRowShadow.layerDrop)
        .opacity(thing.onScreen ? 1 : TabCard.Tone.folded)
        .overlay(alignment: .bottomTrailing) {
            if let icon = TabIcons.icon(thing.id) {
                Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit).frame(width: TabPill.icon, height: TabPill.icon)
                    .frame(width: TabPill.card, height: TabPill.card)
                    .background(RoundedRectangle(cornerRadius: TabPill.cardRadius, style: .continuous).fill(.white))
                    .shadow(color: .black.opacity(TabCard.Tone.iconShadow), radius: 1, y: 0.5)
                    .offset(x: 4, y: 4)
            }
        }
    }
}

/// Something that can be added: a dashed place that fills when it is taken.
private struct TabCardOffer: View {
    let offer: TabContents.Addition
    let icon: NSImage?
    let add: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: add) {
            HStack(spacing: 10) {
                Group {
                    if let icon { Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit) } else { Image(systemName: "globe") }
                }
                .frame(width: 16, height: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(offer.title.isEmpty ? offer.address : offer.title).font(.system(size: Design.TypeSize.body, weight: .medium)).lineLimit(1)
                    if let reason = offer.reason { Text(reason).font(.system(size: Design.TypeSize.caption)).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
                Image(systemName: "plus").font(.system(size: Design.TypeSize.caption, weight: .semibold)).opacity(hovered ? 1 : 0.4)
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(RoundedRectangle(cornerRadius: Design.Radius.dialogButton, style: .continuous).fill(.primary.opacity(hovered ? TabCard.Tone.hover : 0)))
            .overlay(RoundedRectangle(cornerRadius: Design.Radius.dialogButton, style: .continuous)
                .strokeBorder(.primary.opacity(TabCard.Tone.dash), style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 2)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: Design.Motion.hover), value: hovered)
    }
}

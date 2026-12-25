import AppKit
import CraCore
import QuartzCore
import SwiftUI

/// The pictures of shrunk panes (MinimizedPanes): what each looked like as it left the screen, for as long as Cra runs. After a
/// launch a pane has none, and its button shows a blank page under the site's icon until it is opened.
@MainActor
enum PanePictures {
    private static var pages: [UUID: NSImage] = [:]
    private static var buttons: [UUID: NSImage] = [:]

    static func keep(_ picture: NSImage?, of id: UUID) {
        pages[id] = picture
        buttons[id] = nil
    }

    /// The pane as it was last seen: its page now, or as it was folded. nil since the launch.
    static func page(_ id: UUID) -> NSImage? {
        (NSApp.delegate as? AppDelegate)?.runtime(for: id)?.snapshot ?? pages[id]
    }

    /// The button's picture, the same image until it changes.
    static func button(_ id: UUID) -> NSImage {
        if let kept = buttons[id] { return kept }
        let icon = TabIcons.icon(id)
        let image = draw(pages[id], icon: icon)
        // Kept once the site's icon is on hand; asked for again until then.
        if icon != nil { buttons[id] = image }
        return image
    }

    /// `picture` fills the page from its top, as a page is read, with `icon` on a small card over its corner.
    private static func draw(_ picture: NSImage?, icon: NSImage?) -> NSImage {
        NSImage(size: PanePicture.button, flipped: false) { rect in
            let page = NSRect(x: rect.maxX - PanePicture.size.width, y: rect.minY, width: PanePicture.size.width, height: PanePicture.size.height)
            let edge = NSBezierPath(cgPath: RoundedRectangle(cornerRadius: PanePicture.radius).path(in: page.insetBy(dx: 0.5, dy: 0.5)).cgPath)
            NSGraphicsContext.saveGraphicsState()
            edge.addClip()
            NSColor.white.setFill()
            page.fill()
            if let picture, picture.size.width > 0, picture.size.height > 0 {
                let scale = max(page.width / picture.size.width, page.height / picture.size.height)
                let size = NSSize(width: picture.size.width * scale, height: picture.size.height * scale)
                picture.draw(in: NSRect(x: page.midX - size.width / 2, y: page.maxY - size.height, width: size.width, height: size.height))
            }
            NSGraphicsContext.restoreGraphicsState()
            NSColor.black.withAlphaComponent(PanePicture.edge).setStroke()
            edge.stroke()
            if let icon {
                TabIcons.drawCard(icon, in: NSRect(x: rect.minX, y: rect.maxY - PanePicture.badge, width: PanePicture.badge, height: PanePicture.badge))
            }
            return true
        }
    }
}

/// A pane on its way into its picture beside Add, or out of it: paper that bends (PaneGenie), over everything in the
/// window. Every frame is worked out ahead, so the page laying itself out at its new size can't make it stutter.
@MainActor
enum PaneFlight {
    private struct Flight { let panel: NSPanel; let landing: NSView? }
    private static var flights: [Flight] = []

    /// `pane` and `picture` in screen points. `opens`: out of the picture, into the pane. `landing` stays out of sight
    /// until the paper has arrived on it. One still on its way in this window lands at once.
    static func launch(_ paper: CGImage, over window: NSWindow, pane: NSRect, picture: NSRect, opens: Bool, landing: NSView?) {
        end(over: window)
        let frame = window.frame
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        let view = NSView(frame: NSRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        panel.contentView = view

        let genie = PaneGenie(pane: pane.offsetBy(dx: -frame.minX, dy: -frame.minY), picture: picture.offsetBy(dx: -frame.minX, dy: -frame.minY))
        let sheet = CALayer()
        sheet.frame = view.bounds
        // The paper has gone when it lands.
        sheet.opacity = 0
        view.layer?.addSublayer(sheet)
        let times = (0...PaneGenie.frames).map { frame -> Double in
            let way = Double(frame) / Double(PaneGenie.frames)
            return opens ? 1 - way : way
        }
        func play(_ values: [Any], _ keyPath: String, on layer: CALayer) {
            let animation = CAKeyframeAnimation(keyPath: keyPath)
            animation.values = values
            // Each frame stands until the next: the way between two bent strips is not a straight one.
            animation.calculationMode = .discrete
            animation.keyTimes = (0...values.count).map { NSNumber(value: Double($0) / Double(values.count)) }
            animation.duration = PaneGenie.duration
            layer.add(animation, forKey: keyPath)
        }
        let flight = Flight(panel: panel, landing: landing)
        flights.append(flight)
        window.addChildWindow(panel, ordered: .above)
        CATransaction.begin()
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { close(flight) } }
        for index in 0..<PaneGenie.strips {
            let depths = PaneGenie.depths(strip: index), height = Double(paper.height)
            let top = (depths.lowerBound * height).rounded(), bottom = (depths.upperBound * height).rounded()
            guard bottom > top, let cut = paper.cropping(to: CGRect(x: 0, y: top, width: Double(paper.width), height: bottom - top)) else { continue }
            let strip = CALayer()
            strip.contents = cut
            strip.contentsGravity = .resize
            strip.minificationFilter = .trilinear
            strip.bounds = CGRect(origin: .zero, size: genie.size(strip: index))
            strip.position = .zero
            // Smooth sides, and no seams between one strip and the next.
            strip.allowsEdgeAntialiasing = true
            strip.edgeAntialiasingMask = [.layerLeftEdge, .layerRightEdge]
            sheet.addSublayer(strip)
            play(times.map { NSValue(caTransform3D: transform(genie.projection(strip: index, time: $0))) }, "transform", on: strip)
        }
        play(times.map { PaneGenie.opacity(time: $0) }, "opacity", on: sheet)
        CATransaction.commit()
        guard let landing else { return }
        let away = CAKeyframeAnimation(keyPath: "opacity")
        away.values = [0, 0, 1]
        away.keyTimes = [0, 0.85, 1]
        away.duration = PaneGenie.duration
        landing.layer?.add(away, forKey: "landing")
    }

    /// A strip's layer turns about its middle, which lies at its parent's origin.
    private static func transform(_ p: PaneGenie.Projection) -> CATransform3D {
        var t = CATransform3DIdentity
        (t.m11, t.m21, t.m41) = (p.a, p.b, p.c)
        (t.m22, t.m42) = (p.e, p.f)
        t.m24 = p.d
        return t
    }

    private static func end(over window: NSWindow) {
        flights.filter { $0.panel.parent === window }.forEach { close($0) }
    }

    private static func close(_ flight: Flight) {
        guard flights.contains(where: { $0.panel === flight.panel }) else { return }
        flights.removeAll { $0.panel === flight.panel }
        flight.landing?.layer?.removeAnimation(forKey: "landing")
        flight.panel.parent?.removeChildWindow(flight.panel)
        flight.panel.orderOut(nil)
    }
}

extension MainWindowController {
    /// The pane shrinks to a picture beside Add, and the panes left take its room at once.
    func minimizeSplitPane(_ id: UUID) {
        guard let current = selectedTabID, store.shownPaneTabIDs(for: current).count > 1 else { return }
        photograph(id) { [weak self] picture in
            guard let self, let selected = self.selectedTabID else { return }
            let from = self.paneFrameOnScreen(id)
            let paper = ReduceMotion.isOn ? nil : self.paper(picture, of: id)
            PanePictures.keep(picture, of: id)
            guard self.store.minimizePane(id, selected: selected, window: self.windowID) else { return }
            self.refresh()
            CraLog.note("minimize pane: \(self.store.item(id)?.displayTitle ?? "?")")
            guard let paper, let from, let window = self.window, let to = self.shell.picture(of: id) else { return }
            PaneFlight.launch(paper, over: window, pane: from, picture: to.frame, opens: false, landing: to.view)
        }
    }

    /// A click on the picture: the pane is back in its place, open, the picture unfolding into it.
    func restoreSplitPane(_ id: UUID) {
        let from = shell.picture(of: id)?.frame
        store.selectTab(id, window: windowID)
        refresh()
        CraLog.note("restore pane: \(store.item(id)?.displayTitle ?? "?")")
        shell.layoutSubtreeIfNeeded()
        guard !ReduceMotion.isOn, let from, let window, let to = paneFrameOnScreen(id), let paper = self.paper(PanePictures.page(id), of: id) else { return }
        PaneFlight.launch(paper, over: window, pane: to, picture: from, opens: true, landing: shell.card(for: id))
    }

    /// The whole pane as a picture, `page` under its bar and its corners round, for the flight.
    private func paper(_ page: NSImage?, of id: UUID) -> CGImage? {
        guard let card = shell.card(for: id), card.bounds.width > 1, card.bounds.height > 1 else { return nil }
        let size = card.bounds.size, scale = card.window?.backingScaleFactor ?? 2
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = size
        let bar = card.toolbarHost, barHeight = card.barInset
        var barPicture: NSBitmapImageRep?
        if barHeight > 0, bar.bounds.width > 0, let picture = bar.bitmapImageRepForCachingDisplay(in: bar.bounds) {
            bar.cacheDisplay(in: bar.bounds, to: picture)
            barPicture = picture
        }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let whole = NSRect(origin: .zero, size: size)
        NSBezierPath(cgPath: RoundedRectangle(cornerRadius: card.cornerRadius).path(in: whole).cgPath).addClip()
        (card.pageColor.map { NSColor(hex: $0) } ?? .white).setFill()
        whole.fill()
        if let page, page.size.width > 0 {
            let height = size.width * page.size.height / page.size.width
            page.draw(in: NSRect(x: 0, y: size.height - barHeight - height, width: size.width, height: height))
        }
        let barPlace = NSRect(x: 0, y: size.height - barHeight, width: size.width, height: barHeight)
        (card.toolbarColor.map { NSColor(hex: $0) } ?? .white).setFill()
        barPlace.fill()
        barPicture?.draw(in: barPlace)
        return rep.cgImage
    }

    private func paneFrameOnScreen(_ id: UUID) -> NSRect? {
        guard let card = shell.card(for: id), let window = card.window else { return nil }
        return window.convertToScreen(card.convert(card.bounds, to: nil))
    }

    /// The pane as it looks now: a page's frame on screen, a note's or an easel's own drawing. nil when the page takes
    /// longer than `PanePicture.patience`, or has nothing to show.
    private func photograph(_ id: UUID, then done: @escaping (NSImage?) -> Void) {
        let isNative = store.item(id)?.tab.map { SpaceListView.nativeGlyph($0) != nil } ?? false
        if isNative || browsers.runtime(for: id) == nil {
            guard let place = shell.card(for: id)?.webArea, place.bounds.width > 0,
                  let rep = place.bitmapImageRepForCachingDisplay(in: place.bounds) else { return done(nil) }
            place.cacheDisplay(in: place.bounds, to: rep)
            let image = NSImage(size: place.bounds.size)
            image.addRepresentation(rep)
            return done(image)
        }
        var waiting = true
        let finish = { [weak self] in
            guard waiting else { return }
            waiting = false
            done(self?.browsers.runtime(for: id)?.snapshot)
        }
        browsers.captureSnapshot(id) { finish() }
        DispatchQueue.main.asyncAfter(deadline: .now() + PanePicture.patience) { finish() }
    }

    /// Scenarios: a pane shrunk or brought back as its buttons do it, and what shows then.
    func debugPanePicture(_ step: String) -> String {
        guard let open = selectedTabID else { return "no tab" }
        switch step {
        case "minimize": minimizeSplitPane(open)
        case "restore": if let last = store.minimizedPaneIDs(for: open).last { restoreSplitPane(last) }
        default: break
        }
        let now = selectedTabID ?? open
        let pictures = store.minimizedPaneIDs(for: now)
        return "\(shell.paneIDs.count) on screen, \(pictures.count) shrunk, \(pictures.filter { shell.picture(of: $0) != nil }.count) in the bar"
    }
}

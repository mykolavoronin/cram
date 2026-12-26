import Foundation

/// Chromium's own pages in Cram's look (Elena, 25 Dec 2026): its built-in pages (chrome://settings, extensions, history,
/// downloads, bookmarks, passwords…), its "can't be reached" pages and its connection warnings came in Google's blues,
/// pills and greys beside Cram's own surfaces. They take the chat's and notes' paper with a little of the space's colour,
/// the sidebar's open row for the chosen page of a list, and the dialogs' corners. Only colours, corners, type and places
/// change: every word, icon of warning, button and their order stay Chromium's.
///
/// The styles are adopted from Cra's own world, and the script asks the document itself what it is: a site's page is
/// never `chrome:` or `chrome-error:`, so none gets them, whatever its address says. Safe Browsing's red page is left alone.
public enum ChromiumPageLook {
    /// Text and anything pressed reads at least this well on what it stands on (WCAG AA).
    static let minimumContrast = 4.5
    static func contrast(_ a: RGB, _ b: RGB) -> Double { AskOnPageTone.contrast((a.r, a.g, a.b), (b.r, b.g, b.b)) }

    /// One scheme's colours.
    public struct Palette: Equatable, Sendable {
        public var ground: RGB, card: RGB, field: RGB, chosen: RGB
        public var ink: RGB, secondary: RGB
        /// Links, switches and the main button; what is written on it.
        public var accent: RGB, onAccent: RGB
        public var hairline: RGB, hover: RGB

        /// `source`: the space's colour. None (an error page, an incognito window) leaves the paper plain and presses in ink.
        public init(accent source: RGB?, dark: Bool) {
            let far: RGB = dark ? .white : .black
            let paper = HexColor.components(NoteLook.paper(dark: dark)).map { RGB($0.r, $0.g, $0.b) } ?? (dark ? .black : .white)
            let ground = source.map { paper.mixed(with: $0, Double(ChatLook.groundTint)) } ?? paper
            func over(_ fill: Design.Ink.Fill) -> RGB { ground.mixed(with: RGB(fill.white, fill.white, fill.white), fill.alpha) }
            self.ground = ground
            card = dark ? ground.mixed(with: .white, Double(ChatLook.darkLift)) : .white
            field = over(Design.Ink.rowHover(light: !dark))
            chosen = dark ? ground.mixed(with: .white, 0.14) : .white
            let ink = over(Design.Ink.text(.primary, light: !dark))
            self.ink = ink
            hairline = over(Design.Ink.separator(light: !dark))
            hover = over(Design.Ink.rowHover(light: !dark))
            let grounds = [ground, card, chosen]
            /// `wanted`, or the nearest to it towards the ink that reads on all of them.
            func readable(_ wanted: RGB) -> RGB {
                var colour = wanted, step = 0.0
                while step < 1, grounds.contains(where: { ChromiumPageLook.contrast(colour, $0) < ChromiumPageLook.minimumContrast }) {
                    step += 0.02
                    colour = wanted.mixed(with: far, step)
                }
                return colour
            }
            // The tokens' secondary ink (50 %) is for labels: these pages explain things in it.
            secondary = readable(ground.mixed(with: far, 0.64))
            let accent = readable(source ?? ink)
            self.accent = accent
            onAccent = ChromiumPageLook.contrast(.white, accent) >= ChromiumPageLook.contrast(.black, accent) ? .white : .black
        }
    }

    static func css(_ c: RGB) -> String { "rgb(\(channels(c)))" }
    static func channels(_ c: RGB) -> String {
        [c.r, c.g, c.b].map { String(Int((min(1, max(0, $0)) * 255).rounded())) }.joined(separator: ",")
    }
    private static func px(_ v: Double) -> String { v == v.rounded() ? "\(Int(v))px" : "\(v)px" }

    /// `rule(light)`, and `rule(dark)` where pages are dark.
    private static func both(_ accent: RGB?, _ rule: (Palette) -> String) -> String {
        rule(Palette(accent: accent, dark: false)) + "\n@media (prefers-color-scheme: dark) { " + rule(Palette(accent: accent, dark: true)) + " }"
    }

    private static let font = "-apple-system, system-ui, sans-serif"

    private static var cardShadow: String {
        let s = TabLook.card
        return "0 \(px(s.drop)) \(px(s.sigma * 2)) rgba(0,0,0,\(s.opacity))"
    }

    /// A dialog's or menu's: the popover token's. A layer's shadow radius is a Gaussian's σ, CSS's blur is twice that.
    private static var floatShadow: String {
        let s = Design.Shadow.popover
        return "0 \(px(-s.y)) \(px(s.radius * 2)) rgba(0,0,0,\(s.opacity))"
    }

    // MARK: Built-in pages

    /// The variables Chromium's own pages are drawn from. They pass through every shadow root, so one sheet on the document
    /// colours the whole page.
    public static func builtInCSS(accent: RGB?) -> String {
        both(accent) { p in
            let v: [(String, String)] = [
                ("--cr-fallback-color-primary", css(p.accent)), ("--cr-fallback-color-on-primary", css(p.onAccent)),
                ("--color-button-background-prominent", css(p.accent)), ("--color-button-foreground-prominent", css(p.onAccent)),
                ("--color-button-foreground", css(p.accent)), ("--color-button-border", css(p.hairline)),
                ("--color-toggle-button-track-on", css(p.accent)), ("--color-toggle-button-thumb-on", css(p.onAccent)),
                ("--color-toggle-button-thumb-on-hover", css(p.onAccent)),
                ("--color-checkbox-foreground-checked", css(p.accent)), ("--color-link-foreground-default", css(p.accent)),
                ("--color-sys-state-focus-ring", css(p.accent)), ("--color-tab-nav-item-selected", css(p.accent)),
                ("--color-primary-foreground", css(p.ink)), ("--color-secondary-foreground", css(p.secondary)),
                ("--cr-primary-text-color", css(p.ink)), ("--cr-secondary-text-color", css(p.secondary)),
                ("--cr-title-text-color", css(p.ink)), ("--cr-link-color", css(p.accent)),
                ("--cr-fallback-color-on-surface-rgb", channels(p.ink)), ("--cr-fallback-color-surface", css(p.ground)),
                ("--color-webui-card-background", css(p.card)), ("--cr-card-background-color", css(p.card)),
                ("--cr-card-border-radius", px(Double(Design.Radius.menu))), ("--cr-card-shadow", cardShadow),
                ("--cr-menu-background-color", css(p.card)), ("--cr-menu-shadow", floatShadow), ("--cr-dialog-background-color", css(p.card)),
                ("--cr-dialog-border-radius", px(Double(Design.Radius.menu))),
                ("--cr-separator-color", css(p.hairline)), ("--cr-scrollable-border-color", css(p.hairline)),
                ("--color-history-page-separator", css(p.hairline)), ("--md-toolbar-border", "1px solid \(css(p.hairline))"),
                ("--md-background-color", css(p.ground)), ("--cr-hover-background-color", css(p.hover)),
                ("--color-toolbar-search-field-background", css(p.field)), ("--cr-toolbar-search-field-background", css(p.field)),
                ("--cr-toolbar-search-field-border-radius", px(Double(Design.Radius.menuRow))),
                ("--color-nav-menu-item", css(p.ink)), ("--color-nav-menu-item-selected", css(p.ink)),
                ("--color-nav-menu-item-background-hover", css(p.hover)),
                ("--color-nav-menu-item-background-selected", css(p.chosen)),
                ("--color-settings-nav-menu-item-foreground", css(p.ink)),
                ("--color-settings-nav-menu-item-foreground-selected", css(p.ink)),
                ("--color-settings-nav-menu-item-icon", css(p.secondary)),
                ("--color-settings-webui-page-background", css(p.ground)), ("--color-webui-page-background", css(p.ground)),
                ("--color-settings-section-background", css(p.card)), ("--color-settings-title-text", css(p.ink)),
                ("--color-settings-row-background-hovered", css(p.hover)),
                ("--color-webui-dialog-background", css(p.card)), ("--color-webui-dialog-container-background", css(p.field)),
                ("--cr-fallback-color-base-container", css(p.field)), ("--cr-fallback-color-divider", css(p.hairline)),
                ("--cr-fallback-color-surface1", css(p.field)), ("--cr-fallback-color-surface2", css(p.field)),
                ("--cr-fallback-color-surface3", css(p.field)), ("--cr-fallback-color-neutral-container", css(p.field)),
                ("--color-chip-border", css(p.hairline)), ("--cr-fallback-color-tonal-outline", css(p.hairline)),
                ("--color-chip-background-selected", css(p.accent)), ("--color-chip-foreground-selected", css(p.onAccent)),
                ("--color-chip-icon-selected", css(p.onAccent)), ("--color-chip-icon", css(p.accent)),
                ("--color-button-background-tonal", css(p.field)), ("--color-button-foreground-tonal", css(p.ink)),
                ("--color-menu-background", css(p.card)), ("--color-menu-item-foreground", css(p.ink)),
                ("--color-menu-separator", css(p.hairline)),
            ]
            return "html:root { background: \(css(p.ground)); " + v.map { "\($0.0): \($0.1) !important;" }.joined(separator: " ") + " }"
                + " html:root > body { background: \(css(p.ground)); color: \(css(p.ink)); font-family: \(font) !important; }"
        }
    }

    /// What variables don't reach: shapes inside the pages' shadow roots.
    public static func partsCSS(accent: RGB?) -> String {
        """
        .cr-nav-menu-item { border-radius: \(px(Double(Design.Radius.menuRow))) !important; margin-inline: 8px !important; padding-inline: 16px 8px !important; font-weight: 500; transition: background-color \(Design.Motion.hover)s; }
        .cr-nav-menu-item > cr-ripple, .cr-nav-menu-item > #ink { display: none; }
        .cr-nav-menu-item[selected], .cr-nav-menu-item.selected { box-shadow: \(cardShadow); }
        :host(cr-toolbar-search-field) { border-radius: \(px(Double(Design.Radius.menuRow))) !important; --cr-toolbar-search-field-border-radius: \(px(Double(Design.Radius.menuRow))) !important; }
        :host(cr-button) { border-radius: \(px(Double(Design.Radius.dialogButton))) !important; }
        dialog { box-shadow: \(floatShadow) !important; }
        :host(cr-action-menu) dialog { border-radius: \(px(Double(Design.Radius.menu))) !important; }
        :host(flags-app) #search, :host(flags-experiment) select { border-radius: \(px(Double(Design.Radius.dialogButton))) !important; }
        """ + "\n" + both(accent) { p in
            // Set where the menu's rows are, over the colours they name there themselves.
            ".cr-nav-menu-item { --cr-nav-menu-item-color: \(css(p.ink)) !important; --cr-nav-menu-item-color-selected: \(css(p.ink)) !important; "
                + "--cr-nav-menu-item-icon-color: \(css(p.secondary)) !important; --cr-nav-menu-item-icon-color-hover: \(css(p.ink)) !important; "
                + "--cr-nav-menu-item-icon-color-selected: \(css(p.accent)) !important; "
                + "--cr-nav-menu-item-background-color-hover: \(css(p.hover)) !important; "
                + "--cr-nav-menu-item-background-color-selected: \(css(p.chosen)) !important; } "
                + ":host(cr-tabs) { --cr-tabs-selected-color: \(css(p.accent)) !important; } "
                // Named on the host itself, so the page's own names don't reach it.
                + ":host(cr-action-menu) dialog { background: \(css(p.card)) !important; border: .5px solid \(css(p.hairline)) !important; } "
                + ":host(flags-app) { background: \(css(p.ground)) !important; --link-color: \(css(p.accent)) !important; "
                + "--interactive-color: \(css(p.accent)) !important; --primary-color: \(css(p.ink)) !important; "
                + "--secondary-color: \(css(p.secondary)) !important; --separator-color: \(css(p.hairline)) !important; "
                + "--toolbar-color: \(css(p.ground)) !important; --input-background: \(css(p.field)) !important; } "
                + ":host(flags-experiment[is-default_]) select { background: \(css(p.card)); border: 1px solid \(css(p.hairline)); color: \(css(p.ink)); } "
                + ":host(flags-experiment:not([is-default_])) select { color: \(css(p.onAccent)); }"
        }
    }

    // MARK: Pages that didn't load, and warnings

    /// Chromium's pages about a connection. Not Safe Browsing's (malware, phishing): that one stays red.
    static let warnings = ["neterror", "ssl", "bad-clock", "captive-portal", "https-only", "insecure-form", "lookalike-url"]

    /// The crashed tab's face (CrashedPage), for a page that couldn't be reached, instead of Chromium's pixel page.
    static func face(_ ink: RGB) -> String {
        let svg = "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 96 103' fill='none' stroke='\(css(ink))' stroke-width='12' stroke-linecap='round'>"
            + "<path d='M10 8.75l26 26M36 8.75l-26 26M60.5 8.75l26 26M86.5 8.75l-26 26'/>"
            + "<path stroke-width='13' d='M14.7 91.3C35 78.2 64 78.2 84.3 91.3'/></svg>"
        return "url(\"data:image/svg+xml,\(svg.replacingOccurrences(of: "#", with: "%23"))\")"
    }

    public static func errorCSS() -> String {
        let pages = "body:is(" + warnings.map { "." + $0 }.joined(separator: ", ") + ")"
        let reached = "body.neterror"
        return """
        \(pages) { font-family: \(font) !important; }
        \(pages) h1, \(pages) h1 span { font-weight: 600; letter-spacing: -.01em; }
        \(pages) button { border-radius: \(px(Double(Design.Radius.dialogButton))); font-family: inherit; font-weight: 500; padding: 8px 14px; }
        \(pages) #enhanced-protection-message { border-radius: \(px(Double(Design.Radius.menu))); }
        @media (min-width: 421px) and (min-height: 561px) {
          html:not(.offline) > \(reached) #main-content { text-align: center; }
          html:not(.offline) > \(reached) #main-frame-error { margin-top: 22vh; }
          html:not(.offline) > \(reached) .icon-generic { width: 64px; height: 69px; margin-bottom: 32px; }
          html:not(.offline) > \(reached) #buttons { display: flex; justify-content: center; gap: 8px; margin-top: 28px; }
          html:not(.offline) > \(reached) #buttons::after { display: none; }
          html:not(.offline) > \(reached) #suggestions-list { width: fit-content; margin-inline: auto; text-align: start; }
        }
        """ + "\n" + both(nil) { p in
            "\(pages) { --background-color: \(css(p.ground)); --heading-color: \(css(p.ink)); --text-color: \(css(p.secondary)); "
                + "--error-code-color: \(css(p.secondary)); --link-color: \(css(p.accent)); --small-link-color: \(css(p.secondary)); "
                + "--primary-button-fill-color: \(css(p.accent)); --primary-button-fill-color-active: \(css(p.accent)); "
                + "--primary-button-text-color: \(css(p.onAccent)); --quiet-background-color: \(css(p.ground)); "
                + "--secondary-button-fill-color: \(css(p.card)); --secondary-button-border-color: \(css(p.ground.mixed(with: p.ink, 0.3))); "
                + "--secondary-button-hover-fill-color: \(css(p.hover)); --secondary-button-hover-border-color: \(css(p.ground.mixed(with: p.ink, 0.3))); "
                + "--secondary-button-text-color: \(css(p.ink)); background: \(css(p.ground)); color: \(css(p.secondary)); } "
                + "\(pages) #enhanced-protection-message { background: \(css(p.card)); border-color: \(css(p.hairline)); } "
                + "\(reached) .icon-generic { content: \(face(p.secondary)); filter: none; } "
                + "\(reached) #sub-frame-error, \(reached) #sub-frame-error:hover { background-color: \(css(p.field)); } "
                + "\(reached) #sub-frame-error-details { color: \(css(p.secondary)); text-shadow: none; }"
        }
    }

    /// The page of a site shown with Safari's engine that couldn't be reached: the same look as Chromium's.
    public static func webKitErrorPage(host: String, message: String, title: String) -> String {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        }
        let colours = both(nil) { p in
            "body { color: \(css(p.secondary)); background: \(css(p.ground)); } h1 { color: \(css(p.ink)); } i { content: \(face(p.secondary)); }"
        }
        return """
        <!doctype html><meta charset="utf-8"><meta name="color-scheme" content="light dark"><title>\(esc(host))</title>
        <style>body { font: 15px/1.5 \(font); margin: 0; text-align: center; }
        div { max-width: 520px; margin: 22vh auto 0; padding: 0 24px; } i { display: block; width: 64px; height: 69px; margin: 0 auto 32px; }
        h1 { font-size: 24px; line-height: 1.25; font-weight: 600; letter-spacing: -.01em; margin: 0 0 12px; } p { margin: 0; overflow-wrap: anywhere; }
        \(colours)</style>
        <div><i></i><h1>\(esc(title))</h1><p>\(esc(host)): \(esc(message))</p></div>
        """
    }

    // MARK: Putting them on a page

    private static func literal(_ parts: [String]) -> String {
        String(data: (try? JSONSerialization.data(withJSONObject: parts)) ?? Data("[]".utf8), encoding: .utf8) ?? "[]"
    }

    /// Run at document start with Cra's other scripts, so an error page never shows Chromium's look first.
    public static var errorScript: String {
        """
        (() => {
          if (location.protocol !== 'chrome-error:' || window.__craErrorLook) return;
          const sheet = window.__craErrorLook = new CSSStyleSheet();
          sheet.replaceSync(\(literal([errorCSS()]))[0]);
          document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet];
        })();
        """
    }

    /// Whether `url` is one of Chromium's own pages. The script checks the document again.
    public static func isBuiltIn(_ url: String) -> Bool { url.lowercased().hasPrefix("chrome://") }

    /// Run in Cra's world once a built-in page commits, and again when its space's colour changes: the second run replaces
    /// the sheets' text. The shapes go into every shadow root there is, and into each one that comes later.
    public static func builtInScript(accent hex: String?) -> String {
        let colour = hex.flatMap(HexColor.components).map { RGB($0.r, $0.g, $0.b) }
        return """
        (() => {
          if (location.protocol !== 'chrome:') return;
          const css = \(literal([builtInCSS(accent: colour), partsCSS(accent: colour)]));
          let look = window.__craBuiltInLook;
          if (!look) {
            look = window.__craBuiltInLook = { page: new CSSStyleSheet(), parts: new CSSStyleSheet() };
            document.adoptedStyleSheets = [...document.adoptedStyleSheets, look.page];
            const seen = new WeakSet();
            // Elements whose code hasn't loaded yet: they get their shadow root later, which no observer reports.
            let waiting = new Set();
            const visit = element => {
              if (element.shadowRoot) watch(element.shadowRoot);
              else if (element.localName.includes('-')) waiting.add(element);
            };
            const find = node => { visit(node); node.querySelectorAll('*').forEach(visit); };
            const again = () => {
              const before = waiting;
              waiting = new Set();
              for (const element of before) if (element.isConnected) visit(element);
            };
            const watch = root => {
              if (seen.has(root)) return;
              seen.add(root);
              if (root !== document) root.adoptedStyleSheets = [...root.adoptedStyleSheets, look.parts];
              root.querySelectorAll('*').forEach(visit);
              new MutationObserver(records => {
                again();
                for (const record of records) for (const node of record.addedNodes) if (node.nodeType === 1) find(node);
              }).observe(root, { childList: true, subtree: true });
            };
            watch(document);
            for (const wait of [50, 150, 400, 1000, 2500, 5000, 10000, 20000]) setTimeout(again, wait);
          }
          look.page.replaceSync(css[0]);
          look.parts.replaceSync(css[1]);
        })();
        """
    }
}

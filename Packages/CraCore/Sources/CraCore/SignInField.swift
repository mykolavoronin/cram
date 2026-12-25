import Foundation

/// The page's side of the key Cra draws in a sign-in field, which opens macOS's Passwords panel (ApplePasswords). It
/// runs in Cra's isolated world, in the main frame only, and never reads what a field holds: only which field has the
/// keys and where it is. A page can't tell the key is there, as nothing is added to it.
public enum SignInField {
    /// Where the key goes: the middle of its place in the page's viewport, in CSS pixels, and the page's pixel ratio
    /// (its zoom times the screen's scale).
    public struct Spot: Codable, Equatable, Sendable {
        public var x: Double
        public var y: Double
        public var ratio: Double

        public init(x: Double, y: Double, ratio: Double) {
            self.x = x
            self.y = y
            self.ratio = ratio
        }

        /// The key's frame in a page view of `size` points (origin at the bottom left unless `flipped`), on a screen of
        /// `scale` pixels a point. Nil when it would not lie wholly in the page.
        public func frame(side: CGFloat, in size: CGSize, scale: CGFloat, flipped: Bool = false) -> CGRect? {
            guard ratio > 0, scale > 0, x.isFinite, y.isFinite else { return nil }
            let zoom = CGFloat(ratio) / scale
            let mid = CGPoint(x: CGFloat(x) * zoom, y: CGFloat(y) * zoom)
            let frame = CGRect(x: (mid.x - side / 2).rounded(), y: ((flipped ? mid.y : size.height - mid.y) - side / 2).rounded(),
                               width: side, height: side)
            return CGRect(origin: .zero, size: size).contains(frame) ? frame : nil
        }
    }

    /// What one `watch` answered.
    public enum Change: Equatable, Sendable {
        case show(Spot)
        /// No sign-in field has the keys, or the page is moving under it.
        case hide
        /// The document went, or a later watch took over: this one is done.
        case ended

        public init(answer: String?) {
            switch answer {
            case nil, "ended": self = .ended
            case "": self = .hide
            case let text?:
                self = (try? JSONDecoder().decode(Spot.self, from: Data(text.utf8))).map(Change.show) ?? .hide
            }
        }
    }

    /// The width the key needs at a field's end, in CSS pixels.
    public static let slot = 28

    /// Answers once, when the key's place is no longer `last` (the previous answer, "" for no key): the new place as JSON,
    /// "" for none, or "ended" once a later watch replaces it. It waits on the page's own events, without polling. While
    /// the page scrolls the key is away, and it comes back once the page has been still for 150 ms.
    public static func watch(last: String) -> String {
        let literal = String(decoding: (try? JSONEncoder().encode(last)) ?? Data("\"\"".utf8), as: UTF8.self)
        return """
        (() => {
          const last = \(literal), slot = \(slot);
          const usable = el => el instanceof HTMLInputElement && !el.readOnly && !el.matches(':disabled') &&
              el.getClientRects().length > 0 && el.checkVisibility({checkOpacity: true, checkVisibilityCSS: true});
          const tokens = el => el.autocomplete.toLowerCase().split(/\\s+/);
          const signsIn = el => {
            const t = tokens(el);
            if (t.includes('new-password') || t.includes('one-time-code')) return false;
            if (el.type === 'password') return true;
            if (!['text', 'email', 'tel'].includes(el.type)) return false;
            if (t.includes('username') || t.includes('current-password')) return true;
            if (!el.form) return false;
            const passwords = [...el.form.elements].filter(e => e instanceof HTMLInputElement && e.type === 'password' && usable(e));
            return passwords.length === 1 && !tokens(passwords[0]).includes('new-password');
          };
          const field = () => {
            if (window !== top || !isSecureContext || document.hidden || !document.hasFocus()) return null;
            let el = document.activeElement;
            while (el?.shadowRoot?.activeElement) el = el.shadowRoot.activeElement;
            return usable(el) && signsIn(el) ? el : null;
          };
          const place = () => {
            const el = field();
            if (!el || (window.visualViewport?.scale ?? 1) !== 1) return '';
            const r = el.getBoundingClientRect(), root = el.getRootNode(), y = r.top + r.height / 2;
            if (r.height < 18) return '';
            for (let i = 0; i < 4; i++) {
              const x = r.right - slot * (i + 0.5) - 2;
              if (x - slot / 2 < r.left + r.width / 2) return '';
              if (root.elementFromPoint(x, y) === el) return JSON.stringify({x, y, ratio: devicePixelRatio});
            }
            return '';
          };
          window.__craEndSignInWatch?.();
          return new Promise(resolve => {
            let timer = 0;
            const sizes = new ResizeObserver(() => soon(50));
            const heard = [[window, 'focusin'], [window, 'focusout'], [window, 'focus'], [window, 'blur'],
                           [document, 'visibilitychange']];
            const moved = [[window, 'scroll'], [window, 'resize']];
            const finish = answer => {
              clearTimeout(timer);
              sizes.disconnect();
              for (const [target, name] of heard) target.removeEventListener(name, turned, true);
              for (const [target, name] of moved) target.removeEventListener(name, moving, true);
              delete window.__craEndSignInWatch;
              resolve(answer);
            };
            const check = () => { const now = place(); if (now !== last) finish(now); };
            const soon = delay => { clearTimeout(timer); timer = setTimeout(check, delay); };
            const turned = () => soon(0);
            const moving = () => { if (last) finish(''); else soon(150); };
            window.__craEndSignInWatch = () => finish('ended');
            for (const [target, name] of heard) target.addEventListener(name, turned, true);
            for (const [target, name] of moved) target.addEventListener(name, moving, true);
            const el = field();
            if (last && el) { sizes.observe(el); sizes.observe(document.documentElement); }
            soon(last ? 0 : 150);
          });
        })()
        """
    }
}

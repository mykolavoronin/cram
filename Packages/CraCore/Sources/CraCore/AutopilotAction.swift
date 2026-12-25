import Foundation

/// Max ▸ Autopilot (Cram's own, after Dia's): an AI command-line tool (`MaxCLI`) reads the page and names one step at a
/// time, and Cram does it in the tab. The tool never acts: it only answers with an `AutopilotAction`, which
/// `AutopilotPolicy` allows, puts to the person, or refuses.
public struct AutopilotAction: Decodable, Equatable, Sendable {
    public enum Kind: String, Decodable, CaseIterable, Sendable {
        case open, click, fill, choose, press, scroll, back, wait, ask, done, fail
    }

    /// What the model says the step does to the world. It can only make Cram more careful, never less.
    public enum Effect: String, Decodable, CaseIterable, Sendable {
        case none, sends, buys, posts, deletes, changesAccount
    }

    public enum Key: String, CaseIterable, Sendable {
        case enter = "Enter", escape = "Escape", tab = "Tab", up = "ArrowUp", down = "ArrowDown", left = "ArrowLeft", right = "ArrowRight"
    }

    public let note: String
    public let kind: Kind
    public let ref: String?
    public let text: String?
    public let effect: Effect

    public init(_ kind: Kind, ref: String? = nil, text: String? = nil, effect: Effect = .none, note: String = "") {
        self.note = note
        self.kind = kind
        self.ref = ref
        self.text = text
        self.effect = effect
    }

    private enum CodingKeys: String, CodingKey { case note, kind = "action", ref, text, effect }

    /// An action Cram doesn't know fails the answer. An effect it doesn't know, or none given, counts as sending, so the
    /// person is asked.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        note = AutopilotText.line((try? c.decodeIfPresent(String.self, forKey: .note)) ?? "", limit: 300)
        ref = (try? c.decodeIfPresent(String.self, forKey: .ref)).flatMap { $0.isEmpty ? nil : $0 }
        text = try? c.decodeIfPresent(String.self, forKey: .text)
        effect = (try? c.decode(Effect.self, forKey: .effect)) ?? .sends
    }

    public static let schema = MaxSchema.object([
        .init("note", .string("One short sentence: what the page shows and why this is the next step. Keep facts the task needs later here.")),
        .init("action", .choice(Kind.allCases.map(\.rawValue), """
        The one next step. open: go to the address in text. click: click ref. fill: replace what is in the field ref with text. \
        choose: pick the option named in text in the select ref. press: press the key named in text (\(Key.allCases.map(\.rawValue).joined(separator: ", "))). \
        scroll: text is up or down. back: the previous page. wait: the page is still loading. ask: put the question in text to the person. \
        done: the task is finished and text is the answer for the person. fail: it can't be done and text says why.
        """)),
        .init("ref", .optionalString("The element's ref from the page's list, for click, fill and choose")),
        .init("text", .optionalString("See action")),
        .init("effect", .choice(Effect.allCases.map(\.rawValue),
                                "What this step does outside the page: sends a message or a form, buys, posts, deletes, changes an account or a setting, or none")),
    ])

    /// Two steps that are the same step again: how a run notices it is going round in circles, and what a person's No covers.
    public var signature: String { "\(kind.rawValue)|\(ref ?? "")|\(text ?? "")" }

    public var key: Key? { Key.allCases.first { $0.rawValue.lowercased() == text?.trimmingCharacters(in: .whitespaces).lowercased() } }
}

enum AutopilotText {
    /// One line of at most `limit` characters.
    static func line(_ text: String, limit: Int) -> String {
        let one = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return one.count > limit ? one.prefix(limit - 1) + "…" : one
    }
}

/// What the page's element is, read from the page right before a step. The page writes all of it, so it is evidence of what
/// a careful page offers, not proof: `AutopilotPolicy` allows what it recognizes and asks about the rest.
public struct AutopilotTarget: Decodable, Equatable, Sendable {
    public struct Form: Decodable, Equatable, Sendable {
        public var hasPassword: Bool
        /// Only looks something up: sent as a GET, with a search field or a search landmark.
        public var isSearch: Bool

        public init(hasPassword: Bool = false, isSearch: Bool = false) {
            self.hasPassword = hasPassword
            self.isSearch = isSearch
        }
    }

    public var tag: String
    public var role: String
    public var name: String
    /// An input's or button's type, as the browser reads it (a button in a form without one submits).
    public var type: String
    public var autocomplete: String
    /// The field's own name, id and placeholder.
    public var hints: String
    /// A link's whole address.
    public var href: String?
    public var form: Form?
    public var isEditable: Bool
    public var isMultiline: Bool
    /// It says it opens a menu or shows more of the page (aria-haspopup, aria-expanded).
    public var expands: Bool
    public var downloads: Bool

    public init(tag: String = "button", role: String = "", name: String = "", type: String = "", autocomplete: String = "",
                hints: String = "", href: String? = nil, form: Form? = nil, isEditable: Bool = false, isMultiline: Bool = false,
                expands: Bool = false, downloads: Bool = false) {
        self.tag = tag
        self.role = role
        self.name = name
        self.type = type
        self.autocomplete = autocomplete
        self.hints = hints
        self.href = href
        self.form = form
        self.isEditable = isEditable
        self.isMultiline = isMultiline
        self.expands = expands
        self.downloads = downloads
    }

    /// Runs in Cram's isolated world with the element as `this` (the focused one when it is the document) and returns the
    /// JSON this type decodes. It climbs from an icon inside a control to the control, which is what the click reaches.
    public static let script = """
    function() {
      let el = this;
      if (el === document) {
        el = document.activeElement || document.body;
        while (el.shadowRoot && el.shadowRoot.activeElement) el = el.shadowRoot.activeElement;
      }
      if (!(el instanceof Element)) el = el.parentElement || document.body;
      const control = 'a[href],area[href],button,input,select,textarea,summary,label,option,[role],[contenteditable]';
      const up = n => { for (let e = n; e; e = e.parentElement || (e.getRootNode() instanceof ShadowRoot ? e.getRootNode().host : null)) if (e.matches(control)) return e; return n; };
      el = up(el);
      if (el.localName === 'label' && el.control) el = el.control;
      const link = el.closest('a[href],area[href]'), form = el.form || el.closest('form');
      const cut = (s, n) => String(s || '').replace(/\\s+/g, ' ').trim().slice(0, n);
      const attr = n => el.getAttribute(n) || '';
      const labels = (attr('aria-labelledby').split(/\\s+/).map(i => i && el.getRootNode().getElementById && el.getRootNode().getElementById(i)).filter(Boolean).map(n => n.textContent).join(' '));
      const button = el instanceof HTMLInputElement && ['submit', 'button', 'reset', 'image'].includes(el.type);
      const editable = el.isContentEditable || el instanceof HTMLTextAreaElement ||
        el instanceof HTMLInputElement && !button && !['checkbox', 'radio', 'file', 'range', 'color', 'hidden'].includes(el.type);
      const labelled = el.labels && el.labels.length ? el.labels[0].textContent : '';
      const inner = [...el.querySelectorAll('img[alt],svg title')].map(n => n.alt || n.textContent).join(' ');
      const own = labels || attr('aria-label') || (button ? el.value : '') || labelled || (editable ? attr('placeholder') : el.textContent + ' ' + inner) || attr('title') || attr('alt');
      const inputs = form ? [...form.elements] : [];
      const search = form && form.method === 'get' && !inputs.some(i => i instanceof HTMLTextAreaElement || i.type === 'password') &&
        (form.getAttribute('role') === 'search' || !!form.closest('search,[role=search]') ||
         inputs.some(i => i.type === 'search' || ['q', 'query', 's', 'search', 'keyword', 'keywords'].includes(String(i.name).toLowerCase())));
      return JSON.stringify({
        tag: el.localName, role: attr('role').toLowerCase(), name: cut(own, 200), type: cut(el.type, 30).toLowerCase(),
        autocomplete: cut(attr('autocomplete'), 100).toLowerCase(), hints: cut([attr('name'), el.id, attr('placeholder')].join(' '), 200),
        href: link ? cut(link.href, 4000) : null,
        form: form ? {hasPassword: inputs.some(i => i.type === 'password'), isSearch: !!search} : null,
        isEditable: !!editable, isMultiline: el.isContentEditable || el instanceof HTMLTextAreaElement,
        expands: ['menu', 'true', 'listbox', 'tree', 'grid', 'dialog'].includes(attr('aria-haspopup')) || el.hasAttribute('aria-expanded'),
        downloads: !!(link && link.hasAttribute('download'))
      });
    }
    """
}

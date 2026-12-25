import AppKit
import CraEngine
import PDFKit
import SwiftUI

/// ⌘P's window: the page as it will come out of the printer and what can be changed about it, on Cram's dialog card in
/// place of macOS's print panel (Elena, 25 Dec 2026: one look for everything, printing too). Chromium makes the PDF
/// (CraCore `PrintJob`), PDFKit shows and prints it. "More Options…" hands the same pages to macOS's own panel, which has
/// the printer's trays, colour and presets. A PDF in a tab and a page on Safari's engine go to macOS's panel at once:
/// neither can be asked for a PDF of itself.
@MainActor
enum PrintWindow {
    private(set) static weak var model: PrintModel?
    /// Kept while it shows.
    private static var panel: DialogPanel?

    static func open(_ host: PageCommandHost) {
        guard let browser = host.commandBrowser, let title = host.commandPage?.title, host.commandWindow != nil else { return }
        guard !(browser is WebKitBrowser) else { return browser.print() }
        browser.sendDevToolsMethod(SavePageAs.probe.method, params: SavePageAs.probe.params) { [weak host, weak browser] reply, _ in
            MainActor.assumeIsolated {
                guard let host, let browser, host.commandBrowser === browser, let window = host.commandWindow else { return }
                // No type: a note, a chat or a page that doesn't answer.
                guard let type = SavePageAs.contentType(fromProbeReply: reply), SavePageAs.action(contentType: type) == .chooseFormat else { return browser.print() }
                show(browser, title: title, over: window, host: host)
            }
        }
    }

    private static func show(_ browser: CraBrowser, title: String, over window: NSWindow, host: PageCommandHost) {
        guard DialogPanel.host(for: window).attachedSheet == nil else { return }
        let model = PrintModel(browser: browser, title: title)
        let size = PrintLook.size(over: DialogPanel.host(for: window).frame.size)
        let panel = DialogPanel(over: window, content: PrintView(model: model, size: size).environment(\.dialogPalette, .app))
        panel.title = L10n.tr("Print")
        panel.handleKey = { [weak model] event in
            guard let model, event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]),
                  (event.window?.firstResponder as? NSTextInputClient)?.hasMarkedText() != true else { return false }
            switch event.keyCode {
            case 36, 76: model.finish(.print); return true
            case 53: model.finish(.cancel); return true
            default: return false
            }
        }
        var outcome = PrintModel.Outcome.cancel
        model.close = { [weak panel] in
            outcome = $0
            panel?.close()
        }
        // The sheet is off the window by then, which holds one at a time: the save panel and macOS's print panel are sheets too.
        panel.onDismiss = { [weak host] in
            model.stop()
            Self.panel = nil
            DispatchQueue.main.async { finish(model, outcome, over: window, host: host) }
        }
        Self.model = model
        Self.panel = panel
        panel.show()
        model.render()
    }

    private static func finish(_ model: PrintModel, _ outcome: PrintModel.Outcome, over window: NSWindow, host: PageCommandHost?) {
        guard outcome != .cancel, let document = model.output, window.isVisible else { return }
        if outcome == .print, model.printer == nil { return save(document, title: model.title, over: window, host: host) }
        let info = printInfo(model)
        guard let operation = document.printOperation(for: info, scalingMode: .pageScaleNone, autoRotate: false) else {
            host?.showCommandToast(L10n.tr("Couldn’t Print the Page"), action: nil)
            return
        }
        operation.jobTitle = model.title
        operation.showsPrintPanel = outcome == .moreOptions
        operation.showsProgressPanel = true
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }

    private static func printInfo(_ model: PrintModel) -> NSPrintInfo {
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        let job = model.job
        if let name = model.printer, let printer = NSPrinter(name: name) { info.printer = printer }
        info.orientation = .portrait
        info.paperSize = job.paper.size
        info.orientation = job.landscape ? .landscape : .portrait
        // The margins are in the PDF already.
        info.topMargin = 0
        info.bottomMargin = 0
        info.leftMargin = 0
        info.rightMargin = 0
        info.dictionary()[NSPrintInfo.AttributeKey.copies] = job.copies
        info.dictionary()[NSPrintInfo.AttributeKey.mustCollate] = true
        // Turned over the long edge as a book is, whichever way the sheet lies.
        let sides = !job.bothSides ? kPMDuplexNone : job.landscape ? kPMDuplexTumble : kPMDuplexNoTumble
        PMSetDuplex(OpaquePointer(info.pmPrintSettings()), PMDuplexMode(sides))
        info.updateFromPMPrintSettings()
        return info
    }

    private static func save(_ document: PDFDocument, title: String, over window: NSWindow, host: PageCommandHost?) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = PrintJob.fileName(title: title)
        panel.directoryURL = DownloadsFolder.current
        panel.canCreateDirectories = true
        panel.beginSheetModal(for: window) { [weak host] response in
            guard response == .OK, let url = panel.url else { return }
            let saved = (try? document.dataRepresentation()?.write(to: url)) != nil
            host?.showCommandToast(saved ? L10n.tr("Page Saved") : L10n.tr("Couldn’t Save the Page"), action: nil)
        }
    }
}

@MainActor
@Observable
final class PrintModel {
    enum Outcome { case print, moreOptions, cancel }

    let title: String
    let printers: [String]
    /// nil: Save as PDF.
    var printer: String?
    var job: PrintJob {
        didSet {
            guard job != oldValue else { return }
            if !job.looksLike(oldValue) { renderSoon() }
            if job.pages != oldValue.pages { choosePages() }
        }
    }
    /// The whole page, and the pages of it to print.
    private(set) var document: PDFDocument?
    private(set) var output: PDFDocument?
    private(set) var isRendering = false
    private(set) var failed = false

    @ObservationIgnored var close: (Outcome) -> Void = { _ in }
    @ObservationIgnored private weak var browser: CraBrowser?
    /// Counts what was asked of Chromium, so an answer for settings changed since is dropped.
    @ObservationIgnored private var asked = 0
    @ObservationIgnored private var waiting: DispatchWorkItem?

    init(browser: CraBrowser, title: String) {
        self.browser = browser
        self.title = title
        let names = NSPrinter.printerNames, info = NSPrintInfo.shared
        printers = names
        printer = names.contains(info.printer.name) ? info.printer.name : names.first
        job = PrintJob(paper: .matching(info.paperSize))
    }

    var total: Int? { document?.pageCount }
    var problem: String? { job.pagesProblem(total: total) }
    var canPrint: Bool { !isRendering && !failed && problem == nil && (output?.pageCount ?? 0) > 0 }

    func finish(_ outcome: Outcome) {
        guard outcome == .cancel || canPrint else { return }
        close(outcome)
    }

    /// The window is gone: no more is asked, and an answer on its way is dropped.
    func stop() {
        asked += 1
        waiting?.cancel()
    }

    /// Several changes at once (a scale run through with the arrow keys) make one PDF.
    private func renderSoon() {
        isRendering = true
        waiting?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.render() }
        waiting = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    func render() {
        asked += 1
        let number = asked
        isRendering = true
        guard let browser else { return show(nil) }
        browser.sendDevToolsMethod("Page.printToPDF", params: job.parametersJSON) { [weak self] reply, _ in
            MainActor.assumeIsolated {
                guard let self, self.asked == number else { return }
                self.show(PrintJob.pdf(fromReply: reply).flatMap(PDFDocument.init(data:)))
            }
        }
    }

    private func show(_ pdf: PDFDocument?) {
        isRendering = false
        failed = (pdf?.pageCount ?? 0) == 0
        document = pdf
        choosePages()
        CraLog.note("print window: \(readout)")
    }

    private func choosePages() {
        guard let document, problem == nil else { return }
        let picks = job.picks(total: document.pageCount)
        guard picks.count != document.pageCount else { output = document; return }
        let chosen = PDFDocument()
        for page in picks.compactMap({ document.page(at: $0)?.copy() as? PDFPage }) { chosen.insert(page, at: chosen.pageCount) }
        output = chosen
    }

    /// For scenarios: what the window shows.
    var readout: String {
        let sheet = output?.page(at: 0)?.bounds(for: .mediaBox).size ?? .zero
        return "pages=\(output?.pageCount ?? 0) of \(total ?? 0) sheet=\(Int(sheet.width.rounded()))x\(Int(sheet.height.rounded())) can=\(canPrint ? 1 : 0)"
    }
}

private struct PrintView: View {
    @Bindable var model: PrintModel
    let size: CGSize
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        HStack(spacing: 0) {
            preview
            settings.frame(width: PrintLook.side)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: Design.Radius.dialog, style: .continuous))
        .modifier(DialogSurface(cornerRadius: Design.Radius.dialog))
    }

    private var preview: some View {
        ZStack {
            Color(palette.listFill)
            if let output = model.output, !model.failed {
                PrintPreview(document: output)
                    .opacity(model.isRendering ? 0.5 : 1)
                    .animation(.easeOut(duration: Design.Motion.fade), value: model.isRendering)
                    .accessibilityLabel(L10n.tr("Preview"))
            } else if model.failed {
                Text(L10n.tr("This page can’t be shown here. Try macOS’s print window from More Options…"))
                    .font(.system(size: Design.TypeSize.body))
                    .foregroundStyle(Color(palette.body))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 260)
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.tr("Print"))
                .font(.system(size: Design.TypeSize.dialogTitle, weight: .semibold))
                .foregroundStyle(Color(palette.title))
            Text(amount)
                .font(.system(size: Design.TypeSize.body))
                .foregroundStyle(Color(palette.body))
                .padding(.top, 4)
                .padding(.bottom, 14)
            ScrollView(.vertical, showsIndicators: false) { rows }
            Spacer(minLength: 12)
            Button(L10n.tr("More Options…")) { model.finish(.moreOptions) }
                .buttonStyle(.plain)
                .font(.system(size: Design.TypeSize.tooltip))
                .foregroundStyle(Color(palette.body))
                .disabled(!model.canPrint)
                .help(L10n.tr("Opens macOS’s print window with the same pages"))
                .padding(.bottom, 12)
            HStack(spacing: 7) {
                Spacer(minLength: 0)
                DialogButton(title: L10n.tr("Cancel"), key: "ESC", enabled: true, style: .secondary) { model.finish(.cancel) }
                DialogButton(title: model.printer == nil ? L10n.tr("Save") : L10n.tr("Print"), key: "↩", enabled: model.canPrint, style: .accent) {
                    model.finish(.print)
                }
            }
        }
        .padding(PrintLook.inset)
    }

    private var amount: String {
        guard let total = model.total, model.problem == nil else { return " " }
        return model.printer == nil ? L10n.plural("%lld pages", model.job.picks(total: total).count)
            : L10n.plural("%lld sheets of paper", model.job.sheets(total: total))
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            row(L10n.tr("Printer")) {
                choice(model.printer ?? L10n.tr("Save as PDF")) {
                    ForEach(model.printers, id: \.self) { name in Button(name) { model.printer = name } }
                    if !model.printers.isEmpty { Divider() }
                    Button(L10n.tr("Save as PDF")) { model.printer = nil }
                }
            }
            row(L10n.tr("Pages")) {
                TextField("", text: $model.job.pages, prompt: Text(L10n.tr("All")).foregroundStyle(Color(palette.body)))
                    .textFieldStyle(.plain)
                    .font(.system(size: Design.TypeSize.body))
                    .foregroundStyle(Color(palette.fieldText))
                    .padding(.horizontal, 8)
                    .frame(width: 110, height: 26)
                    .background(RoundedRectangle(cornerRadius: Design.Radius.dialogField, style: .continuous).fill(Color(palette.fieldFill)))
                    .overlay(RoundedRectangle(cornerRadius: Design.Radius.dialogField, style: .continuous).strokeBorder(Color(palette.fieldEdge), lineWidth: 1))
                    .accessibilityLabel(L10n.tr("Pages"))
            }
            if let problem = model.problem {
                Text(problem)
                    .font(.system(size: Design.TypeSize.caption))
                    .foregroundStyle(Color(palette.destructiveFill))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.bottom, 4)
            }
            if model.printer != nil {
                row(L10n.tr("Copies")) {
                    HStack(spacing: 8) {
                        Text(verbatim: "\(model.job.copies)")
                            .font(.system(size: Design.TypeSize.body).monospacedDigit())
                            .foregroundStyle(Color(palette.title))
                        Stepper(L10n.tr("Copies"), value: $model.job.copies, in: 1...PrintJob.mostCopies).labelsHidden()
                    }
                }
                row(L10n.tr("Both Sides")) { SettingsSwitch(L10n.key("Both Sides"), isOn: $model.job.bothSides) }
            }
            row(L10n.tr("Direction")) {
                choice(model.job.landscape ? L10n.tr("Sideways") : L10n.tr("Upright")) {
                    Button(L10n.tr("Upright")) { model.job.landscape = false }
                    Button(L10n.tr("Sideways")) { model.job.landscape = true }
                }
            }
            row(L10n.tr("Paper")) {
                choice(model.job.paper.name) {
                    ForEach(papers) { paper in Button(paper.name) { model.job.paper = paper } }
                }
            }
            row(L10n.tr("Size")) {
                choice(percent(model.job.scale)) {
                    ForEach(PrintJob.scales, id: \.self) { scale in Button(percent(scale)) { model.job.scale = scale } }
                }
            }
            row(L10n.tr("Margins")) {
                choice(model.job.margins.name) {
                    ForEach(PrintJob.Margins.allCases, id: \.self) { margins in Button(margins.name) { model.job.margins = margins } }
                }
            }
            row(L10n.tr("Backgrounds")) { SettingsSwitch(L10n.key("Backgrounds"), isOn: $model.job.backgrounds) }
            row(L10n.tr("Title and Page Numbers")) { SettingsSwitch(L10n.key("Title and Page Numbers"), isOn: $model.job.headers) }
        }
    }

    private var papers: [PrintJob.Paper] {
        PrintJob.Paper.all.contains(model.job.paper) ? PrintJob.Paper.all : PrintJob.Paper.all + [model.job.paper]
    }

    private func percent(_ value: Int) -> String { (Double(value) / 100).formatted(.percent.precision(.fractionLength(0))) }

    private func row(_ title: String, @ViewBuilder _ control: () -> some View) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: Design.TypeSize.body))
                .foregroundStyle(Color(palette.body))
            Spacer(minLength: 0)
            control()
        }
        .frame(minHeight: PrintLook.row)
    }

    private func choice(_ value: String, @ViewBuilder _ items: () -> some View) -> some View {
        Menu(content: items) {
            HStack(spacing: 5) {
                Text(value).lineLimit(1).truncationMode(.middle)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small).foregroundStyle(Color(palette.body))
            }
            .font(.system(size: Design.TypeSize.body))
            .foregroundStyle(Color(palette.title))
            .frame(maxWidth: 150, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
    }
}

/// The pages one under the other, as wide as the room allows. White whatever the appearance: it is paper.
private struct PrintPreview: NSViewRepresentable {
    let document: PDFDocument

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.pageShadowsEnabled = true
        view.backgroundColor = .clear
        view.autoScales = true
        view.document = document
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        guard view.document !== document else { return }
        view.document = document
        view.autoScales = true
    }
}

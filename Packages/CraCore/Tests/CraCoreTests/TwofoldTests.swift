import CraCore
import Foundation
import Testing

/// What Cra asks of Twofold, Elena's file explorer (25 Dec 2026).
struct TwofoldTests {
    @Test func aLinkNamesEachFile() {
        #expect(Twofold.showLink(["/Users/me/a.pdf"])?.absoluteString == "twofold://show?path=/Users/me/a.pdf")
        #expect(Twofold.showLink(["/a/b.pdf", "/a/c.pdf"])?.absoluteString == "twofold://show?path=/a/b.pdf&path=/a/c.pdf")
    }

    /// A name with a link's own characters in it stays one path.
    @Test func aNameIsEscaped() throws {
        let path = "/Users/me/R&D 100% = a+b? #2 – Übersicht.pdf"
        let link = try #require(Twofold.showLink([path]))
        #expect(!link.absoluteString.contains("+") && !link.absoluteString.contains("#"))
        let items = URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems
        #expect(items == [URLQueryItem(name: "path", value: path)])
    }

    /// Twofold does nothing with a link it refuses, so none is made and the Finder shows the file.
    @Test func noLinkTwofoldWouldRefuse() {
        #expect(Twofold.showLink([]) == nil)
        #expect(Twofold.showLink(["Downloads/a.pdf"]) == nil)
        #expect(Twofold.showLink(["/Users/me/../you/a.pdf"]) == nil)
        #expect(Twofold.showLink(["/Users/me/a..b.pdf"]) != nil)
        #expect(Twofold.showLink(["/" + String(repeating: "a", count: Twofold.mostPathBytes)]) == nil)
        #expect(Twofold.showLink(Array(repeating: "/a", count: Twofold.mostPaths + 1)) == nil)
        #expect(Twofold.showLink(Array(repeating: "/" + String(repeating: "a", count: 1000), count: 100)) == nil)
    }

    /// Twofold up to 1.4 has no Save to Twofold: nothing offers it then.
    @Test func aServiceIsOfferedOnlyWhenTheAppListsIt() {
        let info: [String: Any] = ["NSServices": [["NSMenuItem": ["default": "Show in Twofold"]], ["NSMessage": "x"]]]
        #expect(Twofold.offers(Twofold.showService, info: info))
        #expect(!Twofold.offers(Twofold.saveService, info: info))
        #expect(!Twofold.offers(Twofold.showService, info: [:]))
    }

    @Test(arguments: [("Inbox: 3/4", "Inbox- 3-4.mhtml"), ("  ..hidden", "hidden.mhtml"), ("a\nb", "a b.mhtml"), ("", "Page.mhtml"), ("...", "Page.mhtml")])
    func aTitleBecomesAFileName(title: String, name: String) {
        #expect(Twofold.fileName(title, extension: "mhtml") == name)
    }

    @Test func aLongTitleFitsTheDisk() {
        #expect(Twofold.fileName(String(repeating: "\u{1F469}\u{200D}\u{1F680}é", count: 300), extension: "mhtml").utf8.count <= 206)
    }

    @Test func aPDFKeepsItsOwnName() {
        #expect(Twofold.documentName(address: "https://a.dk/x/Annual%20Report.PDF?v=2", title: "t") == "Annual Report.pdf")
        #expect(Twofold.documentName(address: "https://a.dk/download?id=3", title: "Invoice 3") == "Invoice 3.pdf")
    }

    @Test func onlyAPDFIsReadAsOne() throws {
        func reply(_ value: String) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: ["result": ["value": value]]), as: UTF8.self)
        }
        let pdf = Data("%PDF-1.7 x".utf8)
        #expect(Twofold.document(fromReply: try reply("data:application/pdf;base64," + pdf.base64EncodedString())) == pdf)
        #expect(Twofold.document(fromReply: try reply("data:text/html;base64," + Data("<html>".utf8).base64EncodedString())) == nil)
        #expect(Twofold.document(fromReply: try reply("nothing")) == nil)
        #expect(Twofold.document(fromReply: nil) == nil)
        #expect((try JSONSerialization.jsonObject(with: Data(Twofold.readDocument.params.utf8)) as? [String: Any])?["awaitPromise"] as? Bool == true)
    }

    /// The capture menu, which a picture's Capture Image… opens too: after Save…, and the capture stays up.
    @Test func capturesCanGoToTwofold() {
        #expect(CaptureMenuLayout.sections(easels: [], twofold: true)[0].map(\.item) == [.library, .copy, .save, .twofold, .message])
        #expect(!CaptureMenuLayout.sections(easels: []).joined().contains { $0.item == .twofold })
        #expect(CaptureMenuLayout.keepsCaptureOpen(.twofold))
    }

    @Test func menusNameTheAppThatShowsTheFile() {
        #expect(FileViewer.finder.showTitle == "Show in Finder")
        #expect(FileViewer.twofold.showTitle == "Show in Twofold")
        #expect(DownloadMenu.title(.showInFinder, kind: .pdf, fileName: "a.pdf", viewer: .twofold) == "Show in Twofold")
        #expect(DownloadMenu.title(.open, kind: .pdf, fileName: "a.pdf", viewer: .twofold) == "Open PDF")
        #expect(MediaLibrary.Action.showInFinder.title(isVideo: false, viewer: .twofold) == "Show in Twofold")
        #expect(MediaLibrary.Action.copy.title(isVideo: true, viewer: .twofold) == "Copy Video")
    }
}

/// The command bar's search for files, which Twofold answers.
struct FileSearchTests {
    @Test(arguments: [("files", true), (" Files ", true), ("Twofold", true), ("file", false), ("files invoice", false), ("", false)])
    func theWholeWordOffersTheScope(query: String, offered: Bool) {
        #expect(FileSearch.isOffered(by: query) == offered)
    }

    @Test func aRequestIsOneLine() throws {
        let line = try #require(FileSearch.request("  invoice \"march\" ", limit: 30))
        #expect(String(decoding: line, as: UTF8.self) == #"{"limit":30,"op":"search","query":"invoice \"march\""}"# + "\n")
        #expect(FileSearch.request("  ", limit: 30) == nil)
        let long = try #require(FileSearch.request(String(repeating: "a", count: 900) + "\nb", limit: 900))
        #expect(long.filter { $0 == 10 }.count == 1)
        let fields = try #require(try JSONSerialization.jsonObject(with: long) as? [String: Any])
        #expect((fields["query"] as? String)?.count == FileSearch.longestQuery && fields["limit"] as? Int == 200)
    }

    @Test func answersAreRead() {
        func read(_ text: String) -> FileSearch.Answer? { FileSearch.answer(Data(text.utf8)) }
        #expect(read(#"{"items":[{"path":"/a/b.pdf","name":"b.pdf","kind":"PDF","folder":"/a","reason":"name"}]}"#)
                == .files([.init(path: "/a/b.pdf", name: "b.pdf")]))
        #expect(read(#"{"items":[]}"#) == .files([]))
        #expect(read(#"{"done":true}"#) == .done)
        #expect(read(#"{"error":"No folder"}"#) == .failed("No folder"))
        #expect(read(#"{"progress":3}"#) == nil)
        #expect(read("not json") == nil)
    }

    /// A row needs a full path, a name to show, and to be there once.
    @Test func oddItemsAreLeftOut() {
        let line = #"{"items":[{"name":"x"},{"path":"b.pdf"},{"path":"/"},{"path":"/a/c.txt","name":""},{"path":"/a/c.txt","name":"c"}]}"#
        #expect(FileSearch.answer(Data(line.utf8)) == .files([.init(path: "/a/c.txt", name: "c.txt")]))
    }

    @Test func foldersReadFromHome() {
        func folder(_ path: String) -> String { FileSearch.File(path: path, name: "x").folder(home: "/Users/me") }
        #expect(folder("/Users/me/a.pdf") == "~")
        #expect(folder("/Users/me/Documents/Tax/a.pdf") == "~/Documents/Tax")
        #expect(folder("/Users/melanie/a.pdf") == "/Users/melanie")
        #expect(folder("/Volumes/Disk/a.pdf") == "/Volumes/Disk")
    }

    /// While the next answer loads only files the text still names stay, so a quick Return can't open another.
    @Test(arguments: [("inv", true), ("INVOICE mar", true), ("uber", true), ("invoice april", false), ("", false)])
    func rowsStayWhileTheyMatch(query: String, stays: Bool) {
        #expect(FileSearch.stays("Invoice Über March.pdf", for: query) == stays)
    }
}

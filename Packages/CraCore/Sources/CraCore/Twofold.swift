import Foundation

/// Twofold, Elena's file explorer (Elena, 25 Dec 2026, not in Arc): what Cra asks of it when it is on the Mac. Without it
/// every one of these places keeps using the Finder.
public enum Twofold {
    public static let bundleID = "com.personal.twofold"
    /// Its row in the Services menu, asked by name: it selects the files in a window that shows their folder already.
    public static let showService = "Show in Twofold"
    /// Copies files into the folder in front in Twofold, or onto its shelf when none fits. In the versions after 1.4.
    public static let saveService = "Save to Twofold"
    /// The command bar's and the File menu's Save Page to Twofold, there only while Twofold has the service.
    public static let savePageAction = "savePageToTwofold"
    /// The program inside the app that answers `FileSearch`.
    public static let searchHelper = "Contents/MacOS/twofold-mcp"

    /// A `twofold://show` link takes no more than this, and does nothing at all when one path is past it.
    public static let mostPaths = 200
    public static let mostPathBytes = 1024
    public static let mostLinkBytes = 60_000

    /// The link that selects `paths` in their folder, for when the service is switched off in System Settings. Nil when
    /// Twofold would refuse it, and then the Finder shows them.
    public static func showLink(_ paths: [String]) -> URL? {
        guard !paths.isEmpty, paths.count <= mostPaths, paths.allSatisfy(takes) else { return nil }
        let link = "twofold://show?" + paths.map { "path=" + encoded($0) }.joined(separator: "&")
        guard link.utf8.count <= mostLinkBytes else { return nil }
        return URL(string: link)
    }

    /// Whether an app's Info.plist lists a service by that name: an older Twofold doesn't have every one.
    public static func offers(_ service: String, info: [String: Any]) -> Bool {
        (info["NSServices"] as? [[String: Any]] ?? []).contains { ($0["NSMenuItem"] as? [String: Any])?["default"] as? String == service }
    }

    /// A page's title as a file's name: no character a path can't hold, not hidden, and short enough for the disk with
    /// Twofold's number after it.
    public static func fileName(_ title: String, extension ext: String) -> String {
        let plain = String(String.UnicodeScalarView(title.unicodeScalars.map {
            $0 == "/" || $0 == ":" ? "-" : CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0) ? " " : $0
        }))
        var name = String(plain.trimmingCharacters(in: .whitespaces).drop { $0 == "." }).trimmingCharacters(in: .whitespaces)
        while name.utf8.count > 200 { name.removeLast() }
        return (name.isEmpty ? L10n.tr("Page") : name) + "." + ext
    }

    /// A PDF's own file name from its address, else its title.
    public static func documentName(address: String, title: String) -> String {
        let last = URL(string: address)?.lastPathComponent ?? ""
        return fileName((last as NSString).pathExtension.lowercased() == "pdf" ? (last as NSString).deletingPathExtension : title, extension: "pdf")
    }

    /// The DevTools request that reads a PDF from its own address, as a data: address.
    public static let readDocument = (method: "Runtime.evaluate",
                                      params: #"{"expression":"(async()=>{const b=await (await fetch(location.href)).blob();return await new Promise((y,n)=>{const r=new FileReader();r.onload=()=>y(r.result);r.onerror=n;r.readAsDataURL(b)})})()","awaitPromise":true,"returnByValue":true}"#)

    /// `readDocument`'s reply as the PDF. Nil for anything else, such as a sign-in page the address answers with now.
    public static func document(fromReply reply: String?) -> Data? {
        guard let reply, let o = try? JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any],
              let value = (o["result"] as? [String: Any])?["value"] as? String, let comma = value.firstIndex(of: ","),
              value[..<comma].hasSuffix(";base64"), let data = Data(base64Encoded: String(value[value.index(after: comma)...])),
              data.starts(with: Data("%PDF".utf8)) else { return nil }
        return data
    }

    private static func takes(_ path: String) -> Bool {
        path.hasPrefix("/") && path.utf8.count <= mostPathBytes && !path.split(separator: "/").contains("..")
    }

    /// Everything but letters, digits and these is escaped, so a name with & or + in it stays one path.
    private static func encoded(_ path: String) -> String {
        let kept = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~/")
        return path.addingPercentEncoding(withAllowedCharacters: kept) ?? path
    }
}

/// The app that shows a file in its folder: the Finder, or Twofold when it is on the Mac.
public enum FileViewer: Equatable, Sendable {
    case finder, twofold

    /// Its row in a file's menu.
    public var showTitle: String {
        switch self {
        case .finder: L10n.tr("Show in Finder")
        case .twofold: L10n.tr("Show in Twofold")
        }
    }
}

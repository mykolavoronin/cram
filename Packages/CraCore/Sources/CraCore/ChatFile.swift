import Foundation

/// A file attached to a chat (not in Arc). The chat keeps where it is, not what it says: it is read again for each question, on
/// the Mac, and its words go along as a page's do.
public struct ChatFile: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let path: String
    public init(id: UUID = UUID(), path: String) { (self.id, self.path) = (id, path) }

    public var name: String { (path as NSString).lastPathComponent }

    public enum Kind: Equatable, Sendable { case text, document, pdf, picture }

    /// How it is read; nil when it can't be. `isText`: macOS says that a file of its type holds text.
    public static func kind(name: String, isText: Bool) -> Kind? {
        switch (name as NSString).pathExtension.lowercased() {
        case "pdf": .pdf
        case "rtf", "doc", "docx": .document
        case "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "gif", "webp", "bmp": .picture
        case "txt", "md", "markdown", "csv", "tsv", "json", "log", "yaml", "yml", "toml", "": isText || !(name as NSString).pathExtension.isEmpty ? .text : nil
        default: isText ? .text : nil
        }
    }

    public static let limit = 10, maximumBytes = 50_000_000
    /// How many pages of a PDF without words in it, a scan, are looked at for some.
    public static let scannedPages = 10
    /// The longest side, in pixels, of a picture a tool looks at; larger ones cost more and show it no more.
    public static let pictureSide = 1568

    /// A file someone wants to attach, as the disk has it. `bytes` nil: it isn't there, or is a folder.
    public struct Candidate: Equatable, Sendable {
        public var path: String
        public var bytes: Int?
        public var isText: Bool
        public init(path: String, bytes: Int?, isText: Bool) { (self.path, self.bytes, self.isText) = (path, bytes, isText) }
    }

    /// `files` with the new ones that can be read, and a sentence on what was left out. One attached already isn't twice.
    public static func attaching(_ new: [Candidate], to files: [ChatFile]) -> (files: [ChatFile], problem: String?) {
        var all = files, problem: String?
        for file in new where !all.contains(where: { $0.path == file.path }) {
            let name = (file.path as NSString).lastPathComponent
            guard let bytes = file.bytes else { problem = problem ?? L10n.tr("“\(name)” couldn’t be opened."); continue }
            guard kind(name: name, isText: file.isText) != nil else { problem = problem ?? L10n.tr("A chat can’t read “\(name)”. It reads text, PDF, Word and pictures."); continue }
            guard bytes <= maximumBytes else { problem = problem ?? L10n.tr("“\(name)” is too large for a chat."); continue }
            guard all.count < limit else { problem = L10n.tr("A chat takes up to \(limit) files."); break }
            all.append(.init(path: file.path))
        }
        return (all, problem)
    }

    /// The chip over the field: the file's name, or how many there are.
    public static func label(_ files: [ChatFile]) -> String? {
        guard let first = files.first else { return nil }
        return files.count == 1 ? first.name : L10n.plural("%lld files", files.count)
    }

    /// What goes to the AI tool for a file: its words, or that it has none, so an answer doesn't make them up.
    public static func page(_ name: String, words: String?) -> MaxChat.Page {
        let text = words?.trimmingCharacters(in: .whitespacesAndNewlines)
        return .init(title: "File: " + name, url: "", text: text == nil ? "[This file couldn't be opened just now.]" : text!.isEmpty ? "[No words were found in this file.]" : text!)
    }
}

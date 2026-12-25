import AppKit
import PDFKit
import UniformTypeIdentifiers
import Vision

/// Reads the files attached to a chat for a question, on this Mac and off the main thread. A picture goes along as it is to a
/// tool that can look at one; to the others it gives the words in it, and so does a PDF that is a scan. Which files are taken is CraCore's ChatFile.
enum ChatFileReader {
    static func candidate(_ url: URL) -> ChatFile.Candidate {
        let url = url.resolvingSymlinksInPath()
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .contentTypeKey])
        return .init(path: url.path, bytes: values?.isRegularFile == true ? values?.fileSize ?? 0 : nil, isText: values?.contentType?.conforms(to: .text) == true)
    }

    typealias Contents = (pages: [MaxChat.Page], pictures: [MaxChat.Picture])

    static func read(_ files: [ChatFile], picturesToo: Bool) async -> Contents {
        guard !files.isEmpty else { return ([], []) }
        let reading = Task.detached(priority: .userInitiated) {
            var all: Contents = ([], [])
            for file in files {
                guard !Task.isCancelled else { return all }
                if picturesToo, let picture = autoreleasepool(invoking: { picture(file) }) { all.pictures.append(picture); continue }
                all.pages.append(ChatFile.page(file.name, words: autoreleasepool { words(file) }))
            }
            return all
        }
        return await withTaskCancellationHandler { await reading.value } onCancel: { reading.cancel() }
    }

    /// A picture file, turned upright and made as small as the tools take it, on white where it is see-through.
    private static func picture(_ file: ChatFile) -> MaxChat.Picture? {
        let found = candidate(URL(fileURLWithPath: file.path))
        guard let bytes = found.bytes, bytes <= ChatFile.maximumBytes, ChatFile.kind(name: file.name, isText: found.isText) == .picture,
              let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: found.path) as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: ChatFile.pictureSide]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let all = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(all)
        context.draw(image, in: all)
        guard let flat = context.makeImage(),
              let data = NSBitmapImageRep(cgImage: flat).representation(using: .jpeg, properties: [.compressionFactor: 0.85]) else { return nil }
        return MaxChat.Picture(name: file.name, data: data)
    }

    private static func words(_ file: ChatFile) -> String? {
        let found = candidate(URL(fileURLWithPath: file.path)), url = URL(fileURLWithPath: found.path)
        guard let bytes = found.bytes, bytes <= ChatFile.maximumBytes else { return nil }
        switch ChatFile.kind(name: file.name, isText: found.isText) {
        case .text:
            guard let data = try? Data(contentsOf: url) else { return nil }
            // More than a question can take is cut there; a file of many megabytes needn't be decoded whole.
            let part = data.prefix(4 * MaxChat.maximumBytes)
            if part.starts(with: [0xFF, 0xFE]) || part.starts(with: [0xFE, 0xFF]) { return String(data: part.prefix(part.count & ~1), encoding: .utf16) }
            return String(decoding: part, as: UTF8.self)
        case .document:
            return (try? NSAttributedString(url: url, options: [:], documentAttributes: nil))?.string
        case .pdf:
            guard let pdf = PDFDocument(url: url), !pdf.isLocked else { return nil }
            if let text = pdf.string, !text.allSatisfy(\.isWhitespace) { return text }
            return (0..<min(pdf.pageCount, ChatFile.scannedPages)).compactMap { n in
                guard !Task.isCancelled, let page = pdf.page(at: n) else { return nil }
                let box = page.bounds(for: .cropBox).size
                return page.thumbnail(of: NSSize(width: box.width * 2, height: box.height * 2), for: .cropBox)
                    .cgImage(forProposedRect: nil, context: nil, hints: nil).map { seen(VNImageRequestHandler(cgImage: $0)) }
            }.joined(separator: "\n\n")
        case .picture: return seen(VNImageRequestHandler(url: url))
        case nil: return nil
        }
    }

    /// The words Vision finds in a picture, line by line.
    private static func seen(_ picture: VNImageRequestHandler) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        try? picture.perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}

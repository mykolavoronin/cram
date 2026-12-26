import CraCore
import Foundation
import Testing

/// Files attached to a chat: which are taken, what is said about the others, and what the AI tool gets.
struct ChatFileTests {
    private func file(_ name: String, bytes: Int? = 10, isText: Bool = false) -> ChatFile.Candidate { .init(path: "/a/" + name, bytes: bytes, isText: isText) }

    @Test func aFileIsReadByItsKind() {
        #expect(ChatFile.kind(name: "a.PDF", isText: false) == .pdf)
        #expect(ChatFile.kind(name: "a.docx", isText: false) == .document && ChatFile.kind(name: "a.doc", isText: false) == .document)
        #expect(ChatFile.kind(name: "a.rtf", isText: true) == .document, "its codes aren't its words")
        #expect(ChatFile.kind(name: "a.heic", isText: false) == .picture)
        #expect(ChatFile.kind(name: "a.swift", isText: true) == .text && ChatFile.kind(name: "a.md", isText: false) == .text)
        #expect(ChatFile.kind(name: "a.zip", isText: false) == nil && ChatFile.kind(name: "Makefile", isText: false) == nil)
    }

    @Test func whatCantBeReadIsLeftOutWithAReason() {
        let (files, problem) = ChatFile.attaching([file("a.pdf"), file("b.zip"), file("c.txt")], to: [])
        #expect(files.map(\.name) == ["a.pdf", "c.txt"])
        #expect(problem?.contains("b.zip") == true)
        #expect(ChatFile.attaching([file("gone.pdf", bytes: nil)], to: []).problem?.contains("gone.pdf") == true)
        #expect(ChatFile.attaching([file("big.pdf", bytes: ChatFile.maximumBytes + 1)], to: []).files.isEmpty)
    }

    @Test func aFileIsAttachedOnceAndNoMoreThanTen() {
        let ten = ChatFile.attaching((0..<10).map { file("\($0).txt") }, to: [])
        #expect(ten.files.count == 10 && ten.problem == nil)
        #expect(ChatFile.attaching([file("3.txt")], to: ten.files) == (ten.files, nil))
        let more = ChatFile.attaching([file("x.txt"), file("y.txt")], to: ten.files)
        #expect(more.files == ten.files && more.problem?.contains("10") == true)
    }

    @Test func theToolHearsWhenAFileHasNoWords() {
        #expect(ChatFile.page("a.png", words: " \n").text.contains("No words"))
        #expect(ChatFile.page("a.png", words: nil).text.contains("couldn't be opened"))
        #expect(ChatFile.page("a.txt", words: " Hi ").text == "Hi")
    }

    /// They stay with the chat, so the next question is about them too; a chat from before has none.
    @Test func aChatKeepsItsFiles() throws {
        var chat = Chat()
        chat.files = [.init(path: "/a/b.pdf")]
        #expect(try JSONDecoder().decode(Chat.self, from: JSONEncoder().encode(chat)).files == chat.files)
        #expect(try JSONDecoder().decode(Chat.self, from: Data(#"{"id":"\#(UUID().uuidString)"}"#.utf8)).files.isEmpty)
        #expect(ChatFile.label([]) == nil && ChatFile.label(chat.files) == "b.pdf")
    }
}

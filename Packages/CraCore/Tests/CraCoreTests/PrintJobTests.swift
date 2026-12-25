import CoreGraphics
import Foundation
import Testing
@testable import CraCore

struct PrintJobTests {
    private let a4 = PrintJob.Paper.all[0]

    @Test(arguments: [("", []), ("  ", []), ("3", [3...3]), ("1-3, 5", [1...3, 5...5]), ("5,1–2", [1...2, 5...5]), ("1-3,2-6", [1...6]),
                      ("1,2;3", [1...3])] as [(String, [ClosedRange<Int>])])
    func pageRangesAreRead(_ text: String, _ ranges: [ClosedRange<Int>]) { #expect(PrintJob.ranges(text) == ranges) }

    @Test(arguments: ["a", "0", "5-2", "1-", "-3", "1,", "1-2-3", "123456", "٣"])
    func otherTextIsNoRange(_ text: String) { #expect(PrintJob.ranges(text) == nil) }

    @Test func thePagesFieldSaysWhatIsWrong() {
        var job = PrintJob(paper: a4)
        #expect(job.pagesProblem(total: 4) == nil)
        job.pages = "2-9"
        #expect(job.pagesProblem(total: 4)?.contains("4") == true)
        #expect(job.pagesProblem(total: nil) == nil, "not before the page's length is known")
        job.pages = "x"
        #expect(job.pagesProblem(total: nil) != nil)
    }

    @Test func thePagesWantedAreTakenFromTheWhole() {
        var job = PrintJob(paper: a4)
        #expect(job.picks(total: 3) == [0, 1, 2])
        job.pages = "2, 4-9"
        #expect(job.picks(total: 5) == [1, 3, 4])
        #expect(job.picks(total: 1).isEmpty)
        job.bothSides = true
        job.copies = 2
        #expect(job.sheets(total: 5) == 4)
    }

    @Test func chromiumIsAskedInInches() throws {
        var job = PrintJob(paper: .matching(CGSize(width: 792, height: 612)))
        #expect(job.paper.id == "Letter")
        job.landscape = true
        job.scale = 75
        job.margins = .none
        let p = try #require(JSONSerialization.jsonObject(with: Data(job.parametersJSON.utf8)) as? [String: Any])
        #expect(p["paperWidth"] as? Double == 8.5 && p["paperHeight"] as? Double == 11)
        #expect(p["landscape"] as? Bool == true && p["scale"] as? Double == 0.75 && p["marginTop"] as? Double == 0)
        #expect(p["pageRanges"] == nil)
        #expect(job.sheet == CGSize(width: 792, height: 612))
        job.headers = true
        #expect(job.parameters["marginTop"] as? Double == 0.4, "headers need room")
    }

    @Test func onlyWhatChangesThePagesAsksAgain() {
        let job = PrintJob(paper: a4)
        var other = job
        other.copies = 3
        other.pages = "1"
        other.bothSides = true
        #expect(other.looksLike(job))
        other.backgrounds = true
        #expect(!other.looksLike(job))
    }

    @Test func aPapersOwnSizeStays() {
        let label = PrintJob.Paper.matching(CGSize(width: 288, height: 432))
        #expect(label.id.isEmpty && label.size == CGSize(width: 288, height: 432))
        #expect(PrintJob.Paper.matching(.zero).id == "A4")
        #expect(PrintJob.Paper.matching(CGSize(width: 595.28, height: 841.89)).id == "A4")
    }

    @Test func thePDFIsReadFromTheAnswer() {
        #expect(PrintJob.pdf(fromReply: #"{"data":"JVBERg=="}"#) == Data("%PDF".utf8))
        #expect(PrintJob.pdf(fromReply: #"{"data":""}"#) == nil && PrintJob.pdf(fromReply: nil) == nil && PrintJob.pdf(fromReply: "no") == nil)
    }

    @Test func theFileIsNamedAfterThePage() {
        #expect(PrintJob.fileName(title: "A/B: C") == "A-B- C.pdf")
        #expect(PrintJob.fileName(title: " ").hasSuffix(".pdf"))
    }

    @Test func theWindowFitsWhatItHangsOn() {
        #expect(PrintLook.size(over: CGSize(width: 1600, height: 1000)) == CGSize(width: 920, height: 680))
        #expect(PrintLook.size(over: CGSize(width: 800, height: 600)) == CGSize(width: 720, height: 500))
    }
}

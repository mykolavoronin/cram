import CraCore
import Testing

struct UpdateSourceTests {
    @Test func theDownloadPageIsCrams() {
        #expect(UpdateSource.latestRelease == "https://github.com/mykolavoronin/cram/releases/latest")
    }

    @Test func onlyCrasOwnReleasesReportToCra() {
        #expect(UpdateSource.isCraFeed("https://github.com/crabrowser/cra/releases/latest/download/appcast.xml"))
        #expect(UpdateSource.isCraFeed("https://github.com/crabrowser/cra/releases/latest/download/appcast-intel.xml"))
        #expect(!UpdateSource.isCraFeed("https://github.com/mykolavoronin/cram/releases/latest/download/appcast.xml"))
        #expect(!UpdateSource.isCraFeed("https://github.com/crabrowser/cram/releases/latest/download/appcast.xml"))
        #expect(!UpdateSource.isCraFeed(nil), "a dev build has no feed")
    }
}

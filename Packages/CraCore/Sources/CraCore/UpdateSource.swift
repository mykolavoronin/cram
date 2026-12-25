import Foundation

/// Where this app's releases are published (docs/cram-releases.md). The feed and the signing key come from
/// scripts/release-config.sh at build time; Tests/test_release_config.py checks both name the same repository.
public enum UpdateSource {
    public static let repository = "mykolavoronin/cram"

    public static var latestRelease: String { "https://github.com/\(repository)/releases/latest" }

    /// Usage reports, crash reports and check-ins go to Cra's developers, so only a build that updates from Cra's own
    /// releases may send them: a Cram release has a feed too, and its numbers and crashes aren't Cra's.
    public static func isCraFeed(_ feed: String?) -> Bool {
        feed?.hasPrefix("https://github.com/crabrowser/cra/") ?? false
    }
}

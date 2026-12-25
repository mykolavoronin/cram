# Cram's own releases

Cram is a fork of [crabrowser/cra](https://github.com/crabrowser/cra). [release.md](release.md) describes how a release
is built; this page holds what differs. The settings are in `scripts/release-config.sh`.

| | Cram | Cra |
|---|---|---|
| Releases and update feeds | `mykolavoronin/cram` | `crabrowser/cra` |
| Update signing key | keychain account `cram` | keychain account `cra` |
| Stable channel | `scripts/cram-stable-version` (until it exists, every release is Stable too) | `scripts/stable-version` |
| Engine | Cra's prebuilt one (`scripts/fetch-engine.sh`) | the same |

`scripts/build.sh` puts the feed and the key in a release build (`scripts/stamp-update-feed.py`). `Info.plist` keeps Cra's
values, so a merge from Cra doesn't conflict there. A release stops when it would carry Cra's feed or key, or when the
key that signs it isn't the one the app trusts (`scripts/check-update-key.sh`). `Tests/test_release_config.py` checks that
no script that ships an update names Cra's releases again after a merge.

A Cram release never sends usage reports, crash reports or check-ins to Cra's developers (`UpdateSource.isCraFeed`).

## The update key

The private key was made on 25 Dec 2026 and is in the login keychain of Elena's Mac:
`vendor/sparkle/bin/generate_keys --account cram -p` prints the public half. Keep a backup
(`generate_keys --account cram -x <file>`): without the key, installed copies can't be updated again. For releases built
on GitHub it is also the repository secret `SPARKLE_PRIVATE_KEY`. Never commit it.

## Cutting a release

On GitHub, with Actions on and `SPARKLE_PRIVATE_KEY` set: push a version tag to `mykolavoronin/cram`, and
`.github/workflows/release.yml` builds both CPUs and publishes them.

```sh
git tag v1.1.0 && git push origin v1.1.0
```

On a Mac: `CRA_VERSION=1.1.0 scripts/release.sh`, then publish everything in `build/dist` as the GitHub release `v1.1.0`.

The first Cram has to be installed by hand, since an installed Cra follows Cra's own releases. It replaces `Cra.app` and
keeps its data folder:

```sh
curl -fsSL https://raw.githubusercontent.com/mykolavoronin/cram/main/scripts/install.sh | bash
```

Cram gets Chrome's security fixes only when a release carries a newer engine: merge Cra's `main`, which brings the new
engine pin, then cut a release.

## Signing with Apple

Without a Developer ID certificate the build is ad-hoc signed. Updates work, because Sparkle checks the update key.
iCloud sync and passkeys kept on the Mac don't, and macOS can ask for permissions again after an update.

With a paid Apple Developer account, follow release.md's one-time setup, with an App ID and iCloud container of your own:
`dk.kildahl.cra` and `iCloud.dk.kildahl.cra` belong to Cra's team. Before the first signed release, `CFBundleIdentifier`
(`CRA_BUNDLE_ID`), `CloudSync.containerID`, `scripts/check-entitlements.sh` and the iPhone project's team and identifiers
have to name them too.

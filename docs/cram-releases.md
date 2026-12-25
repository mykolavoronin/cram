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

## Name and identity

Cram is its own app. An installed Cra keeps running beside it, and neither touches the other.

| | Cram | Cra |
|---|---|---|
| App and executable | `Cram.app`, `Cram` | `Cra.app`, `Cra` |
| Bundle ID | `io.github.mykolavoronin.cram` | `dk.kildahl.cra` |
| Data | `~/Library/Application Support/Cram` | `~/Library/Application Support/Cra` |
| Sync folder | `Cram` in the folder picked | `Cra` |
| Link scheme | `cram://` | `cra://`, `cra-boost://`, `cra-easel://` |
| Shell command and agent entry | `cram` | `cra` |
| Release files | `Cram.dmg`, `Cram.zip`, `Cram-Intel.*` | `Cra.dmg`, … |

Cram starts fresh: it takes no settings, tabs or logins over from Cra (Elena, 25 Dec 2026).

The sources, the translations and the build folder keep Cra's name, so a merge from Cra stays easy:

- `scripts/stamp-identity.py` gives every build Cram's name and identity: the app's and the helpers' `Info.plist`, the
  permission prompts, and the text inside the engine. `build/Cra.app` is therefore already Cram; `scripts/package.sh` and
  `scripts/zip-app.sh` put it in the DMG and the zip as `Cram.app`.
- `ProductName` (CraCore) puts the name in place of the word "Cra" in every text that goes through `L10n`. Text outside
  `L10n` that a person sees uses `ProductName.current` or `ProductName.apply`. Texts about Cra itself (its Discord, its
  sponsors, its help) keep its name: `ProductName.aboutCra`.
- What no person sees stays Cra's: the `cra://debug` commands of the tests, `CRA_…` variables, log lines, the engine's
  `Cra Framework` and `Cra Helper` executables, and the development app `CraDev`. The iPhone app isn't renamed yet.
- A scenario expects "Cram" where it reads text of the app, and "Cra" at the start of a log line.

The engine names its keychain entry "Cra Safe Storage" in its binary. An ad-hoc signed build doesn't use the keychain for
it (`SafeStorage`), so today the two apps share nothing there. It also means that Cram's saved passwords and cookies are
encrypted with Chromium's public stand-in key: another program under the same account could read them. Before the first build signed by Apple, that name needs an engine of our own.

A Cram release never sends usage reports, crash reports or check-ins to Cra's developers (`UpdateSource.isCraFeed`).

## The update key

The private key was made on 25 Dec 2026 and is in the login keychain of Elena's Mac:
`vendor/sparkle/bin/generate_keys --account cram -p` prints the public half. Keep a backup
(`generate_keys --account cram -x <file>`): without the key, installed copies can't be updated again. For releases built
on GitHub it is also the repository secret `SPARKLE_PRIVATE_KEY`. Never commit it.

## The version history

`CHANGELOG.md` is the one place for release notes: the GitHub release page is written from it
(`scripts/changelog.py release <version>`). It starts with Cram's first release; Cra's versions aren't in it. A tag
without an entry stops the Release workflow.

The app carries the file and shows it in its own window (`WhatsNewWindow`, read by CraCore's `VersionHistory`): from
Help ▸ Release Notes, ⌘T, the "Cram updated!" card and the new tab page's line. It opens by itself once after an update
whose entry has a New section; everything since the version that ran before is open, the rest are rows. An update that
only mends things shows the card alone. The update window lists the offered version's notes from its GitHub release.
The picture at its top (`resources/whats-new`) is a still of the first launch's waves of light, by day and by night.

Write the entry before the tag, for people who use the app and not for developers:

- `## 1.0.0 (2026-12-25)`, newest first, then one line that sums the version up.
- Sections `### New`, `### Better`, `### Fixed` and `### Good to know`, as needed. Each item is one line that starts
  with `- `. What someone can do now, in a sentence or two; no pull requests, file names or code.
- In New, a bold name comes first, and an SF Symbol name for the app in a comment last: `<!-- note.text -->`. macOS 14 must have it.
- Never put a `**bold**` line of its own in the notes or in `.github/release-notes-unsigned.md`: the update window of older
  versions reads it as a change (`UpdateChangelog`).

## Cutting a release

On GitHub, with Actions on and `SPARKLE_PRIVATE_KEY` set: push a version tag to `mykolavoronin/cram`, and
`.github/workflows/release.yml` builds both CPUs and publishes them.

```sh
git tag v1.0.0 && git push origin v1.0.0
```

On a Mac: `CRA_VERSION=1.0.0 scripts/release.sh`, then publish everything in `build/dist` as the GitHub release `v1.0.0`.

The first Cram has to be installed by hand; it updates itself from then on. It goes beside an installed Cra:

```sh
curl -fsSL https://raw.githubusercontent.com/mykolavoronin/cram/main/scripts/install.sh | bash
```

Cram gets Chrome's security fixes only when a release carries a newer engine: merge Cra's `main`, which brings the new
engine pin, then cut a release.

## Signing with Apple

Without a Developer ID certificate the build is ad-hoc signed. Updates work, because Sparkle checks the update key.
iCloud sync and passkeys kept on the Mac don't, and macOS can ask for permissions again after an update.

With a paid Apple Developer account, follow release.md's one-time setup, with an App ID and iCloud container of your own:
`dk.kildahl.cra` and `iCloud.dk.kildahl.cra` belong to Cra's team. Before the first signed release, `CloudSync.containerID`, `scripts/check-entitlements.sh` and the iPhone project's team and identifiers
have to name them too.

<p align="center">
  <img src="brand/cra-segments-icon.svg" alt="Cram logo" width="128" height="128">
</p>

<h1 align="center">Cram</h1>

<p align="center">
  A native macOS browser with a sidebar instead of a tab strip.<br>
  A personal version of <a href="https://github.com/crabrowser/cra">Cra</a>, the free and open-source browser built to replace Arc.
</p>

<p align="center">
  <a href="https://github.com/mykolavoronin/cram/releases/latest/download/Cram.dmg"><b>Download for macOS</b></a> ·
  <a href="https://github.com/mykolavoronin/cram/releases/latest/download/Cram-Intel.dmg">Intel Mac</a> ·
  <a href="https://github.com/mykolavoronin/cram/releases">Releases</a>
</p>

Cram is made from [Cra](https://github.com/crabrowser/cra) by Victor Kildahl and its contributors, who wrote most of what
is described here. It is a separate app with its own name, data folder and updates, and runs beside an installed Cra. It isn't
affiliated with Cra: please don't report Cram's problems there. The original is at
[crabrowser.app](https://crabrowser.app), and so are its help, its Discord and its iPhone app.
[docs/cram-releases.md](docs/cram-releases.md) says what differs.

Arc ends on 22 December 2026. Cram keeps the parts of it worth keeping: spaces, pinned tabs
that remember where they started, favorites, a command bar that searches everything,
Today tabs that archive themselves, split view, Little Windows and Arc's keyboard
shortcuts. Import your Arc sidebar in one go and carry on where you left off.

The app is Swift (AppKit and SwiftUI) and the engine is Chrome's own framework, with Cra's
layer built in, so sites and Chrome extensions work as they do in Chrome.

## Install

In Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/mykolavoronin/cram/main/scripts/install.sh | bash
```

Or open [Cram.dmg](https://github.com/mykolavoronin/cram/releases/latest/download/Cram.dmg)
([Intel](https://github.com/mykolavoronin/cram/releases/latest/download/Cram-Intel.dmg)) and drag Cram to Applications. Cram
isn't notarized by Apple, so macOS blocks a copy downloaded in a browser the first time: allow it under
System Settings ▸ Privacy & Security. It keeps itself up to date from this repository.

## Coming from Arc

| Arc feature | Cram |
|---|:---:|
| Spaces | ✅ |
| Pinned tabs | ✅ |
| Today tabs and auto-archive | ✅ |
| Favorites | ✅ |
| Folders | ✅ |
| Command bar | ✅ |
| Little Arc | ✅ |
| Split View | ✅ |
| Picture in Picture | ✅ |
| Developer Mode | ✅ |
| Library | ✅ Media, Downloads, Easels, Spaces, Boosts and Archive; screenshots you take show up by themselves in the Library button's downloads list, ready to drag onto a page |
| Air Traffic Control | ✅ |
| Live folders | ✅ |
| Profiles | ✅ |
| iCloud Passwords and passkeys | ✅ The iCloud Passwords extension fills your saved passwords, and passkeys from iCloud Keychain, 1Password or another passkey app sign you in with Touch ID |
| Apple Passwords without the extension | ✅ A key in sign-in fields opens the Mac’s own Passwords panel, also without Apple’s entitlement. New logins aren’t saved there: macOS gives browsers no way to. A build with the entitlement offers Apple’s iCloud Passwords extension there instead |
| Private windows | ✅ |
| Arc's keyboard shortcuts | ✅ |
| Import from Arc | ✅ |
| Easels | ✅ |
| Boosts | ✅ |
| Peek | ✅ |
| Netflix, Disney+, Spotify and other DRM streaming | ✅ In Safari's engine with Apple's FairPlay; Disney+ and Prime Video [confirmed playing signed in](docs/protected-media.md#confirmed-playing). Not only a fixed list: [any site whose Widevine fails](docs/protected-media.md#widevine-that-fails) moves to Safari's engine by itself, signed in |
| Notes | Left out: Arc itself no longer makes new Notes |
| Arc Max | Ask on Page, Instant Links, Tidy Tabs, Tidy Tab Titles, Tidy Downloads, Notify Me and 5-Second Previews, on the Mac's Apple Intelligence; only Instant Links' search queries leave the Mac, to the search engine. Settings ▸ Max ▸ "Runs on" can give them to Claude Code, Codex or Gemini CLI instead, which send what they work with to their provider |
| Autopilot, schedules, saved prompts (after Dia) | On those tools, off by default: does a task in the tab, now or on a schedule, and asks before it sends, buys, posts or deletes ([docs/autopilot.md](docs/autopilot.md)) |

The [roadmap](https://crabrowser.app/roadmap) lists what's next.

## Import

On first launch, or later from Cram ▸ Import from Arc or Dia…, Cram brings over:

- **Arc:** spaces, pinned tabs, folders, favorites and the archive, plus passwords and
  sign-ins.
- **Yab and Ardia:** spaces, pinned tabs, folders and favorites, plus sign-ins and
  extensions, and Ardia's passwords. A space with sign-ins of its own lands on a Cram profile.
- **Phi:** spaces, pinned tabs, folders and favorites, plus passwords, sign-ins and
  extensions. A space on another Phi profile lands on a Cram profile.
- **Crest:** spaces, favorites, pinned tabs, folders, open tabs and archived tabs, plus
  passwords, sign-ins and extensions. Each space after the first lands on a Cram profile, as
  each Crest space has sign-ins of its own.
- **Dia, Chrome, Brave, Edge, Opera, Vivaldi, Chromium, Helium:** tabs, bookmarks, history,
  passwords, sign-ins and extensions.
- **Zen and Firefox:** open tabs, bookmarks and history, and Zen's spaces, Essentials and
  pinned tabs.
- **Safari:** whatever Safari exports itself (File ▸ Export Browsing Data): bookmarks,
  history and passwords.

Spaces with the same name merge, tabs that are already there are skipped, and every
step can be skipped.

## Keyboard

Cram uses Arc's defaults, and every one can be changed in Settings ▸ Shortcuts. The ones
you'll use most:

| Shortcut | Action |
|---|---|
| <kbd>⌘</kbd> <kbd>T</kbd> | New tab (command bar) |
| <kbd>⌘</kbd> <kbd>L</kbd> | Edit the URL |
| <kbd>⌘</kbd> <kbd>W</kbd> | Close tab |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>T</kbd> | Restore closed tab |
| <kbd>⌘</kbd> <kbd>D</kbd> | Pin or unpin tab |
| <kbd>⌘</kbd> <kbd>S</kbd> | Show or hide the sidebar |
| <kbd>⌃</kbd> <kbd>1</kbd>…<kbd>9</kbd> | Go to space |
| <kbd>⌘</kbd> <kbd>1</kbd>…<kbd>9</kbd> | Go to tab |
| <kbd>⌃</kbd> <kbd>Tab</kbd> | Switch to recent tab |
| <kbd>⌃</kbd> <kbd>⇧</kbd> <kbd>=</kbd> | Split view |
| <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>N</kbd> | New Little Window |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>N</kbd> | New incognito window |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>C</kbd> | Copy URL |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>K</kbd> | Clear Today |
| <kbd>⌘</kbd> <kbd>Y</kbd> | History and archive |
| <kbd>⌃</kbd> <kbd>D</kbd> | Developer Mode |
| <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>I</kbd> | DevTools |

To jump to a specific pin or favorite from any space, go to **Settings ▸ Shortcuts ▸
Pinned Tabs & Favorites**, click the tab's keys and press a combination
with ⌘ or ⌃. Text fields keep ⌃ and ⌃⇧ for editing. To jump while typing, use ⌃⌥ or a
shortcut with ⌘. The shortcut follows the tab when you rename it or move it to another space.
Unpinning the tab pauses its shortcut. You can remove it under **Unavailable Tabs**.

Pages get the first chance at shortcuts Cram doesn't reserve, like in Chrome, so ⌘F in
Google Docs works. The [full list](https://crabrowser.app/shortcuts) is on the site.

## How Cra is built and tested

Cra is open source and built in the open, with contributors sending everything from small fixes to whole
features. One rule keeps that pace from breaking things.

- **Every bug fix ships with a test that fails without it.** Once a fix is released, its test is locked in
  [Tests/promises/](Tests/promises/), and no release goes out while one of them fails.
- **Unit and UI tests and end-to-end scenarios**, each scenario driving the real app, run on every change.
- **Before each release**, the release gate tries everything a page can ask the browser for, like uploads, print,
  dialogs, permission prompts and choosers. See [docs/web-features.md](docs/web-features.md).
- **Crash reports are opt-in** and go straight into the fix queue. Each fix is locked under a crash ID, like an issue.

The rules are in [docs/testing.md](docs/testing.md).

## Privacy and security

Cram has no account and sends no usage stats, crash reports or check-ins to anyone. Spaces, tabs and the archive are plain JSON in
`~/Library/Application Support/Cram`. A built-in blocker stops
requests to more than 22,000 ad and tracker domains.

Pages run in Chromium's sandbox with site isolation. Cram's builds aren't signed by Apple yet, so their saved passwords and
cookies aren't protected by a secret in your Keychain, as Cra's are: another program running under your account could read
them. A password manager, such as Apple Passwords, keeps passwords out of Cram's reach. Chrome's security fixes reach Cram when a release carries a newer engine.

## Support Cra

Cra is free and open source and has no investors or ads. If Cram earns a place on your Mac,
sponsoring Cra pays for the Chromium updates, the Apple signing and the time it takes to
keep a browser going. It unlocks nothing in the app, and every feature stays free for
everyone.

<p align="center">
  <a href="https://github.com/sponsors/VictorKildahl"><img alt="Sponsor on GitHub" src="docs/assets/sponsor.png" width="272" height="60"></a>
</p>

<p align="center"><a href="https://crabrowser.app/support">Where the money goes</a></p>

### iPhone

Cra for iPhone, the open-source take on Arc Search, is free on the
[App Store](https://apps.apple.com/app/id6834101298) for iPhone and iPad
([crabrowser.app/iphone](https://crabrowser.app/iphone)). New builds reach the
[TestFlight beta](https://testflight.apple.com/join/e7SdnNEr) first. It needs iOS 17; Browse for Me
and Summarize run on the iPhone's own Apple Intelligence. Its code is in [`iOS/`](iOS) and its
status in [docs/ios-parity.md](docs/ios-parity.md).

## Build from source

    scripts/build.sh          # fetches the engine on first run, builds build/Cra.app
    scripts/run.sh            # build if needed, then open
    scripts/dev.sh            # dev loop: debug CraDev.app, rebuilds + relaunches on save

Needs Xcode 16+. The engine is Chrome's own framework with Cra's layer built into it
([docs/chromium-engine.md](docs/chromium-engine.md)); the build downloads a published copy, and
`scripts/build-chromium.sh` builds it from Chrome's source. The iPhone app builds with
`scripts/ios.sh build` (Xcode 26 with the iOS platform, no Chromium). [CONTRIBUTING.md](CONTRIBUTING.md)
covers sending a change, and [docs/development.md](docs/development.md) covers the code
layout, scripting hooks and test instances.

## Licence

MIT, see [LICENSE](LICENSE). Arc is a trademark of The Browser Company. Cra and Cram are
independent projects and are not affiliated with it.

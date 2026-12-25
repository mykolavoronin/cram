# Design system

Cra draws every screen from one vocabulary: the same role gets the same corner, ink, duration,
shadow and type size wherever it appears. A hover fill on a glyph button looks and fades the same
in the toolbar, the find bar and a popover. Corners nested in other corners stay concentric.
Nothing that moves ignores Reduce Motion.

The values are not a scale Cra picked. Arc is the spec ([reviewing.md](reviewing.md) §2), and Arc's
values are a family measured from Arc: a tab ✕'s 0.1 s fade, a row hover's 4.5 % black. Cram's corners,
spacing and shadows are Dia's since 25 Dec 2026 (below). So each token is one role's value, written down once. Most are measured; some
(the shadows, the text inks, the toolbar's glyph button corner) have no measurement recorded, and both
the code and the gallery say so. Measure Arc before moving other views onto one of those.

## See it

Type `cra://design` in the command bar (or `open cra://design`). The gallery opens in its own window:
- **The tokens:** every corner, ink, duration, shadow and type size by its role, on Arc's light and dark
  dialog grounds side by side, with its value and the Arc it was measured on, or "not measured".
- **The shared components:** dialog buttons and a Settings card.
- **As drawn today:** the roles the audit found drawn differently, beside each other.

It draws from the tokens and components themselves (`UI/Design/DesignGalleryWindow.swift`, the lists in CraCore's
`DesignGallery`), so it can't drift from the app. `design-gallery.scenario` checks that it opens and shows every
section.

## Cram's shared values (25 Dec 2026)

Elena: "ensure that everything looks good and consistent and really polished", with Dia and Arc as the references. One
family for every surface, new or old. Shapes, spacing and shadows are Dia's, measured on Elena's screenshots at 2x; inks,
hover and press timings are Arc's. Read the token; don't copy the number.

| Role | Value | Token |
|---|---|---|
| The window | 16 pt corner | `Design.Radius.window` |
| Menu, popover, dialog | 14 | `.menu`, `.popover`, `.dialog` |
| Card with a tail (the tab card) | 18 | `.tailCard` |
| A box to type into: the ⌘T bar, the chat's field, the home page's | 20 | `.field` |
| Page card, pane | 13, 5 pt in from the window | `.pageCard`, `SidebarLook.dia.pageMargin` |
| Tab row, group row, favorite, menu row | 10 | `.tile`, `.menuRow`, `CraMetrics.tabFillCorner` |
| Dialog button | 8 | `.dialogButton` |
| Sidebar | fills 6 in, icon 9 further, title 8 after it; tiles 41 tall, 7 apart; a row every 41 | `SidebarLook.dia` |
| Shadow of what is open, and of the page card | black 13.5 %, σ 2, 1 pt down | `TabLook.card` |
| Shadow of a menu, popover, dialog, the find bar | black 14 %, σ 6, 2 pt down, and a 0.5 pt line of black 24 % on a light ground | `Design.Shadow.popover`, `.popoverLine` |
| Shadow of a hover card | black 18 %, σ 8, 3 pt down | `Design.Shadow.hoverCard` |
| The window's shadow, light | macOS' and a tighter one under it | `DrawnShadowLook.dia` |
| Text | 14 a row, 13 body and menus, 12 tooltips, 11 captions, 17.5 a dialog's title | `Design.TypeSize` |
| Motion, many times a day | hover 0.15 s, rows 0.15 s, no bounce | `Design.Motion.hover`, `.quick` |
| Motion, now and then | up to 0.5 s | `Design.Motion.settle` |
| Motion, rare | the original animation | `Design.Motion.lively` |

Nothing gets a border and a strong shadow both, one accent colour is enough, and Reduce Motion leaves only fades.

## Where it lives

- **`Packages/CraCore/Sources/CraCore/Design/Design.swift`** holds `Design.Radius`, `Design.Ink`,
  `Design.Motion`, `Design.Shadow` and `Design.TypeSize`. Where a surface's measured enum already holds a
  value (`SidebarHoverTiming`, `ToolbarColor`, `LinkSummaryCardLayout`, `CardShadow`…), the token reads it from
  there, so one measurement moves both.
- **A surface Arc draws differently keeps its own enum** in CraCore (`…Tones`, `…Metrics`), with the
  measurement beside the number. It is part of the vocabulary too: what matters is that a view never
  writes the number itself.
- **`DesignTests`** pins the tokens to the measured enums and to Arc's values. It also checks
  concentric corners, text inks stepping down, shadows rising with elevation, and Reduce Motion
  stilling movement.

## The rules (`scripts/lint.py`)

| Rule | Fails on |
|---|---|
| `design-raw-radius` | a corner radius written as a number in a view under `Sources/Cra/UI` |
| `design-raw-duration` | an animation duration written as a number |
| `design-raw-font-size` | a font size written as a number |
| `design-raw-ink` | a grey ink or fill written as an opacity (`.primary.opacity(0.08)`, `withAlphaComponent(0.1)`, `NSColor(white:alpha:)`) |
| `design-circular-corner` | `NSBezierPath(roundedRect:)`, `CGPath(roundedRect:)`, or a layer's `cornerRadius` with no `cornerCurve` (circles and capsules, `… / 2`, are fine). SwiftUI's `RoundedRectangle` is continuous by default |
| `reduce-motion-direct-read` | macOS's Reduce Motion read from `NSWorkspace` or SwiftUI's `accessibilityReduceMotion`, which miss `cra://debug?reduceMotion` and `CRA_TEST_REDUCE`; use `ReduceMotion.isOn` |

The miniature drawings in `UI/Settings/Pictures` are drawn to scale and exempt. Code older than the
rules is grandfathered in `Tests/lint-baseline.txt`, per file. A file that gains a finding fails; a
file that loses one prompts `scripts/lint.py --update-baseline`. The baseline only comes down.

## Adding a value

1. **Is it a role the vocabulary has?** Use the token: `Design.Radius.popover`,
   `Design.Ink.glyphHover(light:)`, `Design.Motion.hover`.
2. **Is it measured from Arc and specific to one surface?** Put it in that surface's CraCore enum,
   with the measurement (Arc version, scale, how), and read it from there.
3. **Is it a new shared role?** Add it to `Design`, with its source, and a line in `DesignTests`.
4. **Nested shape?** `Design.Radius.concentric(outer:inset:)`, unless Arc measured otherwise (Dia's
   menu rows are 10 in a 14 menu at a 6 inset); then write the measurement down.
5. **Something that moves?** `Design.Motion.moving(_:reduceMotion: ReduceMotion.isOn)`. A fade of
   colour or opacity alone may keep its duration. Without a timing measured on Arc, it takes one of the shared
   springs: `quick` for hover and press, `settle` for what takes its place (the sidebar, a dropped row), `lively` for
   what appears or lands (a tab just opened). What is laid out frame by frame, or can be turned around on the way, uses
   `Design.Spring`'s `value(at:velocity:)`, as `SidebarTravel` does.

## Chromium's own pages

`ChromiumPageLook` (CraCore) gives what Chromium draws as a web page Cram's paper, corners, type and the space's colour:
chrome://settings, extensions, history, downloads, bookmarks, passwords and flags, the "can't be reached" pages and the
connection warnings. `PageStyle` puts it on built-in pages; `FilterPageScripts` runs the error pages' at document start.
Its values are the tokens above, so they follow them. Two differ on purpose: secondary text is 64 % ink, not 50 %,
because these pages explain things in it, and the space's colour is darkened or lightened until it reads at 4.5:1.

Rules: words, warning icons, buttons and their order stay Chromium's. Safe Browsing's red page is left alone. The
scripts check the document's own scheme, so no site gets the look. Scenario `chromium-pages-look`.

## Printing, alerts and what stays macOS's

Elena, 25 Dec 2026: one look for everything, printing and notifications included.

- **⌘P** opens Cram's print window (`PrintWindow`, decisions in CraCore `PrintJob`): Chromium's own PDF of the page as the
  preview, and the same PDF to the printer. macOS's print window is still there for a PDF in a tab, for a page on Safari's
  engine and behind More Options…. Scenario `print-window`. A page's own Print button (`window.print()`) still opens
  Chromium's print preview.
- **Questions and small forms** are `AppDialog` or a `DialogPanel` card with `.environment(\.dialogPalette, .app)`, light in
  Light and dark in Dark. No `NSAlert` in new code; one that is left (`WebKitBrowser`, the engine's page alerts) stays: a page's alert looks the same in both engines.
- **Notification banners stay macOS's.** Only macOS's reach Notification Center and the lock screen and keep quiet in Focus,
  and an app can't know that Focus is on. Cram's own cards are for what happens while Cram is in front.
- **Also macOS's on purpose:** the open and save panels (they see folders Cram may not), the share list, the certificate
  sheet, the screen sharing picker (macOS vouches for what is shared), the verification code sheet (Messages fills it), the
  colour picker, and right-click and dropdown menus.

Chromium itself is not changed for looks (Elena, 25 Dec 2026): Cram stays on the ready-made engine, so security updates
arrive without a build or patches of its own. What Chromium draws outside a page (the lists of saved addresses, cards and
passwords, the USB, HID, serial and Bluetooth choosers, Cast, "Sign in with", payment, passkeys, the HTTP sign-in, "Page
Unresponsive") takes the space's colour through Chromium's own colour preference (`ChromiumTheme`), and keeps its shape.
Out of reach that way, and left as Chromium's: the print preview behind a page's own Print button, the PDF viewer, the date
and time pickers.

## Known inconsistencies (audit, 21 Dec 2026)

Same role, different values, and no Arc measurement behind the difference. Each fix changes what is
on screen, so it needs before and after pictures. Bugs come first.

**Bugs**

1. *Fixed 22 Dec 2026:* the Peek bar's hover was always white, so on a light page it couldn't be seen
   (`peek-bar-hover.scenario`).
2. *Fixed 22 Dec 2026* for toasts, Peek, the link summary card and the update banners, which moved with
   Reduce Motion on (`reduce-motion-overlays.scenario`, `test-shiny-toast.sh`, `test-link-summary-panel.sh`).
   *Fixed 25 Dec 2026* for the Peek badge, the Easel tiles, and list row insert, remove and reorder
   (`SidebarListMotionTests`, `easel-tile-reduce-motion.scenario`). The lift and press of the round buttons beside a Peek stay on purpose: Arc's run
   under Reduce Motion too (#385).
3. **Two views read Reduce Motion directly**, so scenarios can't switch it: `AskOnPageCard` and `MemberCardView`
   (see `reduce-motion-direct-read` in the baseline). The others moved to `ReduceMotion.isOn` on 25 Dec 2026.

**Corners**

4. **The Library's item card is 12** (`LibraryItemCell`), measured on Arc 1.177, but `DownloadsTrayRow.corner`
   says it is 10.
5. *Fixed 25 Dec 2026:* the Agents card (12), the MCP agent tiles (10) and the selected row in Shortcuts (8) and
   Profiles (6) are Arc's 5.5 Settings card.
6. **Circular corners beside continuous ones:**
   - *Fixed 25 Dec 2026* (`ContinuousCorners.swift`) for the Arc menus drawn with `NSBezierPath` (back/forward,
     + menu, … menu), `NSImage.roundedMask` and the folder preview's shade, rims and shadow.
   - The pinned/Today highlight and the space header in the sidebar.
7. *Fixed 25 Dec 2026:* AppDialog's text field was 6; it is 5.5 (Arc), as in Edit Pinned URL.
8. **The toolbar's glyph buttons are 7** with no measurement recorded. The sidebar's header and dock are 6,
   measured on Arc 1.177, so those are right; measure the toolbar's.

**Inks and fills**

9. *Fixed 25 Dec 2026:* the URL-field pin hover reads `SidebarTones.pillHover`.
10. **Light glyph hover on bars:** 0.05 measured in the toolbar; the find bar and the Little Arc strip use 0.06,
    not measured. The extension side panel (0.08) took the toolbar's on 25 Dec 2026.
11. **Library rows use three text-ink pairs** (0.82 / 0.55, 0.82 / 0.5, 0.85 / 0.5).
12. **Folder preview vs favorite preview card** (dark): row hover 0.078 vs 0.07, title 0.83 vs 0.9.
13. **Library grid tiles:** a Media tile hovers to 0.13 and scale 1.05 (Arc 1.177); an Easel tile to 0.08 and 1.06
    (Arc 1.173.1). Both are measured, so they stay different.
    *Tabs, 25 Dec 2026 (Elena):* the open row casts the open favorite's soft shadow (`SidebarRowShadow`), the page card
    Dia's (`TabLook.card`), and a light space lightens under the pointer (`TabLook.rowHover`) instead of darkening.
14. **Shadows:** six variants for a popover's elevation; three near-copies for hover cards.
15. **Destructive red** comes from six sources; `DialogPalette.destructiveFill` should be the one.
16. **Disabled ink** at ×0.4, ×0.45, ×0.55 and 0.5.

**Motion and type**

17. **Hover fades outside the sidebar** ran at 0.10, 0.12 and 0.20 with no measurement; the measured control
    hover is 0.15. *Fixed 25 Dec 2026* for dialog buttons, the Space style and Boost editors, Settings' pages and
    search rows, the agent tiles, the media preview and the translate popover. The rest are in the gallery's "As drawn today".
18. **Toast text in three sizes** (14 semibold, 14.5 regular, 11.5 medium) and **button labels in five
    styles**; fractional sizes without a measurement (13.5, 14.5, 12.5, 11.5).
19. *Fixed 25 Dec 2026:* the group and live-folder ✕ were 26 pt with no hover fade; they are a tab's 24 pt ✕
    and fade as it does.

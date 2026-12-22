# Mariner

**The browser Netscape might have become.** Mariner is a web browser for the Mac with chunky toolbars, comets that fly while a page loads and a status bar that tells you what is going on. Inside is Gecko, the engine of today's Firefox. Every button, tab, menu and window is native Swift.

![Mariner showing the first website](site/images/page.png)

[Website](https://mariner-browser.pages.dev) · [Download](https://github.com/Dalexen/mariner/releases/latest)

## Download

| Your Mac | File |
| --- | --- |
| Apple silicon (M1 or later) | `Mariner-1.0.0-Apple-Silicon.zip` |
| Intel | `Mariner-1.0.0-Intel.zip` |

Mariner needs macOS 14 or later. Both apps are native; neither needs Rosetta.

**The first launch.** Mariner is not signed with an Apple developer certificate, so macOS blocks it at first:

1. Unzip the file and move Mariner to the Applications folder.
2. Open it. macOS says that it could not verify the app. Click **Done**.
3. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

You only do this once. Each release comes with SHA-256 checksums, and you can build the app yourself with the steps below.

## What it does

- Tabs, private windows, bookmarks on a Personal Toolbar, history, downloads, find in page, zoom, printing, full screen and a PDF viewer.
- One field for addresses and searches, with suggestions from your own history.
- Tracker, fingerprinter and cryptominer blocking, a separate cookie jar for each site, and secure connections first.
- A separate, sandboxed process for each site, at Firefox's own sandbox level.
- No telemetry.
- Light and dark mode, and names on all controls for VoiceOver.

## What it does not do yet

- **No updates by themselves.** The engine gets security fixes only when a new Mariner is released. Please don't make an old version your everyday browser.
- No extensions, no password manager and no sync.
- No camera, microphone or screen sharing, so no video calls.
- No Google Safe Browsing. Mariner does not warn about known phishing sites.
- No Widevine, so streaming services with copy protection don't play.
- The Apple silicon app was built and checked on an Intel Mac, but **has not been run on Apple silicon yet**. The Intel app passes all tests. Reports are welcome.

## Build it

You need Xcode. The released apps were built with Xcode 26.

```sh
scripts/fetch-gecko.sh          # Downloads Firefox ESR from Mozilla and checks it.
scripts/make-icon.sh            # Draws the icon.
scripts/build-app.sh arm64      # Or x86_64. The app appears in build/arm64/Mariner.app.
```

Test it:

```sh
swift test                                                          # The address field's rules.
python3 Tests/EndToEnd/end_to_end.py build/x86_64/Mariner.app       # Drives the real app through 41 checks.
python3 scripts/check-docs.py                                       # Fails if a line of code has no explanation.
```

## How it works

```
Swift program ── loads ──▶ Gecko (XUL, from Firefox ESR 153)
     ▲                         │
     │  messages (js-ctypes)   │  opens a window with web pages only
     └──────── navigator.js ◀──┘
     │
     └── orders (a queue that a worker reads) ──▶ navigator.js
```

`Sources/Mariner/GeckoRuntime.swift` loads the engine and hands it the main thread. The engine reads the small app in `App/`, which opens a window that holds nothing but web pages. `Bridge.swift` then places SwiftUI toolbars on top. JavaScript tells Swift what the page is doing, and Swift sends orders back.

| Folder | What is in it |
| --- | --- |
| `Sources/Mariner` | The native interface |
| `Sources/MarinerCore` | Rules without a window, such as "address or search?" |
| `App` | The part that runs inside Gecko |
| `scripts` | Download, build, pack and check |
| `Tests` | Unit tests and the end-to-end test |
| `site` | The website |

Every line of code has a comment, or stands under one. Lines that only close a bracket are left alone.

## License

[Mozilla Public License 2.0](LICENSE). [NOTICE.md](NOTICE.md) lists what comes from Firefox and where its source code is.

Mariner is an independent project. It is not affiliated with, or endorsed by, Mozilla, Netscape or Yahoo.

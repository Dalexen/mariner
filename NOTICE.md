# Notices

Mariner is released under the Mozilla Public License 2.0; see `LICENSE`.

## Firefox's engine

The app contains Gecko and its libraries from Mozilla Firefox ESR 153.9.0, taken from Mozilla's own build. They are covered by the Mozilla Public License 2.0 and other open source licenses, which Mariner shows at `about:license`.

- Source code of that build: <https://hg.mozilla.org/releases/mozilla-esr153/rev/f358a201fbf6d2eac0fbb60c7b3cc5a44a864fc2>
- Source archive: <https://ftp.mozilla.org/pub/firefox/releases/153.9.0esr/source/>

`scripts/build-app.sh` shows exactly what Mariner takes from that build. It leaves out Firefox's interface, artwork, updater and crash reporter, keeps the code for one processor, renames the helper programs, and signs the result again. The engine's code is not modified.

`App/actors/DOMFullscreenParent.sys.mjs` and `App/actors/DOMFullscreenChild.sys.mjs` are shortened from Firefox's files of the same names.

## Trademarks

Firefox and Mozilla are trademarks of the Mozilla Foundation. Netscape, Netscape Navigator and Netscape Communicator are trademarks of their owner. Mariner is an independent project. It is not affiliated with, or endorsed by, any of them, and uses none of their logos.

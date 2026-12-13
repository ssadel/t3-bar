# T3Bar

A minimal, native macOS menu bar companion for [T3 Code](https://t3.codes).

- **Zero dependencies** — pure SwiftUI + system `libsqlite3` (`MenuBarExtra`, `LSUIElement`).
- **Ultra-lean** — event-driven (`DispatchSource` watching `statev2.sqlite-wal` + `NSWorkspace` app lifecycle notifications), read-only SQLite access, ~0% idle CPU.
- **At-a-glance status** — menu bar glyph + count showing whether T3 Code has threads waiting for input, actively working, finished/unread, idle, or offline.
- **Direct deep-links** — click any thread to jump straight to it in T3 Code via `t3code://threads/...`.
- **Clean settings view** — Launch at Login (`SMAppService`), icon style, and optional completion notifications tucked into a dedicated Settings view.

## Build & Install

Requires macOS 14+ and Xcode Command Line Tools (Swift 5.10+).

```bash
./scripts/build-app.sh --install
open /Applications/T3Bar.app
```

To build locally without installing to `/Applications`:

```bash
./scripts/build-app.sh
open dist/T3Bar.app
```

## License

MIT

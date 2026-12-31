<p align="center">
  <img src="./Assets/readme/hero-en.png" width="100%" alt="HushGlow — Native macOS menu bar utility for automatic and 1-click HomePod (2nd gen) Sound Glow control">
</p>

<p align="center">
  <strong>English</strong> · <a href="./README.zh-CN.md">简体中文</a>
</p>

**HushGlow** gives your Mac automatic and 1-click menu bar control over the top **Sound Glow** LED surface on **HomePod (2nd generation)**—syncing effortlessly with macOS Light/Dark Appearance, Sleep Focus, daily or overnight schedules, and your Home Wi-Fi network in a **~256 KB** pure Swift/AppKit binary.

## Product Highlights

<p align="center">
  <img src="./Assets/readme/gallery/mac-01-en.webp" width="100%" alt="HushGlow on macOS — Bright by day, hushed at night: automatic Sound Glow sync following Mac Light and Dark Appearance">
</p>

<table>
  <tr>
    <td width="50%">
      <img src="./Assets/readme/gallery/mac-02-en.webp" width="100%" alt="Polite Automation — Waits until you are idle for 4 seconds and pauses automatically in full screen">
    </td>
    <td width="50%">
      <img src="./Assets/readme/gallery/mac-03-en.webp" width="100%" alt="Daily & Overnight Schedule — Set daily and overnight Sound Glow hours once and forget it">
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="./Assets/readme/gallery/mac-04-en.webp" width="100%" alt="One-Click Override — Toggle Sound Glow on demand with smart green manual hold until the next rule change">
    </td>
    <td width="50%">
      <img src="./Assets/readme/gallery/mac-05-en.webp" width="100%" alt="Sleep Focus & Home Wi-Fi — Automatically dark during Sleep Focus and paused when away from your Home Wi-Fi">
    </td>
  </tr>
</table>

---

## Native AppKit Craft

<p align="center">
  <img src="./Assets/readme/showcase-en.png" width="100%" alt="Authentic HushGlow AppKit UI captures showing non-activating frosted-glass panels, 3-state smart switch, overnight schedule editor, multi-HomePod room picker, Sleep Focus override, and Home Wi-Fi geofence">
</p>

---

## Why HushGlow Exists

HomePod (2nd gen)'s edge-to-edge **Sound Glow** touch surface looks magical during the day—and lights up your entire dark bedroom ceiling like a flashlight at midnight whenever you play white noise, rain sounds, or quiet ambient audio.

Yet Apple exposes **0 HomeKit APIs, 0 Shortcuts actions, 0 schedules, and 0 Focus filters** for Sound Glow, burying the switch **6 manual clicks deep** inside `Home.app` (`Open Home` → `Find Room` → `Right-Click Tile` → `More Controls` → `Scroll to Settings` → `Toggle Sound Glow`) twice every single day.

<p align="center">
  <img src="./Assets/readme/workflow-en.svg" width="100%" alt="Workflow comparison: 6 manual clicks twice a day in Home.app versus HushGlow's zero-click automatic control and 1-click menu bar override">
</p>

---

## Quick Start

**Requirements:** macOS 14.0 (Sonoma) or later, and a HomePod (2nd generation) paired in `Home.app`.

### 1. Build in One Command (No Xcode Project Needed)

HushGlow has zero external dependencies and compiles directly with `swiftc`:

```bash
./build.sh
open ./HushGlow.app
```

*(Optional)* Customize the output bundle path or signing identity:

```bash
APP_PATH=/Applications/HushGlow.app SIGN_ID="-" ./build.sh
```

### 2. First Launch

1. Click the HomePod silhouette in the macOS menu bar and grant **Accessibility** when prompted (used solely to read and toggle the Sound Glow switch in `Home.app`).
2. Keep **Follow Mac Appearance** (default: Glow ON in Light mode, OFF in Dark mode) or pick **Custom Schedule** (supports overnight windows such as `22:00 – next day 07:00`).
3. Click the **Sound Glow** pill switch anytime for a 1-click manual override—HushGlow turns the pill **green** to hold your choice until the next scheduled transition, with one-click **Resume Automatic Control**.

---

## Core Capabilities & Polite Craft

- **3 Flexible Control Modes + Sleep Focus Priority**
  - **Follow Mac Appearance**: Glow ON in Light mode, quietly OFF in Dark mode.
  - **Custom Schedule**: Exact daily or overnight time windows (`HH:mm`, immune to DST drift).
  - **Sleep Focus Override**: Optional *Turn Off During Sleep Focus* overrides Appearance or Schedule the instant bedtime begins and restores the underlying rule when you wake up.
  - **Manual Only & Smart Manual Hold**: 4-state custom pill switch—**Blue** (Auto ON), **Green** (Manual Hold ON), **Gray** (Confirmed OFF), and **`?`** (Unconfirmed—first click performs a non-destructive read without blindly flipping your speaker).
- **Polite Human-Centric Guards (Zero Interruption)**
  - **Wait Until Idle (`4.0s`)**: Monitors 14 keyboard, mouse, scroll, and drag `CGEvent` streams so automatic toggles never interrupt active typing or dragging.
  - **Pause in Full Screen**: Detects `AXFullScreen` windows (movies, games, presentations) and defers automatic sync until you exit full screen.
  - **Non-Activating `19pt` Frosted-Glass Panels**: Custom dual-panel `NSPanel` cascade (`NSVisualEffectView` `.menu` material) with hover expansion and keyboard arrow/Escape navigation that never steals focus from your active app.
- **Multi-HomePod & Home Wi-Fi Geofence**
  - **Room-Aware Disambiguation**: Automatically distinguishes multiple speakers (`Bedroom · HomePod` vs. `Studio · HomePod`) and verifies both tile identity and detail-sheet ownership before pressing.
  - **Local-Only Home Wi-Fi Fence**: Pauses automatic syncs when your Mac leaves your saved Home SSID so `Home.app` never pops up at cafés or the office.
  - **Stealth Menu Bar Option**: Supports **Launch at Login** (`SMAppService`) and **Hide Menu Bar Icon** (re-open HushGlow via Spotlight or Finder anytime to reveal the icon without duplicate instances).

---

## Zero-Polling Event-Driven Architecture

HushGlow runs at **0% idle CPU** with **zero polling timers**, driven entirely by native macOS kernel and system notifications:

<p align="center">
  <img src="./Assets/readme/architecture-en.svg" width="100%" alt="HushGlow architecture diagram showing 4 zero-polling OS event watchers feeding TriggerEngine polite guard gates, serial HomePodController Catalyst AX driver, and dual non-activating NSPanel UI">
</p>

- **Zero-Polling Watchers**: Uses `kqueue` (`DispatchSourceFileSystemObject` on `~/Library/DoNotDisturb/DB`) for instant Sleep Focus detection, one-shot next-boundary `DispatchSourceTimer` for schedules, `DistributedNotificationCenter` for appearance & lock-screen transitions, and `CWWiFiClient` + `NWPathMonitor` for Wi-Fi SSID transitions.
- **Sub-Second Background Catalyst Choreography**: `HomePodController` serializes requests with revision-based preemption, launches `Home.app` hidden (`activates = false`), resolves the `AXUIElement` hierarchy in the background (`0 ms` foreground cost for reads or already-matching states), briefly activates `Home.app` for `~0.8s` only at the exact frame UIKit Catalyst requires foreground focus to commit `AXPress`, immediately restores your previous frontmost window, and cleanly quits `Home.app` if HushGlow launched it.

---

## Privacy & Minimal Permissions

HushGlow is **100% offline**—zero network requests, zero analytics, zero telemetry, and zero GPS coordinates. Every permission is transparent and scoped to a single feature:

| Permission | Required? | Exact Local Purpose |
| :--- | :--- | :--- |
| **Accessibility** | **Required** | Inspects and toggles the Sound Glow switch inside macOS `Home.app`, and checks `AXFullScreen` status. |
| **Full Disk Access** | Optional | Needed **only** if you enable *Turn Off During Sleep Focus* (reads local `~/Library/DoNotDisturb/DB/Assertions.json`). |
| **Location Services** | Optional | Needed **only** if you enable *Home Wi-Fi Only* (macOS requires Location authorization to read the current Wi-Fi SSID; saved locally in `UserDefaults`, zero coordinates read). |

---

## Offline Verification Suite

Run the complete deterministic test suite locally—using isolated `UserDefaults`, temporary Focus assertion fixtures, and simulated HomePod devices without touching real hardware or your personal settings:

```bash
bash Tests/check.sh
```

- **`5,788` rule & schedule boundary assertions** (`Tests/Rules.swift`) covering Light/Dark transitions, overnight schedules, Sleep Focus priority, and idempotent confirmed-target caching.
- **`38` menu policy, launch-event & preference migration assertions** (`Tests/MenuTests.swift`) + full `TriggerEngine` lifecycle integration (`Tests/EngineTests.swift`).
- **`141` bilingual native AppKit UI layout & hit-testing assertions** (`Tests/InteractionTests.swift`) across both `en` and `zh-Hans`, plus **`93/93` localized string parity**, `Info.plist` lint, and `-warnings-as-errors` compilation.

---

## License

Released under the [MIT License](./LICENSE).

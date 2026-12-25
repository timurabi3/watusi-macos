<div align="center">

<p>
  <img src="docs/assets/hero-showcase.png" alt="Watusi 3 for macOS — Native privacy, anti-revoke, View Once Media Vault, live themes, and desktop power tools for WhatsApp Mac Catalyst" width="100%" />
</p>

<p>
  <a href="https://github.com/timurabi3/watusi-macos/releases/latest/download/WhatsApp-Watusi-3-macOS-arm64.dmg"><img src="docs/assets/download-cta.svg" alt="Download Watusi 3 for macOS (.dmg)" height="64" /></a>&nbsp;&nbsp;&nbsp;<a href="https://github.com/timurabi3/watusi-macos/releases/latest"><img src="docs/assets/release-cta.svg" alt="Release v1.0.0 — Notes and SHA-256" height="64" /></a>
</p>

<p>
  <sub>macOS 14+ · Apple Silicon (<code>arm64</code>) · WhatsApp <code>26.46.74</code> · Isolated bundle — leaves stock <code>WhatsApp.app</code> untouched</sub>
</p>

<p>
  Shout-out to the real <a href="https://fouadraheb.com/apps/watusi"><b>Watusi 3</b></a> by <a href="https://github.com/FouadRaheb"><b>Fouad Raheb</b></a> — the original WhatsApp tweak for iOS. All credit for Watusi goes to him; this repo brings its feature set to the Mac.
</p>

<p>
  <a href="#see-watusi-3-in-action">See It in Action</a> &nbsp;·&nbsp;
  <a href="#10-native-desktop-power-tools">Power Tools</a> &nbsp;·&nbsp;
  <a href="#install-in-15-seconds">Install (.dmg)</a> &nbsp;·&nbsp;
  <a href="#complete-feature-reference">All Features</a> &nbsp;·&nbsp;
  <a href="#how-it-stays-isolated-from-stock-whatsapp">Architecture</a> &nbsp;·&nbsp;
  <a href="#build-from-source">Build</a>
</p>

</div>

---

## See Watusi 3 in Action

### Anti-Revoke, Edit History & Stealth Presence

Keep remotely deleted messages with a circular `[×]` badge and deletion timestamp, track every edit revision in a tap-to-inspect timeline, preserve disappearing messages locally, and stay invisible with **Freeze Last Seen**, **Hide Typing/Recording**, and **Send on Reply** read receipts.

<p align="center">
  <img src="docs/assets/demo-antirevoke-privacy.gif" alt="Animated demonstration of Watusi 3 Anti-Revoke [x] badge, edit history diff, and stealth presence controls on macOS" width="90%" />
</p>

---

### 8 Built-In Live Themes & Bubble Corner Radius

Apply full-window color palettes across `WAColor` and customize message bubble roundness (`Stock Default`, `4 pt` Sharp, `8 pt` Crisp, `14 pt` Rounded, `22 pt` Pill) in real time without restarting WhatsApp.

<p align="center">
  <img src="docs/assets/demo-themes-live.gif" alt="Animated preview cycling live through all 8 built-in Watusi 3 themes and bubble corner radii" width="90%" />
</p>

<details>
<summary>View all 8 built-in theme palettes</summary>

| Theme | Palette | Accent | Description |
| :--- | :--- | :--- | :--- |
| **WhatsApp Stock** | Default Light & Dark | `#00A884` | Stock WhatsApp appearance |
| **Pure Black OLED** | `#000000` · `#043A2B` | `#10B981` | True black backgrounds with emerald bubbles |
| **Synthwave Neon** | `#120B1F` · `#701A4E` | `#F43F5E` | Hot pink to violet dark palette |
| **Aurora** | `#0A141C` · `#0F4C48` | `#2DD4BF` | Northern teal and midnight slate |
| **Sakura** | `#1C0E17` · `#761E4C` | `#DB2777` | Soft cherry blossom pink |
| **Noir & Gold** | `#0F0E0C` · `#4E380E` | `#EAB308` | Obsidian dark with warm gold accents |
| **Matcha** | `#10160D` · `#364F16` | `#65A30D` | Calm botanical sage green |
| **Glacier** | `#0C131D` · `#0E416A` | `#0284C7` | Crisp Arctic ice blue |

</details>

---

### Searchable Native Settings (`⌥⌘,`) & Safe Mode

Open Watusi 3 Preferences from the **WhatsApp Settings** table, **Sidebar → More**, or **WhatsApp → Watusi Settings…** (`⌥⌘,`). Filter 60+ toggles by synonym keyword (`ghost`, `view once`, `theme`, `deleted`, `blur`, `schedule`), or flip **Safe Mode** to restore stock behavior temporarily without losing your configuration.

<p align="center">
  <img src="docs/assets/demo-settings-search.gif" alt="Animated shortcut Option-Command-Comma opening the searchable native Watusi 3 Settings sheet" width="90%" />
</p>

---

### View Once Media Vault & Touch ID Privacy Blur

Re-open View Once photos and videos without expiry, bypass screenshot warnings, auto-save opened media into your local **Media Vault**, blur the app window automatically on focus loss (`⌘Tab`), and guard chats, archives, or the entire app behind **Touch ID & macOS Password** (`LocalAuthentication`).

<p align="center">
  <img src="docs/assets/demo-viewonce-security.gif" alt="Animated demonstration of Unlimited View Once saving to Media Vault, App-Switcher Privacy Blur, and Touch ID unlock" width="90%" />
</p>

---

## 10 Native Desktop Power Tools

Every utility lives directly inside Watusi 3 Settings as a native Mac Catalyst controller with search, Finder reveal, and local export support.

<p align="center">
  <img src="docs/assets/bento-power-tools.png" alt="Asymmetrical bento overview of the 10 native desktop power tools included in Watusi 3 for macOS" width="100%" />
</p>

| # | Controller | What It Gives You |
| :---: | :--- | :--- |
| 1 | `WTMessageHistoryViewController` | Searchable archive of preserved revoked messages and multi-version edit timelines with JSON export |
| 2 | `WTMediaVaultViewController` | Categorized local gallery (`Statuses`, `ViewOnce`, `ProfilePhotos`, `Saved`) with one-click Finder reveal |
| 3 | `WTOnlineActivityViewController` | Live contact online, offline, and typing event tracker with peak-hour stats and CSV export |
| 4 | `WTAutoReplyViewController` | Away bot with `{name}`, `{time}`, and `{date}` templates, keyword filters, group toggle, cooldown, and 30/hr loop cap |
| 5 | `WTSchedulerViewController` | 5-second background dispatcher for one-time, daily, and weekly queued WhatsApp messages |
| 6 | `WTNotificationHistoryViewController` | Searchable local notification archive — persists sender & text even when banner previews are redacted |
| 7 | `WTHiddenChatsViewController` | Central manager for SQLite-safe Hidden Chats, Touch ID Locked Chats, Blocked Callers, and Spoofed Names |
| 8 | `WTQuickControlsViewController` | Per-JID overrides for read receipts, status seen, Touch ID lock, hidden chat, call block, and contact alias |
| 9 | `WTStorageManagerViewController` | Inspect Media Vault & container disk usage, identify largest files, and clear temporary caches safely |
| 10 | `WTStatusVideoViewController` | Native `AVFoundation` H.264/AAC splitter cutting long videos into numbered `30s`, `60s`, or `90s` status clips |

---

## Install in 15 Seconds

### One-line install (macOS Apple Silicon)

Downloads the latest `WhatsApp-Watusi-3-macOS-arm64.dmg`, installs **WhatsApp Watusi.app** into `/Applications`, clears Gatekeeper quarantine, and opens it:

```bash
curl -fsSL https://raw.githubusercontent.com/timurabi3/watusi-macos/main/install.sh | bash
```

<p align="center">
  <img src="docs/assets/install-dmg.png" alt="Styled WhatsApp Watusi 3 macOS disk image installer showing drag-to-Applications" width="84%" />
</p>

1. **[Download `WhatsApp-Watusi-3-macOS-arm64.dmg`](https://github.com/timurabi3/watusi-macos/releases/latest/download/WhatsApp-Watusi-3-macOS-arm64.dmg)** from the [latest GitHub Release](https://github.com/timurabi3/watusi-macos/releases/latest).
2. Double-click the `.dmg` and drag **`WhatsApp Watusi.app`** into **`Applications`**.
3. Open **WhatsApp Watusi** from Spotlight (`⌘ Space`) or `Applications`, link your phone via QR code, and press **`⌥⌘,`** to open Watusi 3 Settings.

> **First-launch Gatekeeper note:** Because the standalone app bundle is ad-hoc signed without an Apple Developer ID, macOS Gatekeeper asks once on first launch. Hold **Control + Click → Open** (or run `xattr -cr "/Applications/WhatsApp Watusi.app"` once in Terminal).

<details>
<summary>Verify download checksum &amp; view isolated data paths</summary>

Download `SHA256SUMS.txt` from the release page and verify integrity locally:

```bash
shasum -a 256 -c SHA256SUMS.txt
```

**Isolated Data Root:** All Watusi preferences, history stores, and Media Vault captures live inside your standalone container:

- `~/Library/Application Support/WhatsAppWatusi/`
- `watusi_config.plist` · `message_history.plist` · `online_activity.plist` · `notification_history.plist` · `scheduled_messages.plist` · `MediaVault/`

</details>

---

## Complete Feature Reference

All hooks target **WhatsApp Mac Catalyst `26.46.74` (build `1123374436`, `arm64`)** and are documented in full inside [FEATURE_PARITY.md](FEATURE_PARITY.md).

<details>
<summary>1. Master Control &amp; Diagnostics (4 features)</summary>

- **Safe Mode (`safeMode`)** — bypass all tweak hooks immediately while keeping preferences and local stores intact
- **Hide Watusi Indicators (`hideWatusiIndicators`)** — hide custom `[×]` badges, edit/ephemeral pills, online dots, and status eye overlays
- **Searchable Settings (`WTSettingsViewController`)** — live `UISearchController` with synonym matching across 11 sections
- **Three Entry Points** — `WASettingsViewController`, Sidebar → **More**, and macOS menu bar (`⌥⌘,`)

</details>

<details>
<summary>2. Privacy &amp; Stealth (14 features)</summary>

- **Freeze Last Seen** & **Always Online** presence rewriting (`XMPPPresenceControllerMain`)
- **Read Receipts Policy**: `Stock Default`, `Hide Blue Ticks`, `Send on Reply`, or `Manual`
- **Send Receipts on Typing** — flushes buffered receipts only when you begin typing
- **Per-Chat Receipt Overrides** (`alwaysReadReceiptJIDs` & `neverReadReceiptJIDs`)
- **Hide Audio Played Receipts** — play voice notes without sending the blue microphone receipt
- **Hide Typing & Recording Indicators** globally or per contact
- **Anonymous Status Viewing + Manual Seen** (eye button in `WAStatusViewerViewController`)
- **Block Internet Access** — stay offline while reading local chat history
- **Incoming Call Blocker** — block **All Incoming Calls** or **Selected Contacts Only** (silent drop or busy reject)
- **Online Activity Tracker & Alerts** — real-time presence logging, subtle toast alerts, and CSV/JSON export

</details>

<details>
<summary>3. Anti-Revoke, Edit History &amp; Ephemeral Retention (5 features)</summary>

- **Keep Deleted Messages** — preserves revoked messages with a `28×28` circular `[×]` badge and deletion timestamp popover
- **Keep Deleted Statuses** — blocks remote status deletion cleanup
- **Keep Edited Messages History** — records every previous edit version with a blue timeline badge
- **Keep Disappearing Messages** — blocks local ephemeral expiry purge and marks kept bubbles
- **Bypass Revoke Time Limit** — removes client-side Delete-for-Everyone age restrictions (server windows still apply remotely)

</details>

<details>
<summary>4. View Once &amp; Status Tools (11 features)</summary>

- **Unlimited View Once Viewing** — reopen View Once photos and videos without expiry
- **Allow View Once Screenshots** — bypasses capture/screenshot alerts
- **Auto-Save View Once to Vault** & **Manual Save** for both View Once and regular statuses
- **Status Playback & Feed Controls**: Play/Pause toggle, Disable Auto-Advance, Hide Status Ads, Hide Status Tab Badges, Confirm Status Like, Hide Quick Reactions, Auto-Archive Muted Statuses
- **Split Status Video** — native `AVFoundation` H.264/AAC splitter (`30s` / `60s` / `90s` numbered clips)

</details>

<details>
<summary>5. Media, Forwarding &amp; Voice Notes (9 features)</summary>

- **Full-Resolution Photos** — lifts client-side edge and compression throttling (`22` hooked quality gates)
- **Unlimited Client-Side File Send Size** — bypasses client size caps across `WAABProperties`, transcoders & `VaultGatingProvider` (WhatsApp servers cap uploads at ~2 GB)
- **Unlimited Photo Selection** — removes stock gallery multi-select limit while respecting single-select contexts
- **Forwarding Controls**: Hide Forwarded Label, Unlimited Forward Limit (`>5` chats), Hide Frequently Contacted
- **Voice Notes**: Disable Continuous Voice Playback & Default Playback Speed (`0.5x`, `1.0x`, `1.5x`, `2.0x`)
- **Profile Photo Saver** — save contact avatars directly from contact info

</details>

<details>
<summary>6. Interface, Security, Automation &amp; Chats (19 features)</summary>

- **Hide Meta AI** — strips Meta AI FABs, search circle, inbox suggestions, and sidebar entry
- **Chat List Privacy**: Hide Avatars, Hide Last Message Previews, Show Online Indicator Dots, Hide Archived Row, Archive Touch ID Lock
- **Hide Chats** — SQLite-safe CoreData predicate filtering (`NOT (contactJID IN %@)`) plus notification suppression
- **Per-Chat Quick Controls** & **Contacts Spoofing** (local custom contact names)
- **Composer & Bubble Tweaks**: Timestamp Seconds, Disable Large Emojis, Hide Composer Camera/Sticker/Mic buttons, In-App Ephemeral Link Viewer, Unlimited Local Pins, Ask Before Calling / Sending Sticker, Start Chat by Number
- **Live 8-Theme Engine & Bubble Corner Radius**
- **Protection & Automation**: Touch ID Chat Lock, Touch ID App Lock, App-Switcher Privacy Blur, Redact Notification Previews, Mute Outgoing/Incoming Sounds, Notification History, Auto Reply Engine, and 5s Scheduled Messages Dispatcher

</details>

---

## How It Stays Isolated from Stock WhatsApp

<p align="center">
  <img src="docs/assets/architecture-isolation.png" alt="Diagram showing stock /Applications/WhatsApp.app untouched alongside standalone ~/Applications/WhatsApp Watusi.app with SharedModules injection and Keychain fallback" width="100%" />
</p>

1. **Stock WhatsApp Untouched**: `WhatsApp Watusi.app` copies `/Applications/WhatsApp.app` into a separate bundle (`com.watusi.WhatsAppMac`) and leaves the Mac App Store binary, receipt, and container completely intact.
2. **`SharedModules.framework` Injection**: `scripts/patch_whatsapp.py` inserts `LC_LOAD_DYLIB` (`@executable_path/../Frameworks/libwatusimac.dylib`) into the `arm64` slice of `SharedModules.framework` (leaving the 16-byte-padded main binary untouched).
3. **Ad-Hoc Keychain & TCC Isolation**: `WTLocalKeychainFallback` interposes `SecItemAdd` / `SecItemCopyMatching` / `SecItemUpdate` / `SecItemDelete` via `DYLD_INTERPOSE`, transparently routing `-34018` (`errSecMissingEntitlement`) calls to a `0600` `local_keychain.plist` inside the isolated container while redirecting `NSDocumentDirectory` and `NSUserDefaults` suites.

---

## Build from Source

On Apple Silicon macOS with Xcode Command Line Tools installed (plus `ffmpeg` for media tests and `python3` + `playwright` only if re-rendering showcase media):

```bash
# Clean compile libwatusimac.dylib and run all unit, hook, keychain, and media tests
make clean && make && make test && make test-media

# Build standalone ~/Applications/WhatsApp Watusi.app (stock /Applications/WhatsApp.app untouched)
make build-app

# Package styled WhatsApp-Watusi-3-macOS-arm64.dmg + SHA256SUMS.txt
./scripts/package_dmg.sh
```

**Live Diagnostics (Unified Log):**

```bash
/usr/bin/log stream --predicate 'subsystem == "com.watusi.mac"' --info --style compact
```

---

## Credits & Support

- **Original Watusi 3 / Watusi for iOS**: Created by **Fouad Raheb** ([@FouadRaheb](https://github.com/FouadRaheb) · [fouadraheb.com/apps/watusi](https://fouadraheb.com/apps/watusi)).
- **macOS Catalyst Port**: Built by **timurabi3** ([github.com/timurabi3](https://github.com/timurabi3)).
- **License**: Released under the [MIT License](LICENSE).

<p align="center">
  <a href="https://donate.stripe.com/cNifZibO34pb4hH2cs4Ja00"><img src="docs/assets/coffee-cta.svg" alt="Buy Me a Coffee — Donate via Stripe Checkout" height="52" /></a>
</p>

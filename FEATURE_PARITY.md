# Watusi feature parity on macOS

## Research Baseline (Watusi 1.1 & Watusi 3 1.3.33)

Fouad Raheb maintains two flagship products:
- **Watusi 3 (`com.fouadraheb.watusi3` 1.3.33, Nov 24, 2026)** — modular tweak for WhatsApp on iOS/iPadOS ([package info](https://fouadraheb.com/apt/package/com.fouadraheb.watusi3), [changelogs](https://fouadraheb.com/apt/package/com.fouadraheb.watusi3/changelogs)).
- **Watusi 1.1 (Nov 29, 2026)** — next-generation rewrite cataloging **97 features across 14 categories** ([feature catalog](https://fouadraheb.com/apps/watusi), [announcement](https://fouadraheb.com/watusi-release), [Patreon notes](https://www.patreon.com/FouadRaheb/posts/watusi-1-1-176724355)).

All hooks in `46_Watusi_macOS` target **WhatsApp Mac Catalyst 26.46.74 (build `1123374436`, arm64)** across `WhatsApp` and `SharedModules.framework`, running inside an isolated app bundle (`~/Applications/WhatsApp Watusi.app`) with an isolated data container (`~/Library/Application Support/WhatsAppWatusi/`) so stock `/Applications/WhatsApp.app` stays completely untouched.

---

## Implemented Feature Parity on macOS (Apple Silicon)

### 1. Master Controls & Diagnostics
- **Safe Mode (`safeMode`)** — master bypass toggle that temporarily restores stock WhatsApp behavior across all hooks while keeping your configuration and local stores intact.
- **Hide Watusi Indicators (`hideWatusiIndicators`)** — hides custom badges (`[Deleted]`, `[Edited]`, `[Disappearing]`), online indicator dots, status toolbar buttons, and quick-control menu entries.
- **Searchable Watusi 3 Settings (`WTSettingsViewController`)** — integrated `UISearchController` with multi-token & synonym search (e.g., `ghost`, `view once`, `theme`, `deleted`, `blur`, `schedule`).
- **Multiple Entry Points** — WhatsApp Settings table (`WASettingsViewController`), Sidebar -> More/Mehr (`WATabSidebarController`), and macOS menu bar (**WhatsApp → Watusi Settings…**, `⌥⌘,`).

### 2. Privacy & Stealth (`WTPrivacyHooks`)
- **Freeze Last Seen** (`XMPPPresenceControllerMain` `reallySendPresenceWithNickname:presence:`)
- **Always Online** (rewrites unavailable presence broadcasts to available while connected)
- **Read Receipts Policy** (`Stock Default`, `Hide Blue Ticks`, `Send on Reply`, `Manual` across `XMPPConnectionMain` & `WAChatManager`)
- **Send Receipts on Typing** (flushes buffered Send-on-Reply receipts as soon as composing starts)
- **Per-Chat Read Receipt Overrides** (`alwaysReadReceiptJIDs` & `neverReadReceiptJIDs`)
- **Hide Audio Played Receipts** (`XMPPConnectionMain` & `+[WAPTTPlaybackControllerV2 sendPlayedReceiptIfNeededForMessage:userContext:]`)
- **Hide Typing & Recording Indicators** (`reportChatState:...` per global toggle or `hideTypingJIDs`)
- **Anonymous Status Viewing + Manual Mark Seen** (`WAStatusXMPPService`, `WAStatusViewerViewController`, eye button)
- **Block Internet Access** (`XMPPConnection` `connect`, `reallyConnect`, `connectIfPossible`, `allowReconnectOnReachabilityChange` + live `disconnect`/`connect` toggle)
- **Block Incoming Calls** (`WACallManager` `reportIncomingCallFromCallerJID:...` with **All Incoming Calls** or **Selected Contacts** mode + silent drop vs busy-reject signal)
- **Online Activity Tracking & Alerts + CSV/JSON Export** (`reallyProcessPresenceStanza:forJID:`, `handleAvailablePresenceForClient:userJID:`, `reallySetIncomingChatState:...`, subtle in-app toast banner, and `WTOnlineActivityViewController`)

### 3. Anti-Revoke, Edit History & Ephemeral Retention (`WTAntiRevokeHooks`)
- **Keep Deleted Messages** (`WAChatStorage` `revokeIncomingMessage:...`) with circular `[×]` badge, popover timestamp, and persistent `revoked_messages.plist` / `message_history.plist`.
- **Keep Deleted Statuses** (`WAStatusRevokeManager` `revokeIncomingStatus:senderJID:`, `WADecryptedMessagePayloadMessageProcessorRevoke`).
- **Keep Edited Messages History** (`WAChatStorage` `attachMessageEdit:...`) with blue revision badge (`editedBadgeTag`) and `WTMessageHistoryViewController` timeline inspection.
- **Keep Disappearing Messages** (`WAChatStorage` `deleteExpiredEphemeralMessages:...`, `WAEphemeralMessagesController` `scheduleRemoveExpiredMessagesTask`) with purple timer badge (`ephemeralBadgeTag`).
- **Bypass Revoke Time Limit** (`WAMessage` `canBeRevoked` returns `YES` for outgoing messages client-side; server-side delete windows remain enforced by WhatsApp servers).

### 4. View Once & Status Tools (`WTMediaHooks` + `WTStatusVideoSplitter`)
- **Unlimited View Once Viewing** (`WAMessage` `shouldExpireViewOnceContent`, `isViewOnceExpired`, `isPastViewOnceWindow`, `isViewOnceOpened`, `canOpenViewOnceMessages`, `markViewOnceMessageExpiredIfPossible`, `WAChatStorage` `deleteExpiredViewOnceContent:completion:`, `WAMediaBrowserViewController` `canMediaBeSaved:`)
- **Allow View Once Screenshots** (`WAMediaBrowserViewController` `userDidTakeScreenshot:`, `WAViewOnceSpLogger`)
- **Auto-Save & Manual Save to Media Vault** (`MediaVault/` storage browsable in `WTMediaVaultViewController`)
- **Save Ordinary Status Media & Play/Pause Toggle** (`WAStatusViewerViewController`)
- **Disable Status Auto-Advance**, **Hide Status Ads**, **Hide Status Tab Badges**, **Confirm Status Like**, **Hide Status Quick Reactions**, and **Auto-Archive Muted Statuses**.
- **Split Status Video** (`AVFoundation` H.264/AAC splitter for 30s / 60s / 90s clips).

### 5. Media, Forwarding, Picker & Voice Notes (`WTMediaHooks`)
- **Full-Resolution Photos** (uncaps edge/quality across `WAMultiSendMediaItemQuality`, `WAImageTranscodeJarvisQualityHelper`, `WAMediaEditorConfiguration`, and `WAABProperties`)
- **Unlimited Client-Side File Send Size** (raises client limits across `WAABProperties`, `WAVideoTranscoderDescriptor`, `WAMediaEditorConfiguration`, and `VaultGatingProvider`; WhatsApp servers still cap uploads around ~2 GB)
- **Unlimited Photo Selection** (`WAMediaPickerConfiguration` & `WAMediaPickerCoordinator` while honoring `forceSingleSelection = YES`)
- **Hide Forwarded Label**, **Unlimited Forward Limit** (`WAForwardPickerSelectionPolicy`, `WAABProperties` forward limits, `WAMessage` `isFrequentlyForwarded`), and **Hide Frequently Contacted**.
- **Voice Notes**: **Disable Continuous Voice Playback** and **Default Voice Note Speed** (`0.5x`, `1.0x`, `1.5x`, `2.0x` on `WAPTTPlaybackControllerV2` & `WAPTTPlayer`).
- **Profile Photo Saver & Quick Controls shortcut** (`WAContactInfoViewController`).

### 6. Interface, Themes, Security, Notifications & Chat Management (`WTInterfaceHooks` + `WTSettingsUI`)
- **Hide Meta AI** (`WAChatListViewController`, `WAMetaAIChatsInboxManager`, `WAForwardPickerViewControllerMetaAI`, `WATabSidebarController`)
- **Chat List Privacy**: **Hide Avatars**, **Hide Last Message Previews**, **Show Online Indicator Dots** (`onlineDotTag`), **Hide Archived Row**, **Archive Touch ID Lock**.
- **Hide Chats (`hiddenChatJIDs`)**: SQLite-safe CoreData predicate injection (`NOT (contactJID IN %@)` verified against persistent `WAChatSession.contactJID` in `WhatsAppChat.momd`) + incoming notification alert/history suppression.
- **Per-Chat Quick Controls (`WTQuickControlsViewController`)** & **Contacts Spoofing** (`WANameDirectory`, `WAChatSessionExtension`).
- **Composer & Bubble Tweaks**: timestamp seconds (`WADataFormatters`), disable large emojis (`WAEmojiValidator`), hide camera/sticker/mic buttons (`WAChatBar`/`WAComposerView`), in-app link viewer (`WTLinkViewer` on `WAApplication`), unlimited local pins (`WAChatStorage`), ask before calling / sending stickers (`WTConfirmationHooks`), start chat by phone number (`WTClickToChat`).
- **Live 8-Theme Engine & Bubble Corner Radius** (`WAColor` class palette + `WAMessageContainerView` `backgroundBubbleViewCornerRadius` with `WhatsApp Stock`, `Pure Black OLED`, `Synthwave Neon`, `Aurora`, `Sakura`, `Noir & Gold`, `Matcha`, and `Glacier`).
- **Security**: **Touch ID Chat Lock**, **Touch ID App Lock**, **App-Switcher Privacy Blur** (`UIApplication`/`UIScene` focus observers + `LAPolicyDeviceOwnerAuthentication`), and **Archive Lock**.
- **Notifications & Automation**: redact previews, mute outgoing send sound, mute incoming sounds, local **Notification History**, **Auto Reply** (template `{name}`/`{time}`/`{date}`, keyword/group/exclusion filters, cooldown, 30/hr loop-safe cap), and **Scheduled Messages** (5s engine supporting one-time/daily/weekly queued dispatches via `WAChatStorage` & `WAMessageSender`).

### 7. Desktop Power Tools (10 Dedicated Controllers in `WTFeatureViewControllers`)
1. `WTMessageHistoryViewController` — Deleted & Edited message archive
2. `WTMediaVaultViewController` — Saved Status & View Once gallery/exporter
3. `WTOnlineActivityViewController` — Live presence log with CSV & JSON export
4. `WTAutoReplyViewController` — Away message rules editor
5. `WTSchedulerViewController` — Scheduled messages composer & queue manager
6. `WTNotificationHistoryViewController` — Local incoming notification log
7. `WTStorageManagerViewController` — Vault/plist disk usage, JSON backup export & cache clearing
8. `WTHiddenChatsViewController` — Manage Hidden Chats, Locked Chats, Blocked Callers & Spoofed Names
9. `WTThemePickerViewController` — Live theme palette & bubble corner radius picker
10. `WTQuickControlsViewController` — Per-JID read receipt, typing, call block, lock, hide & alias controls

---

## Intentional Constraints & Out-of-Scope Items

- **Server-enforced limits**: WhatsApp server upload size caps (~2 GB), delivery receipts controlled by WhatsApp servers, and server-side Delete-for-Everyone revocation windows remain enforced remotely even when client UI limits are lifted.
- **Mobile/hardware-specific items**: iOS Control Center widget, touch-keyboard auto-show, portrait/landscape orientation locks, iOS primary-device iCloud/local backup & restore (disabled on linked desktop devices by WhatsApp), and mobile-only linked-device UI screens do not apply to macOS.

---

## Verification Evidence

- **Automated Catalyst Suite (`make clean && make && make test && make test-media && make status-test-app`)**:
  - `libwatusimac.dylib` compiled for `arm64-apple-ios15.0-macabi` with 0 errors and 0 warnings in `src/`.
  - `tests/test_hooks.m`: **24 regression test suites passing** against synthetic WhatsApp 26.46.74 Catalyst classes, including Safe Mode bypass, all new hook subsystems, CSV/JSON exports, Auto Reply & Scheduler engines, Search filtering, and all 10 `WTFeatureViewControllers`.
  - `test_swizzle`, `test_click_to_chat`, `test_local_keychain`, `test_status_video`, Mach-O injector Python `unittest`, and `WatusiStatusTest.app` all built and passed.
- **Standalone Bundle & Live Launch Verification (`make build-app`)**:
  - Built `~/Applications/WhatsApp Watusi.app` (`com.watusi.WhatsAppMac`) with `LC_LOAD_DYLIB` injected into `SharedModules.framework` arm64 slice; `codesign --verify --deep --strict` passed on both `~/Applications/WhatsApp Watusi.app` and untouched `/Applications/WhatsApp.app`.
  - Launched `~/Applications/WhatsApp Watusi.app` live: verified running process, zero crash reports, clean Unified Log (`com.watusi.mac`) initialization (`fullRes=22, unlimitedSize=15, viewOnce=12, status=13, forward=18`), Sidebar More injection, macOS App Menu injection, and 5s Message Scheduler startup. Interactive multi-account UI QA remains recommended on live conversations.

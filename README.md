# ReplyDart

**Hold `⌘ Command` and click any message bubble in Apple Messages to reply instantly — no right-click menu.**

![ReplyDart Cover](assets/ReplyDart-cover.png)

[![Download on GitHub Releases](https://img.shields.io/badge/Download-GitHub%20Releases-007AFF?style=for-the-badge)](https://github.com/dhodhdtm/replydart/releases/latest)
[![Pay What You Want on Gumroad](https://img.shields.io/badge/Gumroad-%240%2B%20PWYW-FF90E8?style=for-the-badge)](https://dhodhdtm.gumroad.com/l/replydart)
[![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B%20(Apple%20Silicon)-black?style=for-the-badge)](#requirements)
[![License: MIT](https://img.shields.io/badge/License-MIT-green?style=for-the-badge)](LICENSE)

---

## Why ReplyDart?

On iPhone, you just swipe any message bubble to reply inline. On macOS, you have to right-click every bubble, scan the context menu for **Reply…**, and click again.

**ReplyDart** adds the missing desktop shortcut as a tiny (~500 KB) native Swift 6 menu bar app:

- **Instant `⌘ + Click` Inline Reply**: Hold `⌘ Command` (or switch to `⌥ Option` / `⌃ Control` in the menu bar) and click any replyable bubble. ReplyDart invokes Apple Messages' native inline Reply action directly via Accessibility — zero context-menu flicker.
- **Zero Interference with Normal Usage**: Clicking, double-clicking, or selecting text without the modifier key passes straight through untouched. Holding `⌘+Click` swallows the entire click cleanly so links don't accidentally open and text isn't selected.
- **100% Local & Offline**: Pure Swift 6 / AppKit. Zero network requests, zero telemetry, zero analytics — ReplyDart never reads, logs, or transmits your messages.
- **19 Languages Supported**: Automatically detects the native localized Reply action across English, Korean, Japanese, Chinese, Spanish, French, German, Italian, and more.

---

## Installation

1. Download **`ReplyDart-v1.0.0-arm64.dmg`** from [GitHub Releases](https://github.com/dhodhdtm/replydart/releases/latest) (or support indie development via [Gumroad `$0+`](https://dhodhdtm.gumroad.com/l/replydart)).
2. Drag **`ReplyDart.app`** into **`Applications`**.
3. Because this v1.0 indie release is not yet Apple-notarized, macOS Gatekeeper may block first launch. Run once in Terminal (or Right-Click → **Open**):
   ```bash
   xattr -cr /Applications/ReplyDart.app
   ```
4. Launch **ReplyDart** and grant **Accessibility** permission when prompted.
5. Open **Apple Messages**, hold **`⌘ Command`**, and click any bubble!

---

## Build from Source

### Requirements
- macOS 14.0+ (Apple Silicon)
- Xcode Command Line Tools (`swiftc`)

```bash
git clone https://github.com/dhodhdtm/replydart.git
cd replydart

# Build & run 43 unit tests
./build.sh --test

# Install to /Applications
./build.sh --install
open /Applications/ReplyDart.app
```

---

## 한국어 안내

아이폰 메시지에서는 말풍선을 밀기만 하면 바로 답장할 수 있지만, macOS 메시지 앱에서는 매번 우클릭 → `답장…`을 찾아 눌러야 합니다.

**ReplyDart**는 **`⌘ Command`를 누른 채 말풍선을 클릭**하는 순간 우클릭 메뉴 깜빡임 없이 iMessage 네이티브 인라인 답장 모드로 바로 진입하는 초경량 네이티브 macOS 유틸리티입니다.

- **일반 클릭·텍스트 선택 100% 유지**: `⌘`를 누르지 않은 모든 동작은 그대로 통과합니다.
- **100% 로컬 · 오프라인**: 네트워크 통신·텔레메트리 없이 기기 내에서만 동작하며 메시지 내용을 읽거나 저장하지 않습니다.
- **무료 · 오픈소스 (MIT)**: [GitHub Releases](https://github.com/dhodhdtm/replydart/releases/latest)에서 바로 받거나 [Gumroad ($0+)](https://dhodhdtm.gumroad.com/l/replydart)에서 커피 한 잔으로 개발을 응원하실 수 있습니다.

---

## License

[MIT](LICENSE)

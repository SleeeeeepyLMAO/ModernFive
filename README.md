# ModernFive

Makes a jailbroken iPhone 5s on iOS 12.5.7 (Freya) look and feel like a modern iPhone,
plus a hotspot keep-alive. Settings live in **Settings → ModernFive**.

**Cydia source:** `https://sleeeeeepylmao.github.io/ModernFive/`

## Emergency off (no app needed)

Press **Volume Up, Down, Up, Down, Up, Down** within 4 seconds. ModernFive switches
itself off in every process and resprings. It also switches itself off when
SpringBoard restarts 4 times within 3 minutes without staying up for a minute. Turn **Emergency Off** back off in
Settings → ModernFive to use it again.

If even that isn't possible: restart the phone (it boots without the jailbreak, so
no tweaks load), open Freya, turn off **Load Tweaks**, jailbreak, then remove or
update ModernFive in Cydia. Freya's own Safe Mode only starts after SpringBoard
crashes; holding Volume Up does nothing on Freya's Tweak Injector.

## Features

| Feature | How | Applies |
|---|---|---|
| **iPhone X Mode** (default) | `BSPlatform.homeButtonType` → 2 in every process, so iOS 12 uses the gesture system Apple built for the iPhone X: swipe up to go home, swipe up and hold for the app switcher, Control Center from the top-right, Apple's own home bar | respring |
| Keep physical buttons | iOS 12's button handlers are built as "home button" type (1): Home button, Touch ID, Home+Power screenshot, Siri | respring |
| Space for home bar | 21pt bottom safe area in apps (`UIApplicationSceneSettings`), 49pt tab bars stretched | respring |
| iPhone X keyboard | Extra space under the keyboard for the home bar | respring |
| Rounded dock & app switcher | `UITraitCollection.displayCornerRadius` → 20 (iPhone X dock and switcher cards) | respring |
| Rounded screen corners | 4 corner-sized SpringBoard windows that ignore touches (`_ignoresHitTest`) | live |
| Modern status bar | `UIStatusBar_Modern` + `_UIStatusBarVisualProvider_Split58` | app relaunch |
| Hide icon labels | `SBIconView._labelView` | live |
| Custom icons | Built-in original icon set (25 apps, `tools/make_icons.py`); your own PNGs in `/var/mobile/Library/ModernFive/Icons/<bundle id>.png` win. Hooks `SBIcon getIconImage:` / `generateIconImage:` | respring |
| Hotspot keep-alive | Power assertion so Wi-Fi stays awake when locked, DNS packet to the hotspot (172.20.10.1) every 20s, auto-rejoin via `SBWiFiManager`. "Only on iPhone Hotspot" (default) uses `SBWiFiManager isAssociatedToIOSHotspot` so ordinary Wi-Fi sleeps normally | live |
| Classic mode | When iPhone X Mode is off: ModernFive's own home bar overlay, swipe-up-home via the Control Center grabber tongue, top-right Control Center via the cover sheet gesture, lifted floating dock | respring |

ModernFive offers a respring when a setting that needs one changes.

## Compatibility notes

* Built for arm64, iOS 12.0+, classic dyld info (no chained fixups).
* Freya's default injector is CoolStar's TweakInject (`/usr/lib/TweakInject`, which
  `/Library/MobileSubstrate/DynamicLibraries` points to) with Substitute providing the
  Substrate API. Filters: Bundles, Executables, Classes, CoreFoundationVersion.
* Private class and method names were checked against the iOS 12.0 SpringBoard
  header dump and iOS 13 UIKitCore/BaseBoard/FrontBoard dumps. A missing method only
  disables that one feature.

## Build

Theos + iOS 12.4 SDK: `make package FINALPACKAGE=1`. GitHub Actions
(`.github/workflows/build.yml`) builds on every push and publishes the repo in `docs/`.

## Credits

iPhone X Mode follows the approach of HomeGesture (VitaTaf), LittleX (Andrew Wiik)
and LittleXS (binksalex / Ryan Nair).

## Changelog

- **0.4.1**: New Speed section. Speed Up stops background services the 5s does not need (cellular-only extras, Apple diagnostics/analytics uploads, software-update checks, photo analysis, Siri Suggestions, Tips, ads) for the current boot only, via a small root helper (mfdebloat); nothing is deleted or permanently disabled. Faster Animations makes SpringBoard animations 25% shorter.
- **0.4.0**: 5sGPT 1.1: connect your own Claude (Sonnet, Opus, Haiku…) and OpenAI (GPT) accounts with an API key: sign in on a computer at sleeeeeepylmao.github.io/ModernFive/5sgpt/connect, then scan the QR code. Live model lists from each provider; photos work with both.
- **0.3.12**: Better Auto-Correction (Keyboard section, on): turns auto-correct and spell check back on in apps that switch them off for normal writing (not passwords, emails, web addresses, usernames or code), offers once to turn on the system Auto-Correction / Predictive / Check Spelling switches if they are off, and the mfdiag report now shows those switches.
- **0.3.11**: Wider keys: 2.25 pt more on each side (thin 1.5 pt gaps).
- **0.3.10**: Bigger Keys based on measurements from the phone (mfdiag): keys now grow past their slot into the space between rows (4 pt up and down, 1.5 pt each side) instead of only inside the slot (which allowed about 2 pt). Letters 12% bigger.
- **0.3.9**: Bigger Keys also grows each key at its source (UIKBShape), which all later steps copy. New hidden report: type mfdiag in any text field to see what the keyboard hooks did on the phone.
- **0.3.8**: Bigger Keys gives the bigger key pictures their own cache names, so iOS draws them fresh instead of reusing the small cached ones (the keyboard checks its image cache on every draw, even with caching "off"). Control Center shows "T-Mobile" next to 5G UC; other status bars are unchanged.
- **0.3.7**: Bigger Keys turns off the keyboard picture cache (iOS reused cached key pictures, so the new size never showed). Key Haptics and the test buzz use vibration ID 1352, which ignores the Vibrate on Ring/Silent switches. 5G UC no longer adds status bar data to every update (could keep SpringBoard busy) and hides the "No SIM" name in Control Center.
- **0.3.6**: Bigger Keys fixed for real: iOS draws the key from its "padded frame" (the visible key) and "frame" is the whole slot, the opposite of what 0.3.4/0.3.5 assumed. Key Haptics pulse lengthened to 50 ms (shorter pulses are not felt on the 5s motor); turning Key Haptics on now buzzes once as a test.
- **0.3.5**: Bigger Keys now changes how keys are drawn (0.3.4 changed a value the keyboard does not draw from). Key Haptics hooks every key touch-down method that exists on the phone. MC Status waits for a server that is already starting instead of showing "invalid_workload_state".
- **0.3.4**: MC Status gets "Sign in using a computer" (sign in on your PC, scan a QR code with the 5s camera) because the iPhone 5s gets stuck on Minefort's Cloudflare check. 5G UC badge redrawn like Apple's (5G plus a tiny U over C). New Keyboard section: Bigger Keys and Key Haptics.
- **0.3.3**: MC Status sign-in now uses Minefort's official login page (the old API host stopped answering, so sign-in timed out) and starts servers through Minefort's MCP API. New "5G UC Status Bar" switch: hides the Wi-Fi icon, shows 4 bars and 5G with a small UC.
* **0.3.2** – MC Status can **start and wake your Minefort servers**: sign in once with your Minefort account (only the session is kept on the phone), then tap Start / wake up, or swipe left on a sleeping server. Uses the same API as the Minefort website (api.minefort.com), which isn't officially documented, so it may need fixing if Minefort changes it.
* **0.3.1** – Adds **MC Status**: live status of Minecraft servers (starts with Punch and 2DMinecraft). Shows Online / Asleep (Minefort) / Offline, players with skin heads, MOTD colours, a 24-hour player graph, and optional "someone joined" alerts.
* **0.3.0** – Adds **5sGPT**, a chat app on the home screen: ask anything or send photos to analyse, using free models with no sign-in (OVHcloud, LLM7, Pollinations) that automatically fall back to the next one when a model is busy or out of quota. The model list lives in `docs/5sgpt/models.json`, so it can be updated without a new build.
* **0.2.8** – Cydia now shows a proper info page (features, emergency off, tips).
* **0.2.7** – New switch **Dynamic Island Look** (off by default): a black pill in the middle of the status bar like an iPhone 17. Looks only – iOS 12 has no Dynamic Island features.
* **0.2.6** – New switch **One Less Icon Row** (off by default) for when the iPhone X dock crowds the icons on the 4-inch screen. Hotspot settings now explain the iPhone's *Maximize Compatibility* switch (2.4 GHz + WPA2 suits the 5s best).
* **0.2.5** – New beta switch: **Lock Screen Flashlight & Camera** (the iPhone X lock screen buttons; tap to use). Off by default.
* **0.2.4** – iPhone X Mode polish (ideas and offsets from LittleXS on iOS 12): Home+Power screenshots restored (iOS swaps them to Side+Volume when there's "no home button"), Reachability no longer triggers from tiny bottom swipes, Control Center no longer glitches the status bar when it closes, and the Camera shutter bar sits above the home bar.
* **0.2.3** – Original modern icon set for 25 apps (Phone, Messages, Safari, Camera, Photos, Settings, Mail, Music, Maps, Clock, Calendar, Notes, Calculator, Weather, App Store, Contacts, Reminders, FaceTime, Files, Health, Podcasts, Find My, Cydia, Filza).
* **0.2.2** – Hotspot keep-alive only keeps the phone awake on an iPhone/iPad hotspot (setting), saving battery elsewhere.
* **0.2.1** – Alerts dismiss themselves after 20 seconds; crash guard needs 4 quick restarts.
* **0.2.0** – iPhone X Mode: Apple's own gestures, home bar, app switcher, Control
  Center from the top-right, with the physical buttons kept working. Bottom space
  for the home bar, iPhone X keyboard, rounded dock and app switcher. Volume-button
  emergency off switch and crash-loop guard. Respring prompt. 0.1.x behaviour kept
  as Classic mode.
* **0.1.1** – Apps could not be tapped or scrolled (the full-screen overlay window
  swallowed touches); overlays are now pill/corner-sized and ignore hit testing.
  Swipe up from the bottom goes home and no longer opens Control Center.
  Top-right swipe for Control Center fixed. Dock lifted above the home bar.
* **0.1.0** – First draft.

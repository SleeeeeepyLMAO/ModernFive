# ModernFive (draft 0.1.0)

A tweak that makes an iPhone 5s on iOS 12.5.7 (Freya) look and feel modern.

| Feature | Where | Notes |
|---|---|---|
| Home bar | SpringBoard overlay window (pill-sized, ignores touches) | Shows over apps and the lock screen |
| Swipe up from bottom = Home | SBGrabberTongue delegate (SBControlCenterController) | Replaces the old bottom-swipe Control Center |
| Swipe down from top-right = Control Center | SBCoverSheetSystemGesturesDelegate presentGestureRecognizer | Right ~38% of the top edge; the rest still opens notifications |
| Rounded screen corners | 4 corner-sized overlay windows (ignore touches) | 20pt radius |
| Modern status bar | Every app | Apple's own iPhone X status bar; needs app relaunch / respring |
| Floating dock | SBDockView | Inset, rounded, lifted 22pt off the bottom so the home bar sits under it |
| Hide icon labels | SBIconView | Off by default |
| Custom icons | SBApplicationIcon | PNGs named `<bundle id>.png` in `/var/mobile/Library/ModernFive/Icons` |
| Hotspot keep-alive | SpringBoard | Keeps Wi-Fi awake when locked, pings the hotspot every 20s, auto-rejoins |

Settings live in **Settings → ModernFive**.

## Build

Needs [Theos](https://theos.dev) and the iOS 12.4 SDK in `$THEOS/sdks`.

```sh
make package FINALPACKAGE=1      # → packages/com.sleeeeeepylmao.modernfive_0.1.0_iphoneos-arm.deb
sh update-repo.sh                # → docs/Packages(.bz2/.gz) for the Cydia repo
```

Or push to GitHub: `.github/workflows/build.yml` builds on GitHub's Mac runners
and commits the updated repo into `docs/`. Turn on GitHub Pages (branch `main`,
folder `/docs`) and add `https://sleeeeeepylmao.github.io/<repo>/` in Cydia.

## Testing on the phone

* Logs: every message starts with `[ModernFive]` (view with `oslog` or Console on a Mac).
* If SpringBoard crashes on respring you'll land in Safe Mode. Uninstall from
  Cydia, or delete `/Library/MobileSubstrate/DynamicLibraries/ModernFive*` in Filza.

## Known draft limitations

* Home bar and corners stay in portrait when an app rotates to landscape.
* The status bar toggle may not reach every app (app sandbox can block reading
  settings); turning it off fully means uninstalling for now.
* Custom icons: no icon pack is bundled yet.

## Changelog

* **0.1.1** – Apps could not be tapped or scrolled (the full-screen overlay window
  swallowed touches); overlays are now pill/corner-sized and ignore hit testing.
  Swipe up from the bottom now goes home and no longer opens Control Center.
  Top-right swipe for Control Center fixed. Dock lifted above the home bar.
* **0.1.0** – First draft.

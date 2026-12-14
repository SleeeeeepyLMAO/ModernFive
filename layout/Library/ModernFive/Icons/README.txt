Custom icons for ModernFive

ModernFive ships with its own original icon set (25 icons) for the built-in
apps plus Cydia and Filza. They're drawn by tools/make_icons.py in the source.

To use your own icon for an app, put a square PNG named after the app's
bundle ID in /var/mobile/Library/ModernFive/Icons (easiest with Filza),
for example:
  com.apple.mobilesafari.png
  com.apple.MobileSMS.png
Icons there win over the ones in this folder. 180x180 or larger works best;
ModernFive rounds the corners for you.

Turn "Custom Icons" off in Settings > ModernFive to get Apple's icons back.
Respring after changing icons. If an icon doesn't change, iOS is using its
cached copy: run "uicache" in a terminal, then respring.

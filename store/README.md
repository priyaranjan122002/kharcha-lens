# Store assets & Play submission

Everything in this folder is ready to upload to Play Console, plus the one thing that must be captured on a real device: screenshots.

```
store/
  assets/
    play-icon-512.png          512×512 listing icon (transparent-free, full bleed)
    icon-1024.png              master icon
    icon-master-4096.png       source for future edits
    feature-graphic-1024x500.png
  listing.md                   title, short and full description
  screens/                     phone screenshots (capture with the command below)
```

## Capture phone screenshots (1080×1920)

Play needs 2–8 phone screenshots, at least 1080 px on the short side, showing the app in use — not the splash or lock screen.

With a phone connected over USB (or an emulator running):

```bash
# 1. Run the app
flutter run --release -d <device-id>

# 2. Capture the Home screen
adb exec-out screencap -p > store/screens/01-home.png

# 3. Navigate in the app, then repeat for each screen
adb exec-out screencap -p > store/screens/02-ledger.png
adb exec-out screencap -p > store/screens/03-insights.png
adb exec-out screencap -p > store/screens/04-split.png
adb exec-out screencap -p > store/screens/05-quick-add.png
```

A 1440×3120 phone produces images wider than 1080. Play accepts them as-is, or downscale to 1080×1920:

```powershell
Add-Type -AssemblyName System.Drawing
$src = [System.Drawing.Image]::FromFile("store/screens/01-home.png")
$bmp = New-Object System.Drawing.Bitmap 1080, 1920
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.InterpolationMode = "HighQualityBicubic"
$g.DrawImage($src, 0, 0, 1080, 1920)
$bmp.Save("store/screens/01-home-1080.png", [System.Drawing.Imaging.ImageFormat]::Png)
```

## What to tick in Play Console

- **Store listing** → copy from `listing.md` (title 25 chars, short 73, full 1972 — all within limits)
- **Graphics** → icon 512×512, feature graphic 1024×500, phone screenshots 2–8
- **Privacy policy** → https://priyaranjan122002.github.io/kharcha-lens/privacy/
- **Data safety** → answers in `../docs/PLAY-DATA-SAFETY.md` (optional Firebase account: Name, Email, User ID, Other financial info, Device or other IDs; no sharing; deletion available)
- **Account deletion** → https://priyaranjan122002.github.io/kharcha-lens/delete-account/ (required because Google/email sign-in creates accounts; in-app path is Settings → Data & portability → Delete account & data)
- **App content** → ads: none, IAP: none, no login (a "Continue without an account" path exists)
- **Closed testing** → 12 testers × 14 days if this is a new personal developer account

## Build the AAB

```bash
flutter build appbundle --release
# build/app/outputs/bundle/release/app-release.aab
```

The release signing config is still the debug keystore — create an upload keystore, wire `key.properties`, and enroll in Play App Signing before the first upload.

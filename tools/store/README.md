# Store screenshots

Real captures of the app, composed into each store's frames with a Changa headline.

## 1. Capture

`integration_test/store_shots_test.dart` sets the «هندسي» look, light mode, Surah Al-Kahf (page 293) and Cairo for prayer times. It then prints each screen as base64 lines. `join_shots.py` turns those lines into PNG files named `<lang>-<NN-screen>.png`.

```bash
flutter test integration_test/store_shots_test.dart -d <device> \
  --dart-define=SHOTS_LANG=ar|en \
  [--dart-define=SHOTS_SIZE=1600x2560] [--dart-define=SHOTS_PAD=48] \
  [--dart-define=SHOTS_ONLY=09-qibla] \
  | python3 tools/store/join_shots.py <shots>/<raw-folder>
```

- **`SHOTS_SIZE`** draws the app off screen at that pixel size, at 2 pixels per point. This makes tablet and desktop sizes from any device. **`SHOTS_PAD`** is the status bar height in pixels: 0 for a desktop window, 48 for tablets.
- **Run on a test install.** The test overwrites the app's own settings. On Android, change the applicationId to `app.tibyan.tibyan.test` for the run, then restore it. On iOS, use a dedicated simulator.
- **The qibla needs a real compass.** Simulators have none. Capture `09-qibla` on a phone and save it as `<lang>-09-qibla-device.png` in the raw folder.
- **Desktop shots come from the iPad simulator** with `SHOTS_SIZE=2880x1800 SHOTS_PAD=0`. That run uses the same wide layout as the desktop. A real macOS run would overwrite the installed Mac app's sandboxed data.

| Raw folder | Device | Flags |
|---|---|---|
| `raw-iphone` | iPhone simulator | none |
| `raw-android` | Android phone | none |
| `raw-tab7` | Android phone | `SHOTS_SIZE=1200x1920` |
| `raw-tab10` | Android phone | `SHOTS_SIZE=1600x2560` |
| `raw-ipad-land` | iPad simulator | `SHOTS_SIZE=2752x2064` |
| `raw-desktop` | iPad simulator | `SHOTS_SIZE=2880x1800 SHOTS_PAD=0` |

## 2. Compose

```bash
tools/store/compose_all.sh <shots>
```

This runs `compose_store_shots.py` for every set. Its options:

- **`--eight`**: for Google Play and AppGallery, which take at most eight images. Two of the images show two devices side by side.
- **`--desktop`**: the desktop set. It has no qibla image and adds an interface-styles image.
- **`--window`**: a plain window instead of the device frame, for Windows and Linux.

## 3. Upload to Google Play

```bash
python3 tools/store/play_screenshots.py --check
python3 tools/store/play_screenshots.py --type phoneScreenshots \
  --dir ar=<shots>/play-phone-8/ar --dir en-US=<shots>/play-phone-8/en \
  --pick 01,02,03,04,05,06,07,08
```

Use `sevenInchScreenshots` and `tenInchScreenshots` for the tablet sets, and `wearScreenshots --ext png` for the watch (see `docs/WATCH.md`). The script replaces every image of that type in each language you list, then commits the edit.

## In the repo

Only the Arabic sets are kept in the repo:

- `docs/brand/store/templates/<device>/<size>/NN.jpg` for iPhone 1206×2622, iPad 2752×2064 and Mac 2880×1800.
- `docs/brand/store/microsoft/screenshots/` for the Microsoft Store (Arabic and English PNG).

The other sets stay outside the repo, in the `<shots>` folder.

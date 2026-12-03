<div align="center">

<img src="docs/brand/github/logo_teal.svg" alt="تبيان" width="180">

# تبيان · Tibyan

**تطبيق قرآن مجاني ومفتوح المصدر: مصحف، وتفسير، وتلاوة، وحفظ، وتسميع.**<br>
**A free, open-source Quran app: mushaf, tafsir, recitation, memorization and tasmee.**

[![License: GPL-3.0](https://img.shields.io/badge/code-GPL--3.0-0F6660)](LICENSE)
[![Latest release](https://img.shields.io/github/v/release/helalrules7/tibyan?include_prereleases&color=D9B266)](https://github.com/helalrules7/tibyan/releases)
[![Platforms](https://img.shields.io/badge/platforms-Android%20·%20iOS%20·%20macOS%20·%20Windows%20·%20Linux-0F6660)](#التحميل--download)
[![Flutter 3.47.5](https://img.shields.io/badge/Flutter-3.47.5-02569B?logo=flutter)](https://flutter.dev)
[![CI](https://github.com/helalrules7/tibyan/actions/workflows/ci.yml/badge.svg)](https://github.com/helalrules7/tibyan/actions/workflows/ci.yml)

[altibyan.app](https://altibyan.app) · [العربية](#العربية) · [English](#english)

</div>

<p align="center">
  <img src="docs/screenshots/home-handasi.webp" width="200" alt="الرئيسية بنمط هندسي · Home, Geometric style">
  <img src="docs/screenshots/home-layli.webp" width="200" alt="الرئيسية بنمط ليلي · Home, Night style">
  <img src="docs/screenshots/home-makhtuta.webp" width="200" alt="الرئيسية بنمط مخطوطة · Home, Manuscript style">
</p>

---

## العربية

### المميزات

- **المصحف:** طبعات حفص (المدينة الحديثة والقديمة 1405 والشمرلي)، وروايات ورش وقالون والدوري وشعبة، وأشكال تراثية متعددة، والتجويد الملوّن، والصفحتان المتقابلتان على الشاشات العريضة.
- **التلاوة:** قراء كثيرون، وتظليل الآية والكلمة مع الصوت، والتكرار والسرعة ومؤقت النوم، والتنزيل للاستماع بلا إنترنت.
- **التفسير ومعاني الكلمات:** التفسير الميسر والمختصر والجلالين وتفاسير أخرى، والترجمات، ودراسة الكلمة، والمتشابهات، والنسخ والمشاركة نصا وصورة.
- **الحفظ والتسميع:** اختبار كلمة بكلمة، ومراجعة متباعدة، وخريطة الحفظ، وتسميع صوتي يعمل على جهازك.
- **الصلاة:** مواقيت الصلاة بحسب موقعك، والأذان بأصوات ثلاثة عشر مؤذنًا يُضبط لكل صلاة على حدة، وشاشة أذان كاملة بمشهد متحرك لكل صلاة، واتجاه القبلة ببوصلة وكاميرا وخريطة، وأذكار الصباح والمساء بتذكير، وسجل «صلواتي»، والتقويم الهجري.
- **الختمة والمسبحة:** مخطط الختمة وتذكيرها وتقاريرها، ودفتر التدبر، والمسبحة، وأدوات الشاشة الرئيسية.
- **للجميع:** وضع كبار السن، ودعم قارئ الشاشة، وواجهة عربية وإنجليزية، ونسخة احتياطية في ملف واحد.

### التحميل

| المنصة | الرابط |
|---|---|
| أندرويد | [Google Play](https://play.google.com/store/apps/details?id=app.tibyan.tibyan)، أو [AppGallery](https://appgallery.huawei.com/app/C119643893) لأجهزة هواوي، أو APK من [GitHub Releases](https://github.com/helalrules7/tibyan/releases) |
| آيفون وآيباد | App Store قريبًا، والآن عبر [TestFlight](https://testflight.apple.com/join/gxJ4rrdd) |
| ماك | [Mac App Store](https://apps.apple.com/app/id6818990351?platform=mac)، أو من [GitHub Releases](https://github.com/helalrules7/tibyan/releases) |
| ويندوز | [Microsoft Store](https://apps.microsoft.com/detail/9N944SZ21PTS)، أو المثبّت من [altibyan.app/download](https://altibyan.app/download) |
| لينكس | مستودع APT الموقّع (أدناه)، أو AppImage من [GitHub Releases](https://github.com/helalrules7/tibyan/releases) |

كل الروابط في [altibyan.app/download](https://altibyan.app/download)

#### لينكس

على أوبونتو 22.04 فما بعده وديبيان 12 فما بعده (amd64)، من مستودعنا الموقّع، وتصل التحديثات مع `apt upgrade`:

```
curl -fsSL https://apt.altibyan.app/setup.sh | sudo sh
sudo apt install tibyan
```

الخطوات اليدوية في [apt.altibyan.app](https://apt.altibyan.app). ولسائر التوزيعات ملف `tibyan-<الإصدار>-x86_64.AppImage` في [GitHub Releases](https://github.com/helalrules7/tibyan/releases)، وفيه مكتبة libmpv فلا يحتاج تثبيت mpv.

### المبادئ

1. **مجاني بالكامل:** بلا إعلانات ولا مشتريات ولا اشتراكات.
2. **بلا تتبع:** لا حساب، ولا أدوات تحليلات. بياناتك على جهازك، وصوتك في التسميع لا يغادره. تقارير الأعطال اختيارية. التفاصيل في [سياسة الخصوصية](https://altibyan.app/privacy).
3. **لا يكتب الذكاء الاصطناعي أي محتوى ديني.** كل نص قرآن أو تفسير أو قراءات يأتي من مصدر موثق، ويظهر مصدره معه.
4. **لا محتوى علمي قبل مراجعة متخصص**، واسم المراجع يظهر عليه.
5. **كل مصدر مذكور وبإذن:** السجل في [`docs/DATA_SOURCES.md`](docs/DATA_SOURCES.md)، ونصوص الأذونات في [`docs/licenses/`](docs/licenses/).

### ساهم

- **صحّح توقيت التلاوة** بأذنك من المتصفح: [المحرر](https://helalrules7.github.io/tibyan/) و[الدليل](docs/TIMING_GUIDE.md). لا تحتاج خبرة برمجية.
- **علّم المواضع في صوت القراءات** إن كنت تعرفها: [الدليل](docs/QIRAAT_AUDIO.md).
- **مطلوب بشدة: مختبرون على ويندوز ولينكس.** نسختا ويندوز ولينكس تُبنيان تلقائيًا مع كل إصدار ولم تُجرَّبا بعد على أجهزة حقيقية. نزّل النسخة من [GitHub Releases](https://github.com/helalrules7/tibyan/releases)، وجرّب القراءة والاستماع والتحميل والتسميع، وأبلغنا بما يحدث في [issue](https://github.com/helalrules7/tibyan/issues/new/choose) مع اسم النظام وإصداره.
- **سجّل تلاوتك لتدريب نموذج التسميع** على [train.altibyan.app](https://train.altibyan.app). التسجيلات تُنشر بترخيص CC BY 4.0.
- **الكود:** اقرأ [`CONTRIBUTING.md`](CONTRIBUTING.md).

---

## English

### Features

- **Mushaf:** Hafs editions (new Madina, old Madina 1405, Shamarly), the Warsh, Qalun, al-Duri and Shu'bah riwayat, several heritage styles, tajweed colouring, and two facing pages on wide screens.
- **Recitation:** many reciters, verse and word highlighting in sync with the audio, repeat, speed, sleep timer, and offline downloads.
- **Tafsir and word meanings:** al-Muyassar, al-Mukhtasar, al-Jalalayn and more tafsirs, plus translations, word study, similar verses (mutashabihat), copy and share as text or image.
- **Memorization and tasmee:** word-by-word tests, spaced review, a hifz map, and recitation checking that runs on your device.
- **Prayer:** prayer times for your location, the adhan in thirteen muezzins' voices set per prayer, a full-screen adhan with a moving scene for each prayer, the qibla by compass, camera and map, morning and evening adhkar with reminders, a «My prayers» log, and the Hijri calendar.
- **Khatma and tasbih:** khatma planner, reminders and reports, a reflection journal, a tasbih counter, and home-screen widgets.
- **For everyone:** elderly mode, screen-reader support, Arabic and English interface, one-file backup.

### Download

| Platform | Link |
|---|---|
| Android | [Google Play](https://play.google.com/store/apps/details?id=app.tibyan.tibyan), [AppGallery](https://appgallery.huawei.com/app/C119643893) on Huawei devices, or the APK on [GitHub Releases](https://github.com/helalrules7/tibyan/releases) |
| iPhone and iPad | App Store soon; now on [TestFlight](https://testflight.apple.com/join/gxJ4rrdd) |
| macOS | [Mac App Store](https://apps.apple.com/app/id6818990351?platform=mac), or [GitHub Releases](https://github.com/helalrules7/tibyan/releases) |
| Windows | [Microsoft Store](https://apps.microsoft.com/detail/9N944SZ21PTS), or the installer at [altibyan.app/download](https://altibyan.app/download) |
| Linux | The signed APT repository (below), or the AppImage on [GitHub Releases](https://github.com/helalrules7/tibyan/releases) |

Every link: [altibyan.app/download](https://altibyan.app/download)

#### Linux

On Ubuntu 22.04+ and Debian 12+ (amd64), from our signed APT repository; updates arrive with `apt upgrade`:

```
curl -fsSL https://apt.altibyan.app/setup.sh | sudo sh
sudo apt install tibyan
```

Manual steps are at [apt.altibyan.app](https://apt.altibyan.app). For other distributions, `tibyan-<version>-x86_64.AppImage` on [GitHub Releases](https://github.com/helalrules7/tibyan/releases) bundles libmpv, so no mpv install is needed.

### Principles

1. **Completely free:** no ads, no purchases, no subscriptions.
2. **No tracking:** no account, no analytics. Your data stays on your device, and your voice never leaves it during tasmee. Crash reports are opt-in. See the [privacy policy](https://altibyan.app/privacy).
3. **No AI-written religious content.** Every Quran, tafsir or qiraat text comes from a verified source, shown with its credit.
4. **No scholarly content before review** by a qualified person, whose name is shown with it.
5. **Every source credited and permitted:** listed in [`docs/DATA_SOURCES.md`](docs/DATA_SOURCES.md), with license evidence in [`docs/licenses/`](docs/licenses/).

### Contribute

- **Fix recitation timings** by ear in your browser: [the editor](https://helalrules7.github.io/tibyan/) and [the guide](docs/TIMING_GUIDE.md). No programming needed.
- **Mark qiraat audio** if you know the qiraat: [the guide (Arabic)](docs/QIRAAT_AUDIO.md).
- **Wanted: Windows and Linux testers.** The Windows and Linux builds are produced automatically with every release and have not been tried on real machines yet. Download them from [GitHub Releases](https://github.com/helalrules7/tibyan/releases), try reading, listening, downloads and tasmee, and tell us what happens in an [issue](https://github.com/helalrules7/tibyan/issues/new/choose) with your OS name and version.
- **Record your recitation** to train the tasmee model at [train.altibyan.app](https://train.altibyan.app). Recordings are published under CC BY 4.0.
- **Code:** see [`CONTRIBUTING.md`](CONTRIBUTING.md).

---

## Screenshots

| | | |
|:-:|:-:|:-:|
| <img src="docs/screenshots/mushaf-page.webp" width="230" alt="Mushaf page in a heritage style"> | <img src="docs/screenshots/fawasil-3d.webp" width="230" alt="3D bookmarks (fawasil)"> | <img src="docs/screenshots/player-highlight.webp" width="230" alt="Recitation with verse highlighting"> |
| المصحف · Mushaf | الفواصل · Bookmarks | التلاوة · Recitation |
| <img src="docs/screenshots/tafsir.webp" width="230" alt="Tafsir and translation"> | <img src="docs/screenshots/hifz-map.webp" width="230" alt="Hifz map"> | <img src="docs/screenshots/tasmee.webp" width="230" alt="Tasmee session"> |
| التفسير · Tafsir | خريطة الحفظ · Hifz map | التسميع · Tasmee |
| <img src="docs/screenshots/tasbih.webp" width="230" alt="Tasbih counter"> | <img src="docs/screenshots/settings.webp" width="230" alt="Settings"> | |
| المسبحة · Tasbih | الإعدادات · Settings | |
| <img src="docs/screenshots/prayer-times.webp" width="230" alt="Prayer times with each prayer's adhan"> | <img src="docs/screenshots/adhan-screen.webp" width="230" alt="Full-screen adhan with a moving scene"> | <img src="docs/screenshots/qibla.webp" width="230" alt="Qibla compass with turn guidance"> |
| مواقيت الصلاة · Prayer times | شاشة الأذان · Adhan screen | القبلة · Qibla |
| <img src="docs/screenshots/adhkar.webp" width="230" alt="Morning and evening adhkar"> | <img src="docs/screenshots/my-prayers.webp" width="230" alt="My prayers log"> | <img src="docs/screenshots/home.webp" width="230" alt="Home screen"> |
| الأذكار · Adhkar | صلواتي · My prayers | الرئيسية · Home |

<p align="center"><img src="docs/screenshots/desktop-home.webp" width="820" alt="Home on desktop"><br>الرئيسية على الحاسوب · Home on desktop</p>

<p align="center"><img src="docs/screenshots/desktop-spread.webp" width="820" alt="Two facing pages on desktop"><br>صفحتان متقابلتان على الحاسوب · Two facing pages on desktop</p>

---

## Build from source

Requirements: Flutter 3.47.5 (stable), Git LFS, Python 3. Per platform: Android SDK; Xcode (iOS, macOS); Visual Studio (Windows); GTK 3, libmpv and libcurl (Linux).

```sh
git lfs install
git clone https://github.com/helalrules7/tibyan.git
cd tibyan
flutter pub get
flutter run            # pick a device
flutter test
```

Optional: `cp .env.example .env` and run with `flutter run --dart-define-from-file=.env` to enable crash reporting or sync keys. `python3 tools/fetch_sources.py` downloads and verifies the raw data. Raw datasets and audio are never committed; the scripts in `tools/` rebuild them and check each file's SHA-256.

## Project structure

| Path | Contents |
|---|---|
| `lib/features/` | App screens, one folder per feature (mushaf, audio, tafsir, hifz, tasmee, tasbih, khatma…) |
| `lib/core/` | Theme tokens, settings, feature flags, routing, crash reporting |
| `lib/l10n/` | Arabic (template) and English strings |
| `assets/` | Themes, fonts (Git LFS), feature flags, content database |
| `apple/` | WidgetKit extensions for iOS and macOS |
| `apps/` | Scholarly review tool and recitation timing editor (web) |
| `data/` | Recitation timings as text (CC BY 4.0) |
| `tools/` | Reproducible data pipeline and release scripts |
| `training-platform/` | [train.altibyan.app](https://train.altibyan.app): voice donations for the tasmee model |
| `docs/` | Data sources, licenses, release process, plans |

## License

- **Code:** [GPL-3.0](LICENSE).
- **Content:** each dataset keeps its source's license, listed in [`docs/DATA_SOURCES.md`](docs/DATA_SOURCES.md). Data derived from OpenITI is CC BY-NC-SA 4.0, shipped separately from the code. KFGQPC fonts are distributed unmodified under the Complex's terms.
- **Recitation timings** in `data/timing/` and **voice recordings** from the training platform: CC BY 4.0.

Releases: [`docs/RELEASE.md`](docs/RELEASE.md) · Changelog: [`CHANGELOG.md`](CHANGELOG.md) · Security: [`SECURITY.md`](SECURITY.md)

## Follow · تابعنا

[Facebook](https://facebook.com/tibyanapp) · [Instagram](https://instagram.com/tibyanapp) · [TikTok](https://tiktok.com/@altibyanapp) · [YouTube](https://youtube.com/@altibyanApp) · [altibyan.app](https://altibyan.app) · info@altibyan.app

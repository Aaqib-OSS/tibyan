# Zellige widgets («الزليج») Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans (inline, one agent at a time). Steps use checkbox (`- [ ]`) syntax.

**Goal:** Redraw every home-screen widget in the approved Zellige language, and add a new «الصلاة القادمة» widget, on Android, iOS and macOS.

**Approved design:** canvas https://claude.ai/artifact/Lr4asjHDoWkiHpCx4iQBoP, page «اتجاهات إسلامية». `Girih.dc.html` covers the verse (small, medium, large) and the shortcuts. `GirihRest.dc.html` covers the wird, the misbaha, the next prayer and light mode. Ahmed approved both on 2026-11-30.

**Ahmed's decisions:**
- Zellige applies to every widget.
- Each interface look keeps its own colours (ليل navy/gold, هندسي teal, زخرفة brown, and so on), with the same Zellige structure in all of them.
- The verse widget gets a real large layout.
- The «الصلاة القادمة» widget is new.

**Architecture (unchanged):**
- Flutter draws each widget's frame as a picture per face, shape and look: `lib/features/home_widgets/widget_art.dart`, `_Builder`.
- A spec of slots lists where the day's text goes.
- Android (`WidgetLooks.kt`) draws the texts into a Bitmap with Canvas. iOS and macOS (`apple/Shared/WidgetStore.swift`, `LookCanvas`) lay the slots out in SwiftUI.
- The day rolls over without the app.

## Global Constraints

- **Fonts:** never changed. The verse is in UthmanicHafs (`quran: true` slots). Labels and numbers are in Changa, as today.
- **Religious text:** verse and dhikr text only come from the app's data; nothing is typed.
- **Motifs:** no crescents, lanterns, domes or gold gradients. The only ornaments are the star-and-cross lattice (40-unit tile of eight-point stars at the centre and corners), eight-point stars (two squares), and a double rule (1 and 0.7 widths, 4 apart).
- **Colours per look (`UiLook`):**

  | Role | Token |
  |---|---|
  | widget ground | `surface` |
  | Zellige panel or band | `bg` |
  | lattice | `gold` at 38% (panels) or 14% (whole-ground tiles) |
  | stars | fill `surface`, stroke `gold` |
  | text | `ink` |
  | secondary text | `sub` |
  | accents and buttons | `gold` |

- **Builds:** no store builds or uploads without Ahmed. The test build goes on his phone only when he asks.
- **Repo:** heavy jobs take the lock `/Users/ahmed/Projects/tibyan-wt/.heavy.lock`. Commits and PRs carry no attribution lines.

## File map

| File | Change |
|---|---|
| `lib/features/home_widgets/zellige.dart` (new) | `ZelligeLattice`, `ZelligeStar`, `ZelligeRule` painters and widgets |
| `lib/features/home_widgets/widget_art.dart` | the builders `_verse`, `_khatma`, `_tasbih`, `_actions`, plus the new `_prayer` |
| `WidgetShape` | add `large(364, 382)`, drawn for `verse` only |
| `WidgetSlot` | add a `ring` kind (progress arc, 0…1), like `bar` |
| `WidgetFace` | add `prayer` |
| `widgetArtVersion` | 2 → 3, so every picture is drawn again |
| `lib/features/home_widgets/widget_look_sync.dart` | draw `large` for the verse, and the `prayer` face |
| `lib/features/home/home_widget_sync.dart` (or wherever the widget entries are written) | the prayer entries: today's and tomorrow's five times, the city, and the labels |
| `android/.../WidgetLooks.kt` | the `ring` slot (arc on Canvas), the large shape for the verse |
| `android/.../PrayerWidgetProvider.kt` + `res/layout/prayer_widget.xml` + `res/xml/prayer_widget_info.xml` + manifest receiver (new) | the countdown via a `Chronometer` in count-down mode over the picture, or minutes drawn and refreshed at each minute boundary; updates at each prayer |
| `apple/Shared/WidgetStore.swift` | `LookShape.large`, the `ring` slot, and a `countdown` slot shown with `Text(date, style: .timer)` |
| `apple/TibyanWidget/TibyanWidget.swift` | the verse's `.systemLarge` uses the large art; a new `TibyanPrayerWidget` with timeline entries at each prayer time; added to the bundle |
| `test/home_widgets/widget_art_test.dart` | faces, shapes, slots, version |
| `test/tools/render_widgets_test.dart` (new, env-gated) | renders every face × shape × a few looks to PNG for review |

## Tasks

### Task 1: The Zellige kit

- [ ] Write `zellige.dart`:
  - `ZelligeLattice(color, opacity)`: a CustomPainter tiling the 40-unit star-and-cross pattern, clipped to its box.
  - `ZelligeStar(fill, stroke, width)`: an eight-point star from two squares.
  - `ZelligeRule.vertical/horizontal`: the double rule.
- [ ] Unit-test the geometry: the star has 16 points with the inner radius `R·cos45/cos22.5`; the lattice paints within its bounds.
- [ ] Commit.

### Task 2: Verse in Zellige (small, medium, large)

Slots: `num` (in the star), `text` (quran), `surah`, the static label «آية اليوم», and the tap `button` (listen).

- [ ] **Small:** a band of 0–60 with the star at (85,30) R21 and `num` in it; `text` 2 lines in Hafs; `surah` and the button at the bottom.
- [ ] **Medium:** a panel of 0–120 at the end side, with the star at (60,85) R36 holding `num` and «آية»; to the start of it, the label, `text` and the `surah` line with the round button.
- [ ] **Large:** a band of 0–124 with the star at (182,62) R40 holding `num`; `surah` in gold, `text` 25pt centred, and the «استمع» pill.
- [ ] Test the slot ids and rects per shape. Render to PNG and check by eye against the canvas.
- [ ] Commit.

### Task 3: Shortcuts (actions, actionsDone)

- [ ] Draw four star tiles at x = 46, 132, 218, 304 (R30) on the lattice at 14%, with the icons in the star (static art, as today) and the labels under them. Taps `t0`…`t3`. `actionsDone` fills the «قرأت الورد» star in gold with a check in `surface`.
- [ ] Test and render. Commit.

### Task 4: Wird (khatma) with a ring

- [ ] Add a `ring` slot kind: `WidgetSlot('ring', rect, color: gold, track: …)`, whose value (0…1) arrives as text, like `bar`.
- [ ] **Medium:** the panel star R31 inside a ring of r45, width 5; `num` («٤») and «من ١٠» in the star.
- [ ] **Small:** a band star holding the percent; `surah` large, the pages, and the `bar`.
- [ ] Native:
  - Android `WidgetLooks.draw` draws an arc for `ring` (track circle, then the progress arc from −90°, round caps).
  - iOS `LookCanvas.slot` draws `Circle().trim(from:0,to:p).stroke(...)` rotated −90°.
- [ ] Commit.

### Task 5: Misbaha (tasbih)

- [ ] **Small:** a band star holding the stage («١ / ٤»: a `stage` slot); `count` 38pt centred; «من ٣٣» (`target`); `dhikr`; `bar`.
- [ ] **Medium:** a panel star with the stage, and the count and dhikr on the start side.
- [ ] Keep the existing tap `count`.
- [ ] Commit.

### Task 6: «الصلاة القادمة» (new face `prayer`)

- [ ] **Art:**
  - Small: a band star holding `countdown`; the label; `prayer` 28pt; `adhan`.
  - Medium: a panel star holding `countdown` and «متبقٍ»; `prayer` 30pt; `adhan`; `rest` (the next two prayers with their times).
- [ ] **Entries (Dart):**
  - The widget store gets `pt_<yyyy-MM-dd>` for today and tomorrow: the five prayers' names (localized) and times (epoch ms), plus the city label.
  - They are written whenever prayer settings change and at app start.
  - No place: the widget shows «اختر مدينتك» and opens the prayer times.
- [ ] **iOS/macOS:**
  - A `TibyanPrayerWidget`, families small and medium.
  - A TimelineProvider with one entry per prayer boundary for the next 24 h.
  - The countdown with `Text(nextAt, style: .timer)`.
  - The tap opens `tibyan://prayer`.
- [ ] **Android:**
  - `PrayerWidgetProvider` draws the picture with texts.
  - The countdown is a `Chronometer` over the star (`setChronometer` with base = next prayer, `setChronometerCountDown(true)`, API 24+).
  - An exact-free `AlarmManager.set` at the next prayer redraws it.
  - Register it in the manifest. Use the same look configuration as the others (`WidgetConfigureActivity`).
- [ ] Test the entries' JSON and the next-prayer choice across midnight.
- [ ] Commit.

### Task 7: Sync, version, tests, renders

- [ ] `widgetArtVersion = 3`.
- [ ] `WidgetLookSync` draws `large` for the verse and the `prayer` face in every look.
- [ ] Update `test/home_widgets/widget_art_test.dart`: the picture count is faces × shapes × looks plus the large verse.
- [ ] Use the env-gated render tool to write all pictures for a visual check against the canvas, in light and night, ليل and هندسي and زخرفة.
- [ ] Run format, analyze, the tests, and native CI (push).
- [ ] Open a PR. Build a test APK only when Ahmed asks, together with every open change.

## Self-review notes

- Large verse: iOS `LookShape` and Android `shape(manager,id)` both need the third shape. Android's 4×4 maps to large for the verse only; the other faces keep the nearer shape.
- The ring and the countdown are the only new native drawing. Everything else is the picture plus existing slot kinds.
- The prayer entries must not need the app open across days: write two days ahead, and the widgets choose by the clock.

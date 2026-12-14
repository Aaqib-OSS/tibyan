# Tibyan 2.0: on-device smart suggestions (design spec)

Approved by Ahmed on 11 Dec 2026. Mockups are in this folder: `index.html`/`mockup.png` for the card, the 12 kinds, notifications and settings, and `bigger.html`/`bigger.png` for the four bigger features.

## Non-negotiables
- **Everything runs on the device.** No server, no analytics, no new permission, and no privacy-policy change.
- **No generated religious content.** All copy is a fixed, reviewed l10n template (ar + en, MSA). Only numbers, surah names, verse refs, dates and counts vary. Verse text always comes from the app's own mushaf data. No LLM.
- **Every button and every notification opens the exact place** (see Routing). Notifications keep home underneath with a back button, the same as the existing notification deep links.
- **What the app learned is user data.** It is included in backup/restore and in account sync (the user's own iCloud/Drive, through the existing entity + outbox sync). «امسح ما تعلّمه التطبيق» clears it locally and propagates the clear to the other devices.
- Feature parity across editions and platforms. Never change fonts.

## Signals (already on the device; read them, don't duplicate them)
- reading sessions: pages, times, speed
- khatma plans and progress
- tasmee results: per-verse and per-word mistakes, confusions between verses
- hifz/review records
- reflection notes, including multi-verse ones
- tafsir opens: which tafsir, online or offline
- adhkar and tasbih counts
- prayer times plus the adhan event
- installed widgets, looks and theme
- audio playback, including whether it stops when the app leaves the foreground
- the Hijri calendar and its occasions

New, small store: `feature_usage` (first and last use per feature id). Plus `suggestion_state`, one row per suggestion key with:
- `shownAt`, `dismissedAt`, `actedAt`, `snoozeUntil`
- a per-kind enabled flag
- `seenFeature`
- the review schedule (SRS due dates per surah/verse range)

Both are synced.

## The 12 kinds (one card at a time, highest score wins)

| kind | trigger | action (route) |
|---|---|---|
| memory review | SRS due, or recent tasmee mistakes | tasmee of that surah/range |
| mutashabihat | the same verse pair confused in ≥2 tasmee sessions | side-by-side view of both verses, then tasmee of both |
| wird pace | an open juz or wird with N pages left | mushaf at the next page |
| khatma on schedule | the projected finish later than the plan | khatma screen with an adjust-pace action |
| between adhan and iqama | within the iqama window after an adhan | mushaf at the wird page |
| verses to reflect on | the latest reflection note; e5 meaning search for near verses | study sheet on the suggested verse |
| after a lapse | no reading for ≥3 days | a temporary lighter wird (2 days), then back |
| weekly summary | Friday | summary card → the weakest surah's tasmee |
| reflection notes | notes on the surah of today's wird | journal filtered to that surah |
| tafsir | today's wird plus the user's usual tafsir installed | tafsir at the wird's first verse |
| tasbih and adhkar | the usual time for morning/evening adhkar passed, not done | that adhkar screen |
| discover Tibyan | a feature never used and its condition met | that feature; shown once ever per feature |

Discover examples:
- tasmee never tried
- no home-screen widget → widget guide
- reading at night in the light look → looks settings
- tafsir often opened online → tafsir downloads
- Qibla opened repeatedly in one place → «أماكني»
- audio stopped on leaving the app → background audio setting

Scoring: urgency × importance × freshness, minus repetition. A «لاحقًا» snoozes that key (24 h, doubling). A «لا تقترح هذا النوع» turns the kind off.

## Surfaces
- **Home card:** under «متابعة القراءة». One suggestion, with an optional dots carousel of up to 3. It has a «لماذا؟» sheet listing the signals in plain words, plus a «turn this kind off» button.
- **Notification:** OFF by default. At most one a day. Sent at the user's learned usual reading time. Never within 2 h of the wird reminder; when both are due, merge them into one.
- **Settings › «الاقتراحات»:** the card toggle, the notification toggle, a toggle per kind, «امسح ما تعلّمه التطبيق», and a privacy note.

## Bigger features (same engine, same sync)
1. **Adaptive hifz plan.** The new-memorization amount comes from last week's retention, measured by tasmee accuracy. Under 75%: lower it. Over 85%: raise it. Review always comes before new memorization.
2. **Surah journey.** Six steps: read, listen, tafsir, tadabbur, memorize, tasmee. Each is detected automatically from the signals. A «continue» button opens the next step.
3. **Mushaf map.** 604 cells (or the edition's page count): unread, read, memorized, needs review. Tapping a cell opens the page; tapping a needs-review cell opens its tasmee.
4. **Ramadan plan.** Shown 14 days before Ramadan, using the Hijri engine. It is built from the user's real speed and prayer times, for one or two khatmas. «اعتمد الخطة» creates the khatma and its reminders. The last ten nights are for review.

## Testing
- Unit tests for each kind's trigger and score, with a fixed clock.
- A routing test for each kind: the action resolves to an existing route with the right arguments.
- A sync round trip for `suggestion_state`/`feature_usage`, including clear-all propagation.
- Golden or widget tests for the card, the «لماذا؟» sheet, settings, the mushaf map and the journey, in light and dark, and at text scale 200%.
- Notification: at most one a day, and merge with the wird reminder.

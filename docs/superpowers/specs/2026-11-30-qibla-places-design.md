# Qibla places (أماكن القبلة): design

Ahmed approved this design on 2026-11-30.

## Goal

The qibla screen remembers where the reader prays. A place, such as the
home or the work, keeps its location. Inside a place, each room keeps a
photo of the qibla direction taken with the camera view, or a written
mark such as «القبلة ناحية الشباك». Next time, the reader finds the qibla
of that room from the photo, even when the compass is unreliable indoors.
All of it syncs between the reader's devices.

**Why rooms and not directions.** The qibla bearing in degrees depends
only on the location, so it is the same in every room of one home. What
differs per room is the physical landmark it points at, and that is what
the photo or the mark keeps. Compasses are often thrown off indoors by
steel and appliances. A photo taken while the compass was calibrated (its
accuracy is saved with it) is a better reference later than a fresh
reading.

## Decisions (Ahmed, 2026-11-30)

1. **Place, then rooms.** A place keeps the location once. Its rooms keep
   the photo and the mark.
2. **Saving is suggested, never silent.** When «أنت في اتجاه القبلة» shows
   in a place that is not saved, a card asks «احفظ هذا الاتجاه؟». One tap
   saves it. Nothing about the reader's locations is kept without that tap.
3. **Photos sync too, compressed.** About 150 KB each, through the same
   iCloud and Google Drive the rest of the data uses.
4. **Extras, all accepted:**
   - The screen recognises a saved place.
   - The photo can be shared.
   - There are more place kinds.
   - A room can have a written mark instead of a photo.

## Kinds and icons

**Place kinds:**

| Kind | Arabic | English |
|---|---|---|
| home | المنزل | Home |
| work | العمل | Work |
| mosque | مسجد أو مصلّى | Mosque |
| family | بيت العائلة | Family home |
| study | الجامعة أو المدرسة | School |
| travel | فندق أو سفر | Hotel or trip |
| other | مكان غير معلوم | Unknown place |

The name defaults to the kind's and can be changed. For example, two
«بيت العائلة» places can be named «بيت أبي» and «بيت حماي».

**Room kinds:** these are suggested for every place; home lists them first.

| Kind | Arabic | English |
|---|---|---|
| living | غرفة المعيشة (الليفينج) | Living room |
| kids | غرفة الأطفال | Kids' room |
| bedroom | غرفة النوم | Bedroom |
| hall | الصالة | Hall |
| office | المكتب | Office |
| other | أخرى (a name of the reader's own) | Other |

Each kind has a Material icon. Nothing new is drawn and no font changes.

## How it works

### The suggestion card

- **When it shows:** after the «أنت الآن في اتجاه القبلة» moment on a phone,
  if no saved place is within 150 m and this spot is not snoozed.
- **What it holds:** the place kinds as icon chips, «احفظ» and «ليس الآن».
- **«احفظ»:** saves the place with its coarse location, rounded to 3
  decimals (about 100 m), as the prayer place already is. It then offers
  «أضف غرفة» with the room chips, a photo, or a mark.
- **«ليس الآن»:** snoozes this spot for 30 days. The snooze stays on this
  device and does not sync.

### Location (Ahmed, 2026-11-30)

- Recognising a place needs a precise fix. Today Android asks only for
  approximate location (`ACCESS_COARSE_LOCATION`), which can be up to
  3 km off.
- Android therefore also declares `ACCESS_FINE_LOCATION`. It is asked for
  only when the reader taps «احفظ», and the reader may still pick
  «approximate».
- iOS is precise unless the reader picked approximate.
- The native `locate` call gets two flags:
  - `ask`: whether it may show the permission prompt
  - `precise`: whether to ask for, and use, fine location
- Recognition calls it with `ask: false`, so opening the qibla screen never
  shows a permission prompt. Without the permission there is simply no
  recognition.
- Only foreground location is used, so Play needs no special declaration.

### Recognising a place

- The qibla screen takes one location fix, without a prompt (see above). If
  a saved place is within 150 m, a strip at the top shows «أنت في: المنزل»
  with its rooms. With an approximate fix the nearest place within 3 km is
  shown instead.
- Tapping a room opens its photo or mark full screen, with the bearing and
  the compass accuracy at capture.
- There is no background location tracking.

### «أماكني»

- A clear card named «أماكني» inside the qibla screen opens the list of
  places with their rooms. It shows an icon and the number of saved places,
  so it is more than a small button. It is the feature's only entry point:
  nothing is added to the home screen (Ahmed, 2026-11-30).
- From there the reader can:
  - add, rename or delete a place or a room
  - change the kind
  - retake the photo
  - edit the mark
- Deleting asks for confirmation.

### The photo

- **Taking it:** «التقط صورة» in the existing camera view, the one that
  draws the line to the Kaaba. The camera permission is asked only then,
  as today.
- **What is saved:** the composed frame as the reader sees it:
  - the camera picture with the qibla line and the Kaaba mark
  - a footer with the place and room name, the date, and the bearing
- **Format:** JPEG, longest side 1280 px, quality about 70, about 150 KB.
  One photo per room; retaking replaces it.
- **Sharing:** «مشاركة» sends the same image through the system share
  sheet, so a guest or a relative can find the qibla in that room.

### The written mark

A short text of up to 80 characters, such as «القبلة ناحية الشباك». A room
can have a photo, a mark, both, or neither. With neither, it keeps only
the bearing and the time it was saved.

## Data

There are two new tables in the user database. Each row has a `uuid` key
and its own update time, like the other synced tables.

**`qibla_place`:**

| Column | Holds |
|---|---|
| `uuid` | the key |
| `kind` | the place kind |
| `name` | the reader's name for it |
| `lat`, `lon` | 3 decimals |
| `created_at`, `updated_at` | times |

**`qibla_spot`:**

| Column | Holds |
|---|---|
| `uuid` | the key |
| `place` | the place's uuid |
| `kind` | the room kind |
| `name` | the room's name |
| `mark` | the written mark |
| `photo` | the photo's id, or empty |
| `bearing` | the bearing |
| `accuracy` | the compass accuracy at capture |
| `created_at`, `updated_at` | times |

Deletions follow the existing synced tables. Photos are files in the app
support folder, `qibla/<photo id>.jpg`, outside the database.

## Sync

- **The rows** join the existing record sync, through
  `sync_records.dart`'s tables. No new mechanism is needed.
- **The photos** need something new. Today `CloudStore` keeps one text file
  per device, and a photo must not go in it, because that file is read on
  every sync.
  - `CloudStore` gets file calls: write, read, list and delete, by name
    under `qibla/`. They are implemented for iCloud (native, in the app's
    container) and Google Drive (the appDataFolder).
  - A device uploads the photos it took.
  - Another device downloads a photo the first time it is shown, and keeps
    it.
  - A photo whose room was deleted is removed from the cloud.
- **Where it syncs:** as today, iPhone, iPad and Mac through iCloud, and
  Android through Google Drive. Windows, Linux and Huawei have no cloud
  sync, so there the places stay on the device.

## Platforms

- **Phones and tablets with a compass and a camera:** everything.
- **Without a camera:** everything except taking a photo. A photo synced
  from another device still shows.
- **Mac:** «أماكني» to browse, share and edit, with photos synced from the
  phone. There is no capture, because there is no compass.
- **Windows, Linux:** hidden. There is no compass to save a place from and
  no cloud sync to bring places in.
- **Watches:** out of scope.

## Privacy

- Locations are kept only after the reader taps «احفظ».
- They are rounded to about 100 m and stored only on the device and in the
  reader's own iCloud or Google Drive.
- Nothing goes to a server of ours, because there is none.
- Photos stay private unless the reader shares one.

## Phases

The three phases are built one after the other on one branch, and Ahmed
tests them together on devices at the end (his choice). Nothing is built
for a store before that.

| Phase | What | Time |
|---|---|---|
| 1 | Tables and record sync, the suggestion card, «أماكني», recognition, marks | about 1 day |
| 2 | Capturing, storing and sharing the photo | about 1 day |
| 3 | Photo sync: `CloudStore` files on iCloud (native) and Google Drive | about 1 to 1.5 days |

## Testing

- **Unit tests:**
  - the nearest place within 150 m
  - when the card shows and the snooze
  - rounding
  - the sync records of both tables, including deletion
  - the file calls against the in-memory store
- **Widget tests:**
  - the card
  - «أماكني»: add, rename, delete
  - the recognised-place strip
  - the room view with a photo, a mark, or only the bearing
- **On a device (Ahmed):** compass and camera capture, the photo's look,
  sharing, and sync between an iPhone and a Mac and between two Android
  phones.

## Out of scope

- Live labels in the camera view.
- Widgets and the watch.
- More than one photo per room.
- Background location.

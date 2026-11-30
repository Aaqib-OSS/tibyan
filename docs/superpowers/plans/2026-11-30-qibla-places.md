# Qibla places («أماكني») Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. In this repo, run it inline (one agent at a time, see Ahmed's agent load limits).

**Goal:** The qibla screen saves the places where the reader prays, with a room photo or written mark each, recognises them, shares the photo, and syncs everything (photos included) through the reader's iCloud or Google Drive.

**Architecture:**
- **Data:** two drift tables (`qibla_place`, `qibla_spot`), synced by the existing generic record sync once registered in `syncedEntities`.
- **Domain and repository:** pure distance/nearest/round helpers, plus a repository over the tables, the photo files and a snooze list.
- **UI:** a suggestion card after «أنت في اتجاه القبلة», a recognition strip, and the «أماكني» card that opens a places screen; all three live inside the qibla screen.
- **Photos:**
  - composed from `takePicture()` plus the qibla overlay, encoded as JPEG with `package:image`
  - kept under the app support folder
  - synced by new `CloudStore` file calls, after the record sync in `CloudSyncController._syncOnce`

**Tech Stack:**
- Flutter and Riverpod 3, drift
- `camera`, `share_plus`, `package:image` (made direct)
- Swift (iOS and macOS iCloud channel, iOS `locate`)
- Kotlin (Android `locate`)

**Spec:** `docs/superpowers/specs/2026-11-30-qibla-places-design.md` (approved 2026-11-30).

## Global Constraints

**What may and may not change:**
- **No app builds or store uploads.** Ahmed tests all three phases together on devices at the end.
- **Never change fonts.** Use only Material icons; no new art.
- **Entry point:** a clear «أماكني» card inside the qibla screen only. Nothing on the home screen.

**Locations and photos:**
- Saving is only suggested, never silent. «ليس الآن» snoozes a spot for 30 days, on this device only and unsynced.
- Location is rounded to 3 decimals. Recognition radius: 150 m, or the fix's own accuracy when larger, up to 3 km.
- Android declares `ACCESS_FINE_LOCATION`, asked only on «احفظ». Opening the qibla screen never prompts (`locate(ask: false)`).
- Photo: one per room, JPEG, longest side 1280 px, quality 70. Name `<photo id>.jpg`; cloud name `qibla/<photo id>.jpg`.
- Written mark: up to 80 characters.

**Copy and kinds:**
- UI copy is MSA, in `lib/l10n/app_ar.arb` and `app_en.arb`. Run `flutter gen-l10n` after editing.
- Place kinds: `home, work, mosque, family, study, travel, other`.
- Room kinds: `living, kids, bedroom, hall, office, other`.

**Platforms:**
- Windows, Linux: the feature is hidden.
- Mac: browse, share and edit only, with no capture.
- Huawei: no cloud sync, as today.

**Repo hygiene:**
- Heavy jobs (`flutter test` on many files, analyze) take the lock `mkdir /Users/ahmed/Projects/tibyan-wt/.heavy.lock` and remove it after.
- No Co-Authored-By and no "Generated with" lines.

---

## File map

| File | Responsibility |
|---|---|
| `lib/core/db/qibla_tables.dart` (new) | `QiblaPlaces`, `QiblaSpots` drift tables |
| `lib/core/db/user_database.dart` | register tables, schema 12 migration |
| `lib/core/sync/cloud/sync_records.dart` | `syncedEntities` += `qibla_place`, `qibla_spot` |
| `lib/features/prayer/domain/qibla_places.dart` (new) | kinds, `distanceMeters`, `roundCoord`, `nearestPlace` |
| `lib/features/prayer/data/qibla_places_repository.dart` (new) | CRUD, watch, snooze, photo files, pending cloud deletes |
| `lib/features/prayer/services/prayer_native.dart` | `locate({ask, precise})` → `({lat, lon, accuracy})?` |
| `android/app/src/main/AndroidManifest.xml`, `.../PrayerNative.kt` | fine location, `ask`/`precise` |
| `ios/Runner/AppDelegate.swift`, `macos/Runner/MainFlutterWindow.swift` | `ask` flag on `locate`; iCloud file calls |
| `lib/features/prayer/presentation/qibla_places_widgets.dart` (new) | `QiblaPlacesCard`, `QiblaSaveCard`, `QiblaHereStrip`, kind labels/icons |
| `lib/features/prayer/presentation/qibla_places_screen.dart` (new) | «أماكني»: places, place detail, room view, edit sheets |
| `lib/features/prayer/presentation/qibla_screen.dart` | hosts card, suggestion, strip; capture target |
| `lib/features/prayer/presentation/qibla_camera.dart` | `onCapture` button; paints overlay into the photo |
| `lib/features/prayer/data/qibla_photo.dart` (new) | `composeQiblaPhoto` (dart:ui + JPEG) |
| `lib/core/sync/cloud/cloud_store.dart`, `icloud_store.dart`, `google_drive_store.dart` | file calls; Drive `readAll` filtered to sync files |
| `lib/features/prayer/data/qibla_photo_sync.dart` (new) | upload missing, delete pending, fetch on demand |
| `lib/features/sync/sync_controller.dart` | run photo sync after record sync |
| `lib/core/router/app_router.dart` | `/qibla/places` route |
| `docs/SYNC.md` | what syncs now includes qibla places and photos |

---

## Phase 1: places, rooms, marks, recognition

### Task 1: Tables, migration, sync registration

**Files:**
- Create: `lib/core/db/qibla_tables.dart`
- Modify: `lib/core/db/user_database.dart` (imports/exports, `tables:`, `schemaVersion => 12`, `if (from < 12)`)
- Modify: `lib/core/sync/cloud/sync_records.dart:93-113`
- Test: `test/core/qibla_tables_test.dart`

**Interfaces:**
- Produces:
  - `QiblaPlaceRow`: `id, uuid, updatedAt, deletedAt, kind, name, lat?, lon?, createdAt`
  - `QiblaSpotRow`: `id, uuid, updatedAt, deletedAt, place, kind, name, mark, photo, bearing?, accuracy?, createdAt`
  - companions `QiblaPlacesCompanion`, `QiblaSpotsCompanion`
  - SQL names `qibla_place`, `qibla_spot`

- [ ] **Step 1: Write the failing test**

```dart
// test/core/qibla_tables_test.dart
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/db/user_database.dart';
import 'package:tibyan/core/sync/cloud/sync_records.dart';

void main() {
  test('qibla places and rooms are tables that sync by uuid', () async {
    final db = UserDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final names = db.allTables.map((t) => t.actualTableName).toSet();
    expect(names, containsAll(['qibla_place', 'qibla_spot']));
    expect(syncedEntities['qibla_place'], ['uuid']);
    expect(syncedEntities['qibla_spot'], ['uuid']);
    final id = await db.into(db.qiblaPlaces).insert(
          QiblaPlacesCompanion.insert(kind: 'home', name: 'المنزل'),
        );
    final row = await (db.select(db.qiblaPlaces)..where((t) => t.id.equals(id)))
        .getSingle();
    expect(row.uuid, hasLength(36));
    expect(row.lat, isNull);
  });

  test('a version 11 database gains the tables', () async {
    // The migration only creates; it runs on any older file.
    final db = UserDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    expect(db.schemaVersion, 12);
  });
}
```

- [ ] **Step 2: Run it and see it fail**

Run: `flutter test test/core/qibla_tables_test.dart`
Expected: compile error, `qiblaPlaces` is not defined.

- [ ] **Step 3: Write the tables**

```dart
// lib/core/db/qibla_tables.dart
import 'package:drift/drift.dart';

import 'habit_tables.dart' show SyncColumns;

/// «أماكني»: a place where the reader prays (home, work…), with its
/// location rounded to about 100 m, kept only after the reader saved it.
/// Null coordinates: saved without a location fix.
@DataClassName('QiblaPlaceRow')
class QiblaPlaces extends Table with SyncColumns {
  @override
  String get tableName => 'qibla_place';

  IntColumn get id => integer().autoIncrement()();

  /// `QiblaPlaceKind.name`.
  TextColumn get kind => text()();
  TextColumn get name => text()();
  RealColumn get lat => real().nullable()();
  RealColumn get lon => real().nullable()();
  DateTimeColumn get createdAt => dateTime().clientDefault(DateTime.now)();
}

/// A room of a place: the qibla there as a photo and/or a written mark,
/// with the bearing and the compass accuracy when it was saved.
@DataClassName('QiblaSpotRow')
class QiblaSpots extends Table with SyncColumns {
  @override
  String get tableName => 'qibla_spot';

  IntColumn get id => integer().autoIncrement()();

  /// The place's uuid.
  TextColumn get place => text()();

  /// `QiblaRoomKind.name`.
  TextColumn get kind => text()();
  TextColumn get name => text()();
  TextColumn get mark => text().withDefault(const Constant(''))();

  /// The photo's id (`qibla/<id>.jpg`), or empty.
  TextColumn get photo => text().withDefault(const Constant(''))();
  RealColumn get bearing => real().nullable()();
  RealColumn get accuracy => real().nullable()();
  DateTimeColumn get createdAt => dateTime().clientDefault(DateTime.now)();
}
```

In `user_database.dart`:
- add `import 'qibla_tables.dart';` and `export 'qibla_tables.dart';`
- add `QiblaPlaces, QiblaSpots,` to `tables:`
- set `schemaVersion => 12`
- add this step after `if (from < 11)`:

```dart
      if (from < 12) {
        // «أماكني»: qibla places and their rooms. New tables only.
        await m.createTable(qiblaPlaces);
        await m.createTable(qiblaSpots);
      }
```

In `sync_records.dart`, add `'qibla_place': ['uuid'], 'qibla_spot': ['uuid'],` to `syncedEntities`, and add «أماكني» to the doc comment above it.

- [ ] **Step 4: Generate and run**

Run: `dart run build_runner build --delete-conflicting-outputs && flutter test test/core/qibla_tables_test.dart test/core/cloud_sync_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**: `feat(qibla): qibla place and room tables, synced (schema 12)`

### Task 2: Domain helpers

**Files:**
- Create: `lib/features/prayer/domain/qibla_places.dart`
- Test: `test/features/prayer/qibla_places_domain_test.dart`

**Interfaces:**
- Produces:
  - `enum QiblaPlaceKind { home, work, mosque, family, study, travel, other }`
  - `enum QiblaRoomKind { living, kids, bedroom, hall, office, other }`
  - `T byName<T extends Enum>(List<T> values, String name, T fallback)`
  - `double distanceMeters(double lat1, double lon1, double lat2, double lon2)`
  - `double roundCoord(double v)` (3 decimals)
  - `({T place, double meters})? nearestPlace<T>(Iterable<T> places, double lat, double lon, {required double? Function(T) latOf, required double? Function(T) lonOf, double radius = 150})`
  - `double recognitionRadius(double? accuracy)`, which is `clamp(max(150, accuracy ?? 0), 150, 3000)`
  - `const qiblaSnoozeDays = 30`
  - `const qiblaMarkMax = 80`

- [ ] **Step 1: Failing tests**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/prayer/domain/qibla_places.dart';

typedef P = ({String n, double? lat, double? lon});

void main() {
  test('distance: a degree of latitude is about 111 km', () {
    expect(distanceMeters(30, 31, 31, 31), closeTo(111195, 200));
    expect(distanceMeters(30, 31, 30, 31), 0);
  });

  test('rounding keeps 3 decimals', () {
    expect(roundCoord(30.04449), 30.044);
    expect(roundCoord(-0.0006), -0.001);
  });

  test('the nearest place within the radius, places without a fix skipped', () {
    const places = <P>[
      (n: 'home', lat: 30.044, lon: 31.236),
      (n: 'work', lat: 30.050, lon: 31.240),
      (n: 'nofix', lat: null, lon: null),
    ];
    final near = nearestPlace<P>(places, 30.0445, 31.2365,
        latOf: (p) => p.lat, lonOf: (p) => p.lon);
    expect(near!.place.n, 'home');
    expect(nearestPlace<P>(places, 30.2, 31.5,
        latOf: (p) => p.lat, lonOf: (p) => p.lon), isNull);
  });

  test('the radius follows a coarse fix, within 150 m to 3 km', () {
    expect(recognitionRadius(null), 150);
    expect(recognitionRadius(20), 150);
    expect(recognitionRadius(900), 900);
    expect(recognitionRadius(9000), 3000);
  });

  test('unknown names fall back', () {
    expect(byName(QiblaPlaceKind.values, 'mosque', QiblaPlaceKind.other),
        QiblaPlaceKind.mosque);
    expect(byName(QiblaRoomKind.values, 'garage', QiblaRoomKind.other),
        QiblaRoomKind.other);
  });
}
```

- [ ] **Step 2: Run them and see them fail**: `flutter test test/features/prayer/qibla_places_domain_test.dart` (missing file).

- [ ] **Step 3: Implement**

```dart
// lib/features/prayer/domain/qibla_places.dart
import 'dart:math' as math;

import 'qibla.dart' show earthRadiusKm;

/// «أماكني»: what a saved place is.
enum QiblaPlaceKind { home, work, mosque, family, study, travel, other }

/// What a room of a place is.
enum QiblaRoomKind { living, kids, bedroom, hall, office, other }

/// «ليس الآن» keeps the suggestion away from a spot this long.
const qiblaSnoozeDays = 30;

/// The longest written mark («القبلة ناحية الشباك»).
const qiblaMarkMax = 80;

T byName<T extends Enum>(List<T> values, String name, T fallback) =>
    values.where((v) => v.name == name).firstOrNull ?? fallback;

double _rad(double d) => d * math.pi / 180;

/// Great-circle distance in metres (haversine).
double distanceMeters(double lat1, double lon1, double lat2, double lon2) {
  final dp = _rad(lat2 - lat1), dl = _rad(lon2 - lon1);
  final a = math.pow(math.sin(dp / 2), 2) +
      math.cos(_rad(lat1)) * math.cos(_rad(lat2)) * math.pow(math.sin(dl / 2), 2);
  return 2 * earthRadiusKm * 1000 * math.asin(math.sqrt(a));
}

/// About 100 m: what is kept of a location.
double roundCoord(double v) => (v * 1000).round() / 1000;

/// How far a saved place still counts as «here», for a fix of [accuracy]
/// metres: 150 m, or the fix's own error when larger (an approximate
/// location), at most 3 km.
double recognitionRadius(double? accuracy) =>
    math.max(150.0, accuracy ?? 0).clamp(150.0, 3000.0);

/// The nearest of [places] to (lat, lon) within [radius] metres.
({T place, double meters})? nearestPlace<T>(
  Iterable<T> places,
  double lat,
  double lon, {
  required double? Function(T) latOf,
  required double? Function(T) lonOf,
  double radius = 150,
}) {
  ({T place, double meters})? best;
  for (final p in places) {
    final a = latOf(p), b = lonOf(p);
    if (a == null || b == null) continue;
    final d = distanceMeters(lat, lon, a, b);
    if (d <= radius && (best == null || d < best.meters)) {
      best = (place: p, meters: d);
    }
  }
  return best;
}
```

- [ ] **Step 4: Run and pass**, then **Step 5: Commit**: `feat(qibla): place kinds, distance and nearest-place helpers`

### Task 3: Repository

**Files:**
- Create: `lib/features/prayer/data/qibla_places_repository.dart`
- Test: `test/features/prayer/qibla_places_repository_test.dart`

**Interfaces:**
- Consumes: Task 1 tables, Task 2 helpers, `userDatabaseProvider` (`lib/features/mushaf/mushaf_providers.dart`), `sharedPreferencesProvider`, `getApplicationSupportDirectory`.
- Produces:
  - `class QiblaPlace { QiblaPlaceRow row; List<QiblaSpotRow> spots; QiblaPlaceKind get kind; }`
  - `class QiblaPlacesRepository(UserDatabase db, SharedPreferences prefs, Directory photoDir)`, with these methods:
    - `Stream<List<QiblaPlace>> watch()`: not deleted, newest first; spots sorted by `createdAt`
    - `Future<String> addPlace(QiblaPlaceKind kind, String name, {double? lat, double? lon})`: returns the uuid; coordinates rounded
    - `Future<void> editPlace(String uuid, {String? name, QiblaPlaceKind? kind})`
    - `Future<void> deletePlace(String uuid)`: its spots too, their photos queued for cloud deletion
    - `Future<String> addSpot(String place, QiblaRoomKind kind, String name, {double? bearing, double? accuracy})`
    - `Future<void> editSpot(String uuid, {String? name, QiblaRoomKind? kind, String? mark})`: mark trimmed to `qiblaMarkMax`
    - `Future<void> setPhoto(String spot, Uint8List jpeg)`: writes `<newId>.jpg`, removes and queues the old one
    - `Future<void> deleteSpot(String uuid)`
    - `File photoFile(String id)`
    - `bool snoozed(double lat, double lon, DateTime now)` and `Future<void> snooze(double lat, double lon, DateTime now)`: stored in prefs key `qibla.snooze.v1` as a JSON list `[{lat, lon, until}]`; within 150 m counts; expired entries dropped
    - `List<String> pendingCloudDeletes()` and `Future<void> clearPendingCloudDeletes(Iterable<String> ids)`: prefs key `qibla.photoDeletes.v1`
  - `final qiblaPlacesRepositoryProvider` (FutureProvider, because the photo dir is async) and `final qiblaPlacesProvider` (StreamProvider of `watch()`)

Deletes are hard deletes (the sync journal records the tombstone), the same as the other uuid tables' local deletes.

- [ ] **Step 1: Failing tests** cover:
  1. Add a place and two rooms; `watch()` emits them.
  2. Coordinates come out rounded.
  3. `editSpot` trims the mark to 80 characters.
  4. `setPhoto` writes a file, and replacing it deletes the old file and queues it.
  5. `deletePlace` removes the rooms and queues their photos.
  6. Snooze within 150 m holds, does not hold 1 km away, and expires after 30 days.

The tests use `UserDatabase(NativeDatabase.memory())`, `SharedPreferences.setMockInitialValues({})` and `Directory.systemTemp.createTempSync('qibla')`.

- [ ] **Step 2: Fail.** **Step 3: Implement** following `PrayerLogRepository` (`lib/features/prayer/data/prayer_log_repository.dart`) for the drift style, and use `newUuid()` from `habit_tables.dart` for photo ids. **Step 4: Pass.** **Step 5: Commit**: `feat(qibla): places repository with rooms, photos and snooze`

### Task 4: `locate` with `ask` and `precise`, and fine location on Android

**Files:**
- Modify: `lib/features/prayer/services/prayer_native.dart:106-115`
- Modify: `android/app/src/main/AndroidManifest.xml:39`
- Modify: `android/app/src/main/kotlin/app/tibyan/tibyan/PrayerNative.kt` (`locate`)
- Modify: `ios/Runner/AppDelegate.swift:656-700` (`locate`)
- Modify: `macos/Runner/MainFlutterWindow.swift:186` (accept and ignore the flags)
- Update test fakes that override `locate`: `git grep -n "locate()" test`

**Interfaces:**
- Produces: `Future<({double lat, double lon, double? accuracy})?> locate({bool ask = true, bool precise = false})`
  - The native argument map is `{'ask': bool, 'precise': bool}`; the reply map gains `accuracy` (metres) when known.
  - Existing callers (`locateMe`) keep working, because the record only gains a field.
- **Android:**
  - Manifest adds `<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>` next to COARSE.
  - With `ask=false` and no permission, reply `null` without prompting.
  - With `precise=true`, request FINE plus COARSE, and use the `GPS_PROVIDER` when FINE is granted.
  - Reply with `accuracy` from `Location.accuracy`.
- **iOS:**
  - With `ask=false` and status `.notDetermined`, `.denied` or `.restricted`, reply `nil`.
  - Use `kCLLocationAccuracyNearestTenMeters` when `precise`.
  - Reply with `horizontalAccuracy`.

- [ ] **Step 1:** Write a Dart unit test with a mocked `MethodChannel` (`TestDefaultBinaryMessengerBinding`) that checks the arguments sent and that `accuracy` is parsed. Make it fail, implement, and pass.
- [ ] **Step 2:** Make the native changes. They are compile-checked by CI's `native.yml` on push. That is a compile check, not a store build.
- [ ] **Step 3: Commit**: `feat(qibla): precise, prompt-free location fix for qibla places`

### Task 5: Strings, kind labels and icons, the «أماكني» card

**Files:**
- Modify: `lib/l10n/app_ar.arb`, `lib/l10n/app_en.arb`. Add the keys below (MSA, ar / en), then run `flutter gen-l10n`.
- Create: `lib/features/prayer/presentation/qibla_places_widgets.dart`
- Test: `test/features/prayer/qibla_places_widgets_test.dart`

**Keys:**

| Key | Arabic | English |
|---|---|---|
| `qiblaPlacesTitle` | «أماكني» | My places |
| `qiblaPlacesCount` (`{n}`) | «{n} من الأماكن المحفوظة» | {n} saved places |
| `qiblaPlacesEmpty` | «احفظ اتجاه القبلة في بيتك وعملك لتعود إليه بسهولة» | Save the qibla at home and at work to find it easily |
| `qiblaSaveAsk` | «احفظ هذا الاتجاه؟» | Save this direction? |
| `qiblaSave` | «احفظ» | Save |
| `qiblaNotNow` | «ليس الآن» | Not now |
| `qiblaHere` (`{place}`) | «أنت في: {place}» | You're at: {place} |
| `qiblaAddRoom` | «أضف غرفة» | Add a room |
| `qiblaTakePhoto` | «التقط صورة» | Take a photo |
| `qiblaRetakePhoto` | «أعد التقاط الصورة» | Retake the photo |
| `qiblaShare` | «مشاركة» | Share |
| `qiblaMarkHint` | «مثال: القبلة ناحية الشباك» | e.g. the qibla is toward the window |
| `qiblaMark` | «علامة مكتوبة» | Written mark |
| `qiblaRename` | «إعادة التسمية» | Rename |
| `qiblaDelete` | «حذف» | Delete |
| `qiblaDeleteAsk` (`{name}`) | «حذف {name}؟» | Delete {name}? |
| `qiblaSavedAt` (`{date}`) | «حُفظ في {date}» | Saved on {date} |
| `qiblaAccuracy` (`{deg}`) | «دقة البوصلة ±{deg}°» | Compass accuracy ±{deg}° |
| `qiblaPhotoMissing` | «الصورة لم تصل بعد من جهازك الآخر» | The photo hasn't arrived from your other device yet |

**Place kinds:**

| Key | Arabic | English |
|---|---|---|
| `qiblaKindHome` | «المنزل» | Home |
| `qiblaKindWork` | «العمل» | Work |
| `qiblaKindMosque` | «مسجد أو مصلّى» | Mosque |
| `qiblaKindFamily` | «بيت العائلة» | Family home |
| `qiblaKindStudy` | «الجامعة أو المدرسة» | School |
| `qiblaKindTravel` | «فندق أو سفر» | Hotel or trip |
| `qiblaKindOther` | «مكان غير معلوم» | Unknown place |

**Room kinds:**

| Key | Arabic | English |
|---|---|---|
| `qiblaRoomLiving` | «غرفة المعيشة» | Living room |
| `qiblaRoomKids` | «غرفة الأطفال» | Kids' room |
| `qiblaRoomBedroom` | «غرفة النوم» | Bedroom |
| `qiblaRoomHall` | «الصالة» | Hall |
| `qiblaRoomOffice` | «المكتب» | Office |
| `qiblaRoomOther` | «غرفة أخرى» | Other room |

**Interfaces:**
- Produces:
  - `String placeKindLabel(AppLocalizations l, QiblaPlaceKind k)` and `IconData placeKindIcon(QiblaPlaceKind k)`. Icons: home → `Icons.home_outlined`, work → `Icons.work_outline`, mosque → `Icons.mosque_outlined`, family → `Icons.family_restroom`, study → `Icons.school_outlined`, travel → `Icons.luggage_outlined`, other → `Icons.place_outlined`.
  - `String roomKindLabel(AppLocalizations l, QiblaRoomKind k)` and `IconData roomKindIcon(QiblaRoomKind k)`. Icons: living → `Icons.weekend_outlined`, kids → `Icons.child_care`, bedroom → `Icons.bed_outlined`, hall → `Icons.chair_outlined`, office → `Icons.desk`, other → `Icons.meeting_room_outlined`.
  - `class QiblaPlacesCard extends ConsumerWidget` (key `qibla-places-card`): a Card with the icon `Icons.bookmarks_outlined`, the title «أماكني», a subtitle (count, or the empty line) and a chevron. Tapping it does `context.push('/qibla/places')`.

- [ ] **Step 1:** Widget test: the card shows «أماكني» and «٢ من الأماكن المحفوظة» with two places, and the empty line with none. Tapping it pushes the route; check with a `GoRouter` that has a stub `/qibla/places`. Make it fail.
- [ ] **Step 2:** Implement. Pass.
- [ ] **Step 3: Commit**: `feat(qibla): «أماكني» card, place and room kinds`

### Task 6: The «أماكني» screen (places, rooms, marks, edit, delete)

**Files:**
- Create: `lib/features/prayer/presentation/qibla_places_screen.dart`
- Modify: `lib/core/router/app_router.dart`: add `GoRoute(path: 'places', builder: (_, _) => const LookTheme(child: QiblaPlacesScreen()))` under the existing qibla route (find it with `git grep -n "QiblaScreen(" lib/core/router`)
- Test: `test/features/prayer/qibla_places_screen_test.dart`

**Behaviour:**
- **List:** each place's tile has its kind icon, name and room count, and opens the place sheet.
- **Place sheet:**
  - rooms as tiles with kind icon, name, and a mark or photo thumbnail
  - «أضف غرفة», which shows the room kind chips and then a name field prefilled with the label
  - rename, a kind chooser and delete (with confirm)
- **Room view** (`QiblaRoomView`):
  - the photo full width if any (local file, else «الصورة لم تصل بعد…»), the mark, `qiblaSavedAt`, and the bearing and accuracy
  - actions:
    - «التقط صورة» / «أعد التقاط الصورة», on phones only; this pops back to the qibla screen with a capture target (Task 8)
    - «مشاركة» when there is a photo (Task 9)
    - edit the mark (`maxLength: 80`)
    - rename, delete

- [ ] **Step 1:** Widget tests with a fake repository that overrides `qiblaPlacesProvider` and the repository provider:
  1. The list shows places.
  2. Adding a room calls `addSpot` with the kind and name.
  3. Editing the mark trims to 80.
  4. Delete asks, then calls `deletePlace`.
  5. A room with a mark shows it; one with neither photo nor mark shows the bearing only.
- [ ] **Step 2:** Implement. Pass. **Step 3: Commit**: `feat(qibla): «أماكني» screen with rooms and written marks`

### Task 7: Suggestion card, recognition strip, card in the qibla screen

**Files:**
- Modify: `lib/features/prayer/presentation/qibla_screen.dart` (`_celebrate`, `initState`, `build` children)
- Modify: `lib/features/prayer/presentation/qibla_places_widgets.dart`: add `QiblaSaveCard` (key `qibla-save-card`) and `QiblaHereStrip` (key `qibla-here`)
- Test: `test/features/prayer/qibla_screen_test.dart` (extend; it already drives `QiblaScreen` with `readings:`)

**Behaviour:**
- **On mobile `initState`:** `locate(ask: false, precise: true)`, once. With a fix, `_here` = the nearest place within `recognitionRadius(fix.accuracy)`.
- **`_celebrate()`:** when `!_desktop && _here == null && !_suggestDismissed` and the spot is not snoozed (or there is no fix), show `QiblaSaveCard` under the guide banner. It holds the place-kind chips (home is selected first), «احفظ» and «ليس الآن».
- **«احفظ»:**
  1. `locate(ask: true, precise: true)`
  2. `addPlace(kind, label, lat, lon)`, or with null coordinates if refused
  3. `addSpot(place, QiblaRoomKind.other, roomLabel, bearing: qiblaBearing(...), accuracy: _accuracy)`
  4. hide the card
  5. open that place's sheet on «أضف غرفة», so the reader names the room and adds a photo or mark
- **«ليس الآن»:** `snooze(fix)` when there is a fix; hide the card for this visit either way.
- **`QiblaHereStrip`:** shown when `_here != null`. It says «أنت في: {name}», with the rooms as chips; tapping one opens the room view.
- **`QiblaPlacesCard`:** always last in the children on mobile and Mac, while a qibla place is set. It is hidden on Windows and Linux.

- [ ] **Step 1:** Tests use a fake `PrayerNative` whose `locate` returns a fix, and a fake repository:
  1. After alignment with no saved place, the save card shows; «احفظ» calls `addPlace` and `addSpot`.
  2. «ليس الآن» calls `snooze` and hides the card.
  3. With a saved place 50 m away, the strip shows «أنت في: المنزل» and no card.
  4. The «أماكني» card is present.
  5. With `desktop: true` on Windows, there is no card (use `debugDefaultTargetPlatformOverride`).
- [ ] **Step 2:** Implement. Pass. **Step 3: Commit**: `feat(qibla): suggest saving, recognise the place, «أماكني» card`

## Phase 2: photo capture and sharing

### Task 8: Compose and save the photo from the camera view

**Files:**
- Modify: `pubspec.yaml`: add `image:` with the version already in `pubspec.lock` as a direct dependency.
- Create: `lib/features/prayer/data/qibla_photo.dart`
- Modify: `lib/features/prayer/presentation/qibla_camera.dart`: an optional `onCapture` callback and a «التقط صورة» FilledButton (key `qibla-capture`) shown when set. `_GroundPainter` becomes public (`QiblaGroundPainter`) so it can be reused.
- Modify: `qibla_screen.dart`:
  - accepts `captureFor` (a spot uuid, passed as `/qibla?capture=<uuid>`)
  - opens the camera view at once when set
  - on capture, calls `repo.setPhoto(spot, jpeg)`, then pops back to «أماكني»
- Test: `test/features/prayer/qibla_photo_test.dart`

**Interfaces:**
- Produces: `Future<Uint8List> composeQiblaPhoto(Uint8List cameraJpeg, {required double turn, required bool aligned, required Color line, required String footer})`. It:
  - decodes with `ui.instantiateImageCodec(targetWidth/targetHeight)` to a longest side of 1280
  - draws the picture
  - draws `QiblaGroundPainter` and a Kaaba disc at `kaabaInView(turn)` (the plate and ring as `KaabaBadge` draws them, painted directly)
  - draws a footer band: semi-black, 56 px, the white `footer` text in the app's UI font through `TextPainter`, with no font change
  - reads the raw RGBA through `toByteData(rawRgba)`, then `img.encodeJpg(img.Image.fromBytes(..., numChannels: 4), quality: 70)`

- [ ] **Step 1:** Test: compose a 2000×1500 generated JPEG. The output decodes as a JPEG whose longest side is 1280, and it is under 400 KB. With `turn = 0`, the centre-bottom pixel is the line colour within tolerance. Make it fail.
- [ ] **Step 2:** Implement. Pass.
- [ ] **Step 3:** Widget test: with `onCapture` set, the capture button shows. The camera itself cannot run in tests, so test the button with the `_Cam.ready` state forced through a `@visibleForTesting` constructor flag. If that is impractical, test the room view's «التقط صورة» navigation instead.
- [ ] **Step 4: Commit**: `feat(qibla): take the room's qibla photo with its overlay`

### Task 9: Share the photo

**Files:** modify `qibla_places_screen.dart`; test in `qibla_places_screen_test.dart`.

**Interfaces:** `Future<void> shareQiblaPhoto(File f, String caption)`, a thin wrapper around `SharePlus.instance.share(ShareParams(files: [XFile(f.path)], text: caption))`. The caption is «القبلة في {room} · {place}». It is injectable for tests through a provider, `qiblaShareProvider`.

- [ ] **Step 1:** Test: «مشاركة» calls the injected share with the photo path and the caption. Fail, implement, pass.
- [ ] **Step 2: Commit**: `feat(qibla): share a room's qibla photo`

## Phase 3: photo sync

### Task 10: `CloudStore` file calls

**Files:**
- Modify: `lib/core/sync/cloud/cloud_store.dart`: the interface and `MemoryCloudStore`
- Modify: `lib/core/sync/cloud/google_drive_store.dart`
- Modify: `lib/core/sync/cloud/icloud_store.dart`
- Modify: `ios/Runner/AppDelegate.swift` (`ICloudSyncChannel`) and `macos/Runner/MainFlutterWindow.swift` (its copy)
- Test: `test/core/cloud_store_files_test.dart` and the existing `test/core/cloud_sync_test.dart`

**Interfaces:**
- Produces, on `CloudStore`:
  - `Future<Set<String>> listFiles(String folder)` gives the names inside `folder`, e.g. `{'ab12.jpg'}`
  - `Future<void> writeFile(String folder, String name, Uint8List bytes)`
  - `Future<Uint8List?> readFile(String folder, String name)`, which is null when absent or not yet downloaded
  - `Future<void> deleteFile(String folder, String name)`
- **`MemoryCloudStore`:** a `Map<String, Uint8List> blobs` keyed by `'$folder/$name'`.
- **Drive:**
  - files live in `appDataFolder`, named `'$folder/$name'` (Drive names may hold a slash)
  - `_list()` gets a `q` filter
  - `readAll()` now reads only names that start with `tibyan-sync-` and end with `.json`; test this with a fake `http.Client`
  - `writeFile` is a multipart upload with `image/jpeg`
  - `readFile` uses `alt=media`
  - `deleteFile` is a DELETE by id
- **iCloud (Swift, iOS and macOS alike):**
  - methods `listFiles`, `writeFile` (`FlutterStandardTypedData` bytes), `readFile` and `deleteFile`, inside `Sync/<folder>/`
  - `folder` must be `qibla` and `name` must match `^[0-9a-f-]{36}\.jpg$`, else `badArguments`
  - writes are coordinated like `write`
  - a placeholder file that is not downloaded yet triggers `startDownloadingUbiquitousItem` and returns nil
  - `readAll` already skips non-sync names, and `deleteAll` removes the subfolder with everything else

- [ ] **Step 1:** Failing tests:
  1. Memory store round trip.
  2. Drive `readAll` ignores `qibla/x.jpg`.
  3. Drive `writeFile` sends a multipart body with the `image/jpeg` part and the `qibla/x.jpg` name.
- [ ] **Step 2:** Implement the Dart side. Pass. Add the Swift side; it is compile-checked by `native.yml` on push.
- [ ] **Step 3: Commit**: `feat(sync): cloud file calls for photos (iCloud, Google Drive)`

### Task 11: Photo sync and the hook

**Files:**
- Create: `lib/features/prayer/data/qibla_photo_sync.dart`
- Modify: `lib/features/sync/sync_controller.dart` (`_syncOnce`, after `_afterApply`)
- Modify: `qibla_places_screen.dart`: the room view fetches a missing photo on open
- Test: `test/features/prayer/qibla_photo_sync_test.dart`

**Interfaces:**
- Produces:
  - `class QiblaPhotoSync(CloudStore store, QiblaPlacesRepository repo)`
  - `Future<void> run()`:
    1. List `qibla`.
    2. Upload every local photo file referenced by a spot and missing in the cloud.
    3. Delete `repo.pendingCloudDeletes()` from the cloud, then clear them.
  - **Never** delete cloud photos that are only unknown here. Another device's new room may not have arrived yet.
  - `Future<File?> fetch(String photoId)`: read from the cloud, write locally, return the file; null when absent
  - `final qiblaPhotoSyncProvider = Provider<QiblaPhotoSync?>`: null without a store or with sync off
- **Hook:** in `_syncOnce`, after `_afterApply`:

```dart
      try {
        final repo = await ref.read(qiblaPlacesRepositoryProvider.future);
        await QiblaPhotoSync(store, repo).run();
      } on Object catch (e) {
        debugPrint('qibla photos: $e'); // the records synced; photos next time
      }
```

- [ ] **Step 1:** Failing tests with `MemoryCloudStore` and an in-memory repository:
  1. A local photo uploads once; a second run uploads nothing.
  2. A pending delete removes the cloud file and clears the queue.
  3. An unknown cloud photo is left alone.
  4. `fetch` writes the local file.
- [ ] **Step 2:** Implement. Pass.
- [ ] **Step 3:** Run `flutter test test/features/sync test/core/cloud_sync_test.dart` (the hook must not break record sync).
- [ ] **Step 4: Commit**: `feat(qibla): sync room photos after the records`

### Task 12: Docs and the whole suite

- [ ] Update `docs/SYNC.md` («ما يتزامن»): qibla places, rooms and photos, and their cloud folder.
- [ ] Add a line to `docs/BACKLOG.md` or the release notes draft, if the repo keeps one for unreleased work (`ls docs/release-notes`).
- [ ] Run `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze` and the full `flutter test`, under the heavy lock.
- [ ] Open a PR from `feat/qibla-places` with the spec and plan links. It is **not merged** until Ahmed's device test, which covers:
  - compass and camera on iPhone and Android
  - the precise-location prompt on «احفظ»
  - sync between iPhone and Mac, and between two Android devices

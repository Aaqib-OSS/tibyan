import '../mushaf/presentation/source_names.dart';

/// The credit keys of the streamed audio and the optional English tafsir
/// pack. Their wording lives in one place, [sourceText] (source_names.dart),
/// with every other source of the app; the indexes and the pack name their
/// key (`source`), so what plays or shows always carries its own line.
abstract final class ContentSources {
  /// Nuqayah's tafsir recordings (MISSING_DATA ن6، إ9): their condition is
  /// no ads and no profit, which the line says.
  static const nuqayahTafsirAudio = 'nuqayah-tafsir-audio';

  /// QuranEnc's english_rwwad verse audio (ن13، إ12).
  static const quranEncRwwadAudio = 'quranenc-english-rwwad-audio';

  /// QuranEnc's english_mokhtasar text (ن12، إ12).
  static const quranEncMokhtasar = 'quranenc-english-mokhtasar';

  /// The classical tafsir packs built from the Quranpedia dumps.
  static const quranpedia = 'quranpedia';

  /// «الجامع الوجيز» (CC BY-ND 4.0).
  static const jamiWajiz = 'jami_wajiz';

  /// QuranEnc as a whole (a translation not yet given its own key).
  static const quranEnc = 'quranenc';

  /// HadeethEnc.com (not used yet).
  static const hadeethEnc = 'hadeethenc';

  /// IslamHouse.com (not used yet): pair with [islamHouseCredit].
  static const islamHouse = 'islamhouse';
}

/// The credit line of [key] in [languageCode] (Arabic for `ar`, else
/// English), with the [version] when the source has one: in the place the
/// line gives it (QuranEnc: source, name, version, publishing body), else
/// appended unless the line already names it. A key with no wording gives
/// the key itself, so a line is never missing.
String contentCredit(String key, String languageCode, {String? version}) =>
    creditLine(key, languageCode, version: version) ?? key;

/// The IslamHouse line for one material, with its page link
/// («المصدر: IslamHouse.com» + the material's page).
String islamHouseCredit(String languageCode, String materialUrl) =>
    creditLine(ContentSources.islamHouse, languageCode, link: materialUrl) ??
    materialUrl;

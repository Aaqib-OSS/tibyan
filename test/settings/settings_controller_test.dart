import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tibyan/core/settings/app_settings.dart';
import 'package:tibyan/core/settings/settings_controller.dart';
import 'package:tibyan/core/theme/app_theme.dart';
import 'package:tibyan/core/theme/theme_registry.dart';
import 'package:tibyan/core/theme/theme_tokens.dart';
import 'package:tibyan/features/audio/verse_queue.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> containerWith(Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    final registry = await ThemeRegistry.load(rootBundle);
    final sp = await SharedPreferences.getInstance();
    return ProviderContainer(
      overrides: [
        themeRegistryProvider.overrideWithValue(registry),
        sharedPreferencesProvider.overrideWithValue(sp),
      ],
    );
  }

  test('defaults: Arabic, Simple (no frame), Light, Changa, 16-point rosette, crash reports off', () async {
    final c = await containerWith({});
    final s = c.read(settingsProvider);
    expect(s.styleId, 'simple');
    expect(s.mode, ModeSetting.light);
    expect(s.uiFont, UiFont.changa);
    expect(s.markerStyle, MarkerStyle.rosette16);
    expect(s.markerTint, isNull);
    expect(s.crashReportsOptIn, isFalse);
    // Arabic whatever the device's language.
    expect(s.language, LanguageSetting.ar);
    expect(s.locale, const Locale('ar'));
  });

  test(
    'an existing reader keeps the Zakhrafa frame; a choice is kept',
    () async {
      final old = await containerWith({'settings.onboardingDone': true});
      expect(old.read(settingsProvider).styleId, 'zakhrafa');
      final chose = await containerWith({
        'settings.onboardingDone': true,
        'settings.style': 'seljuk',
      });
      expect(chose.read(settingsProvider).styleId, 'seljuk');
    },
  );

  group('page turn default', () {
    test('a new install turns pages the normal way', () async {
      final c = await containerWith({});
      expect(c.read(settingsProvider).pageTurn, PageTurn.normal);
      // Finishing the first run later does not bring the old default back.
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('settings.onboardingDone', true);
      final again = await containerWith({
        for (final k in sp.getKeys()) k: sp.get(k)!,
      });
      expect(again.read(settingsProvider).pageTurn, PageTurn.normal);
    });

    test('an existing reader keeps the fold they were reading with', () async {
      final c = await containerWith({'settings.onboardingDone': true});
      expect(c.read(settingsProvider).pageTurn, PageTurn.fold);
    });

    test('a stored choice is never overridden', () async {
      for (final turn in PageTurn.values) {
        final c = await containerWith({
          'settings.onboardingDone': true,
          'settings.pageTurn': turn.name,
        });
        expect(c.read(settingsProvider).pageTurn, turn);
      }
    });
  });

  test(
    'phone landscape: fit to width by default, the choice persists',
    () async {
      final c = await containerWith({});
      expect(c.read(settingsProvider).landscapeFit, LandscapeFit.width);
      await c
          .read(settingsProvider.notifier)
          .setLandscapeFit(LandscapeFit.page);
      expect(c.read(settingsProvider).landscapeFit, LandscapeFit.page);
      final sp = await SharedPreferences.getInstance();
      expect(sp.getString('settings.landscapeFit'), 'page');
      final again = await containerWith({'settings.landscapeFit': 'page'});
      expect(again.read(settingsProvider).landscapeFit, LandscapeFit.page);
      final bad = await containerWith({'settings.landscapeFit': 'nope'});
      expect(bad.read(settingsProvider).landscapeFit, LandscapeFit.width);
    },
  );

  test('changes are saved and restored', () async {
    final c = await containerWith({});
    final ctrl = c.read(settingsProvider.notifier);
    await ctrl.setStyle('zakhrafa');
    await ctrl.setMode(ModeSetting.white);
    await ctrl.setUiFont(UiFont.kfgqpcAn);
    await ctrl.setLanguage(LanguageSetting.en);

    final sp = await SharedPreferences.getInstance();
    final restored = await containerWith({
      for (final k in sp.getKeys()) k: sp.get(k)!,
    });
    final s = restored.read(settingsProvider);
    expect(s.styleId, 'zakhrafa');
    expect(s.mode, ModeSetting.white);
    expect(s.uiFont, UiFont.kfgqpcAn);
    expect(s.locale, const Locale('en'));
  });

  test('Arabic tafsirs show and translations hide by default', () async {
    expect(
      commentaryDefaultShown(
        kind: 'translation',
        contentLanguageCode: 'en',
        languageCode: 'ar',
      ),
      isFalse,
    );
    expect(
      commentaryDefaultShown(
        kind: 'translation',
        contentLanguageCode: 'en',
        languageCode: 'en',
      ),
      isFalse,
    );
    expect(
      commentaryDefaultShown(
        kind: 'tafsir',
        contentLanguageCode: 'en',
        languageCode: 'en',
      ),
      isFalse,
    );
    expect(
      commentaryDefaultShown(
        kind: 'translation',
        contentLanguageCode: 'ar',
        languageCode: 'en',
      ),
      isFalse,
    );
    expect(
      commentaryDefaultShown(
        kind: 'tafsir',
        contentLanguageCode: 'ar',
        languageCode: 'en',
      ),
      isTrue,
    );
    expect(
      commentaryDefaultShown(
        kind: 'translation',
        contentLanguageCode: '',
        languageCode: 'en',
      ),
      isFalse,
    );
    expect(
      commentaryDefaultShown(
        kind: 'translation',
        contentLanguageCode: 'ur',
        languageCode: 'en',
      ),
      isFalse,
    );
    final c = await containerWith({});
    final controller = c.read(settingsProvider.notifier);
    await controller.setCommentaryShown(42, true);
    expect(
      c.read(settingsProvider).isCommentaryShown(42, defaultShown: false),
      isTrue,
    );
    final sp = await SharedPreferences.getInstance();
    final restored = await containerWith({
      for (final k in sp.getKeys()) k: sp.get(k)!,
    });
    expect(
      restored
          .read(settingsProvider)
          .isCommentaryShown(42, defaultShown: false),
      isTrue,
    );
    await controller.setCommentaryShown(42, false);
    expect(
      c.read(settingsProvider).isCommentaryShown(42, defaultShown: true),
      isFalse,
    );
  });

  test('hidden tafsir packs and book tafsirs persist', () async {
    final c = await containerWith({});
    expect(c.read(settingsProvider).hiddenBookTafsirs, isEmpty);
    await c
        .read(settingsProvider.notifier)
        .setBookTafsirShown('pack:tafsir-qp-4', false);
    final sp = await SharedPreferences.getInstance();
    final restored = await containerWith({
      for (final k in sp.getKeys()) k: sp.get(k)!,
    });
    expect(
      restored.read(settingsProvider).hiddenBookTafsirs,
      contains('pack:tafsir-qp-4'),
    );
    await restored
        .read(settingsProvider.notifier)
        .setBookTafsirShown('pack:tafsir-qp-4', true);
    expect(restored.read(settingsProvider).hiddenBookTafsirs, isEmpty);
  });

  test(
    'English tafsir visibility override is saved across locale changes',
    () async {
      final c = await containerWith({});
      final controller = c.read(settingsProvider.notifier);
      expect(c.read(settingsProvider).isEnglishTafsirShown('ar'), isFalse);
      expect(c.read(settingsProvider).isEnglishTafsirShown('en'), isFalse);

      await controller.setEnglishTafsirShown(true);
      await controller.setUnderVerse([7]);
      await controller.setLanguage(LanguageSetting.en);
      expect(c.read(settingsProvider).isEnglishTafsirShown('ar'), isTrue);
      expect(c.read(settingsProvider).underVerse, [7]);

      final sp = await SharedPreferences.getInstance();
      final restored = await containerWith({
        for (final k in sp.getKeys()) k: sp.get(k)!,
      });
      expect(
        restored.read(settingsProvider).isEnglishTafsirShown('ar'),
        isTrue,
      );
      expect(restored.read(settingsProvider).underVerse, [7]);
    },
  );

  test(
    'translation audio default follows language until explicitly chosen',
    () async {
      expect(
        defaultTranslationAudioEnabled(
          LanguageSetting.system,
          systemLanguageCode: 'en',
        ),
        isTrue,
      );
      expect(
        defaultTranslationAudioEnabled(
          LanguageSetting.system,
          systemLanguageCode: 'ar',
        ),
        isFalse,
      );
      final c = await containerWith({});
      final controller = c.read(settingsProvider.notifier);
      expect(c.read(translationAudioChoiceProvider), isFalse);

      await controller.setLanguage(LanguageSetting.en);
      expect(c.read(translationAudioChoiceProvider), isTrue);

      c.read(translationAudioChoiceProvider.notifier).set(false);
      await controller.setLanguage(LanguageSetting.ar);
      await controller.setLanguage(LanguageSetting.en);
      expect(c.read(translationAudioChoiceProvider), isFalse);
    },
  );

  test(
    'a new theme brings its own marker shape over an earlier choice',
    () async {
      final c = await containerWith({});
      final ctrl = c.read(settingsProvider.notifier);
      await ctrl.setMarkerStyle(MarkerStyle.rosette7);
      await ctrl.setStyle('mamluk');
      expect(c.read(settingsProvider).markerStyle, MarkerStyle.theme);
      // The reader can still choose another shape afterwards, and keeps it.
      await ctrl.setMarkerStyle(MarkerStyle.traditional);
      await ctrl.setStyle('mamluk');
      expect(c.read(settingsProvider).markerStyle, MarkerStyle.traditional);
      // Back to Zakhrafa: its rosette, also after a restart.
      await ctrl.setStyle('zakhrafa');
      expect(c.read(settingsProvider).markerStyle, MarkerStyle.rosette16);
      final sp = await SharedPreferences.getInstance();
      final restored = await containerWith({
        for (final k in sp.getKeys()) k: sp.get(k)!,
      });
      expect(
        restored.read(settingsProvider).markerStyle,
        MarkerStyle.rosette16,
      );
    },
  );

  test('unknown stored style falls back to the default', () async {
    final c = await containerWith({'settings.style': 'removed-style'});
    expect(c.read(settingsProvider).styleId, 'simple');
  });

  test('a removed style and frame from an older version load safely', () async {
    final c = await containerWith({
      'settings.style': 'royal',
      'settings.frameDesign': 'ottoman',
      'settings.mode': 'no-such-mode',
    });
    final s = c.read(settingsProvider);
    expect(s.styleId, 'simple');
    expect(s.mode, ModeSetting.light);
    expect(c.read(themeRegistryProvider).byId('royal').id, 'simple');
  });

  test('bright white: resolves, counts as light, pure white', () async {
    const s = AppSettings(styleId: 'zakhrafa', mode: ModeSetting.white);
    final mode = s.resolveMode(Brightness.dark);
    expect(mode, ThemeModeId.white);
    expect(mode.isLight, isTrue);
    expect(ThemeModeId.light.isLight, isTrue);
    expect(ThemeModeId.night.isLight, isFalse);
    expect(ThemeModeId.black.isLight, isFalse);
    final c = await containerWith({});
    final style = c.read(themeRegistryProvider).byId('zakhrafa');
    final t = style.modes[ThemeModeId.white]!;
    expect(t.bg, const Color(0xFFFFFFFF));
    expect(t.paper, const Color(0xFFFFFFFF));
    final theme = buildTheme(style: style, mode: mode, uiFont: UiFont.plex);
    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, const Color(0xFFFFFFFF));
  });

  test('system mode: dark device gives Night, never Black', () {
    const s = AppSettings(styleId: 'zakhrafa', mode: ModeSetting.system);
    expect(s.resolveMode(Brightness.dark), ThemeModeId.night);
    expect(s.resolveMode(Brightness.light), ThemeModeId.light);
    expect(
      s.copyWith(mode: ModeSetting.black).resolveMode(Brightness.light),
      ThemeModeId.black,
    );
  });

  test(
    'focus mode and the player style: defaults, saved and restored',
    () async {
      final c = await containerWith({});
      final s = c.read(settingsProvider);
      expect(s.focusMode, isFalse);
      expect(s.focusTools, FocusTools.button);
      expect(s.pageFill, PageFill.lines);
      expect(s.playerStyle, PlayerStyle.auto);
      expect(s.playerPosition, isNull);
      // Focus mode hides the system's own bar until the reader taps; the
      // switch keeps it there instead (off by default).
      expect(s.focusSystemBars, isFalse);
      // Automatic: the normal bar, and the pill in focus mode.
      expect(s.effectivePlayerStyle, PlayerStyle.normal);
      expect(
        s.copyWith(focusMode: true).effectivePlayerStyle,
        PlayerStyle.pill,
      );
      expect(
        s
            .copyWith(focusMode: true, playerStyle: PlayerStyle.normal)
            .effectivePlayerStyle,
        PlayerStyle.normal,
      );

      final ctrl = c.read(settingsProvider.notifier);
      await ctrl.setFocusMode(true);
      await ctrl.setFocusTools(FocusTools.menu);
      await ctrl.setPageFill(PageFill.full);
      await ctrl.setPlayerStyle(PlayerStyle.button);
      await ctrl.setPlayerPosition(const Offset(0.25, 1.4));
      await ctrl.setFocusToolsShown(true);
      await ctrl.setFocusSystemBars(true);
      await ctrl.setAutoScrollSpeed(12);
      final sp = await SharedPreferences.getInstance();
      final restored = await containerWith({
        for (final k in sp.getKeys()) k: sp.get(k)!,
      });
      final r = restored.read(settingsProvider);
      expect(r.focusMode, isTrue);
      expect(r.focusTools, FocusTools.menu);
      expect(r.pageFill, PageFill.full);
      expect(r.playerStyle, PlayerStyle.button);
      // Kept inside the screen.
      expect(r.playerPosition, const Offset(0.25, 1));
      expect(r.focusToolsShown, isTrue);
      expect(r.focusSystemBars, isTrue);
      // Kept within 1–10.
      expect(r.autoScrollSpeed, 10);
    },
  );

  test('sajdah timer: off and 20 seconds by default, kept, within the lengths offered', () async {
    final c = await containerWith({});
    final s = c.read(settingsProvider);
    expect(s.sajdahTimer, isFalse);
    expect(s.sajdahSeconds, 20);

    final ctrl = c.read(settingsProvider.notifier);
    await ctrl.setSajdahTimer(true);
    await ctrl.setSajdahSeconds(45);
    // Not a length offered: ignored.
    await ctrl.setSajdahSeconds(7);
    expect(c.read(settingsProvider).sajdahSeconds, 45);

    final sp = await SharedPreferences.getInstance();
    final restored = await containerWith({
      for (final k in sp.getKeys()) k: sp.get(k)!,
    });
    final r = restored.read(settingsProvider);
    expect(r.sajdahTimer, isTrue);
    expect(r.sajdahSeconds, 45);

    // A stored length that is not offered falls back to the default.
    final odd = await containerWith({'settings.sajdahSeconds': 25});
    expect(odd.read(settingsProvider).sajdahSeconds, 20);
    expect(sajdahTimerLengths, [10, 15, 20, 30, 45, 60]);
  });

  test(
    'the floating player\'s idle visibility is kept, within its range',
    () async {
      final c = await containerWith({});
      expect(
        c.read(settingsProvider).playerIdleOpacity,
        defaultPlayerIdleOpacity,
      );
      await c.read(settingsProvider.notifier).setPlayerIdleOpacity(0.8);
      final again = await containerWith({'settings.playerIdleOpacity': 0.8});
      expect(again.read(settingsProvider).playerIdleOpacity, 0.8);
      await c.read(settingsProvider.notifier).setPlayerIdleOpacity(0.01);
      expect(c.read(settingsProvider).playerIdleOpacity, minPlayerIdleOpacity);
      final odd = await containerWith({'settings.playerIdleOpacity': 5.0});
      expect(odd.read(settingsProvider).playerIdleOpacity, 1.0);
    },
  );
}

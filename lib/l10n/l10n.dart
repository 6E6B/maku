import 'package:flutter/widgets.dart';

import '../playback/subtitles.dart' show playbackLanguageCode;
import 'app_localizations.dart';

export 'app_localizations.dart';

/// The app's translated strings: `context.l10n.settings`.
///
/// Strings live in `lib/l10n/app_en.arb`. Code without a [BuildContext] takes
/// an [AppLocalizations] as a parameter.
extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// A playback language (`playbackLanguages`' keys, or another form of one) by
/// its name in the reader's language. Unknown codes come back as they are.
String playbackLanguageLabel(AppLocalizations l, String code) => switch (playbackLanguageCode(code)) {
  '' => l.languageAutomatic,
  'off' => l.off,
  'eng' => l.languageEnglish,
  'spa' => l.languageSpanish,
  'fra' => l.languageFrench,
  'deu' => l.languageGerman,
  'ita' => l.languageItalian,
  'por' => l.languagePortuguese,
  'jpn' => l.languageJapanese,
  'kor' => l.languageKorean,
  'zho' => l.languageChinese,
  'hin' => l.languageHindi,
  'ara' => l.languageArabic,
  'rus' => l.languageRussian,
  'pol' => l.languagePolish,
  'ukr' => l.languageUkrainian,
  'tur' => l.languageTurkish,
  'nld' => l.languageDutch,
  _ => code,
};

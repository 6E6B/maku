// Searchable index of every setting, used by settings search and the command palette.
part of 'settings.dart';

/// The sections of Settings, in sidebar order.
enum SettingsTab {
  general(TaigaIcons.settings),
  playback(TaigaIcons.playCircle),
  subtitles(TaigaIcons.captions),
  sources(TaigaIcons.plugsConnected),
  library(TaigaIcons.libraryBig),
  about(TaigaIcons.info);

  const SettingsTab(this.icon);
  final IconData icon;

  String label(AppLocalizations l) => switch (this) {
    general => l.settingsTabGeneral,
    playback => l.settingsTabPlayback,
    subtitles => l.settingsTabSubtitles,
    sources => l.settingsTabSources,
    library => l.settingsTabLibrary,
    about => l.settingsTabAbout,
  };
}

/// A setting's text, in the reader's language.
typedef SettingText = String Function(AppLocalizations l);

/// One setting, as search and deep links know it. [label] matches the row;
/// [name] is how it reads out of context ("Size" is "Subtitle size").
///
/// The text is looked up in the reader's language; [keywords] are extra
/// English search terms.
@immutable
class SettingEntry {
  const SettingEntry(this.id, this.tab, this.group, this.label, {SettingText? name, this.keywords = const [], this.available = true})
    : name = name ?? label;

  final String id;
  final SettingsTab tab;
  final SettingText group;
  final SettingText label;
  final SettingText name;
  final List<String> keywords;
  final bool available;

  static final _separator = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

  /// How well this matches [query]: 0 for no match, higher is better. Every
  /// word of the query has to start a word of the name, group or keywords.
  int score(AppLocalizations l, String query) {
    final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return 0;
    final title = name(l).toLowerCase();
    final haystack = [title, label(l).toLowerCase(), group(l).toLowerCase(), tab.label(l).toLowerCase(), ...keywords].join(' ');
    final tokens = haystack.split(_separator).where((t) => t.isNotEmpty).toList();
    var score = 0;
    for (final w in words) {
      if (title.startsWith(w)) {
        score += 4;
      } else if (title.split(_separator).any((t) => t.startsWith(w))) {
        score += 3;
      } else if (tokens.any((t) => t.startsWith(w)) || haystack.contains(w)) {
        score += 1;
      } else {
        return 0;
      }
    }
    return score;
  }
}

/// Every setting, for search and the command palette.
final List<SettingEntry> settingsIndex = [
  SettingEntry(
    'account',
    SettingsTab.general,
    (l) => l.settingsGroupAccount,
    (l) => l.settingAccount,
    keywords: [
      'debrid',
      'real-debrid',
      'realdebrid',
      'alldebrid',
      'premiumize',
      'torbox',
      'debrid-link',
      'debridlink',
      'provider',
      'service',
      'token',
      'api',
      'key',
      'premium',
      'account',
      'sign',
      'out',
      'connect',
      'login',
    ],
  ),
  SettingEntry(
    'showRatings',
    SettingsTab.general,
    (l) => l.settingsGroupInterface,
    (l) => l.settingShowRatings,
    keywords: ['imdb', 'score', 'stars'],
  ),
  SettingEntry(
    'spoilerFree',
    SettingsTab.general,
    (l) => l.settingsGroupInterface,
    (l) => l.settingSpoilerFree,
    keywords: ['spoilers', 'episode', 'thumbnails', 'descriptions', 'blur', 'hide'],
  ),
  SettingEntry(
    'reduceMotion',
    SettingsTab.general,
    (l) => l.settingsGroupInterface,
    (l) => l.settingReduceMotion,
    keywords: ['animation', 'accessibility'],
  ),
  SettingEntry(
    'quality',
    SettingsTab.playback,
    (l) => l.settingsGroupVideo,
    (l) => l.settingQuality,
    keywords: ['4k', '2160p', '1080p', '720p', 'resolution', 'data', 'saver', 'default', 'uhd', 'hd'],
  ),
  SettingEntry(
    'videoProfile',
    SettingsTab.playback,
    (l) => l.settingsGroupVideo,
    (l) => l.settingVideoProfile,
    keywords: ['hdr', 'battery', 'performance', 'gpu', 'upscaling', 'quality', 'scaling'],
  ),
  SettingEntry(
    'matchFrameRate',
    SettingsTab.playback,
    (l) => l.settingsGroupVideo,
    (l) => l.settingMatchFrameRate,
    keywords: const ['refresh', 'rate', 'judder', 'hz', 'fps'],
    available: Platform.isAndroid,
  ),
  SettingEntry(
    'externalPlayer',
    SettingsTab.playback,
    (l) => l.settingsGroupVideo,
    (l) => l.settingExternalPlayer,
    keywords: ['external', 'player', 'vlc', 'mpv', 'mx', 'just', 'iina', 'infuse', 'mpc', 'potplayer', 'open', 'app'],
  ),
  SettingEntry(
    'castDevice',
    SettingsTab.playback,
    (l) => l.settingsGroupCasting,
    (l) => l.settingCastDevice,
    keywords: const ['cast', 'chromecast', 'google', 'dlna', 'upnp', 'airplay', 'apple', 'tv', 'television', 'screen', 'mirror'],
    available: !kIsWeb,
  ),
  SettingEntry(
    'castRelay',
    SettingsTab.playback,
    (l) => l.settingsGroupCasting,
    (l) => l.settingCastRelay,
    name: (l) => l.settingCastRelayName,
    keywords: const ['cast', 'dlna', 'upnp', 'https', 'proxy', 'relay', 'tv'],
    available: !kIsWeb,
  ),
  SettingEntry(
    'autoplayNext',
    SettingsTab.playback,
    (l) => l.settingsGroupEpisodes,
    (l) => l.settingAutoplayNext,
    keywords: ['binge', 'continuous', 'up', 'next', 'auto'],
  ),
  SettingEntry(
    'autoSkip',
    SettingsTab.playback,
    (l) => l.settingsGroupEpisodes,
    (l) => l.settingAutoSkip,
    keywords: ['intro', 'opening', 'recap', 'previously', 'theme', 'auto', 'skip'],
  ),
  SettingEntry(
    'onlineSkipTimes',
    SettingsTab.playback,
    (l) => l.settingsGroupEpisodes,
    (l) => l.settingOnlineSkipTimes,
    keywords: ['introdb', 'intro', 'credits', 'outro', 'recap', 'skip', 'timestamps', 'chapters', 'community'],
  ),
  SettingEntry(
    'audioLanguage',
    SettingsTab.playback,
    (l) => l.settingsGroupAudio,
    (l) => l.settingAudioLanguage,
    keywords: ['dub', 'dubbed', 'preferred', 'track'],
  ),
  SettingEntry(
    'boostDialogue',
    SettingsTab.playback,
    (l) => l.settingsGroupAudio,
    (l) => l.settingBoostDialogue,
    keywords: ['dialogue', 'night', 'mode', 'compressor', 'volume', 'normalize', 'quiet'],
    available: !MpvEngine.trimmed,
  ),
  SettingEntry(
    'audioDelay',
    SettingsTab.playback,
    (l) => l.settingsGroupAudio,
    (l) => l.settingAudioDelay,
    keywords: ['sync', 'lip', 'offset', 'latency', 'bluetooth', 'out of sync'],
  ),
  SettingEntry(
    'passthrough',
    SettingsTab.playback,
    (l) => l.settingsGroupAudio,
    (l) => l.settingPassthrough,
    keywords: const ['receiver', 'dolby', 'atmos', 'dts', 'truehd', 'bitstream', 'hdmi', 'surround', 'spdif'],
    available: !MpvEngine.trimmed,
  ),
  SettingEntry(
    'subtitleLanguage',
    SettingsTab.subtitles,
    (l) => l.settingsGroupLanguage,
    (l) => l.settingSubtitleLanguage,
    keywords: ['captions', 'cc', 'subs'],
  ),
  SettingEntry(
    'subtitleSize',
    SettingsTab.subtitles,
    (l) => l.settingsGroupStyle,
    (l) => l.settingSubtitleSize,
    name: (l) => l.settingSubtitleSizeName,
    keywords: ['subtitles', 'captions', 'text', 'font', 'bigger', 'larger', 'smaller', 'scale'],
  ),
  SettingEntry(
    'subtitlePosition',
    SettingsTab.subtitles,
    (l) => l.settingsGroupStyle,
    (l) => l.settingSubtitlePosition,
    name: (l) => l.settingSubtitlePositionName,
    keywords: ['subtitles', 'captions', 'raise', 'height', 'placement', 'middle', 'bottom'],
  ),
  SettingEntry(
    'subtitleBox',
    SettingsTab.subtitles,
    (l) => l.settingsGroupStyle,
    (l) => l.settingSubtitleBox,
    name: (l) => l.settingSubtitleBoxName,
    keywords: ['subtitles', 'captions', 'box', 'opaque', 'readability', 'contrast', 'outline'],
  ),
  SettingEntry(
    'overrideAss',
    SettingsTab.subtitles,
    (l) => l.settingsGroupStyle,
    (l) => l.settingOverrideAss,
    keywords: ['ass', 'ssa', 'anime', 'fonts', 'styling', 'captions'],
  ),
  SettingEntry(
    'showUncached',
    SettingsTab.sources,
    (l) => l.settingsGroupStreams,
    (l) => l.settingShowUncached,
    keywords: ['torrent', 'download', 'cached', 'debrid', 'streams'],
  ),
  SettingEntry(
    'hideLowQuality',
    SettingsTab.sources,
    (l) => l.settingsGroupStreams,
    (l) => l.settingHideLowQuality,
    keywords: ['cam', 'ts', 'screener', 'telesync', 'streams'],
  ),
  SettingEntry(
    'cinemeta',
    SettingsTab.sources,
    (l) => l.settingsGroupServices,
    (l) => l.settingCinemeta,
    keywords: ['catalogs', 'metadata', 'search'],
  ),
  SettingEntry(
    'torrentio',
    SettingsTab.sources,
    (l) => l.settingsGroupServices,
    (l) => l.settingTorrentio,
    keywords: ['streams', 'torrents'],
  ),
  SettingEntry(
    'openSubtitles',
    SettingsTab.sources,
    (l) => l.settingsGroupServices,
    (l) => l.settingOpenSubtitles,
    keywords: ['subtitles', 'captions'],
  ),
  SettingEntry(
    'introDb',
    SettingsTab.sources,
    (l) => l.settingsGroupServices,
    (l) => l.settingIntroDb,
    keywords: ['intro', 'credits', 'skip', 'recap', 'timestamps'],
  ),
  SettingEntry(
    'addons',
    SettingsTab.sources,
    (l) => l.settingsGroupServices,
    (l) => l.settingAddons,
    keywords: ['stremio', 'install', 'extensions', 'plugins', 'manifest', 'addons'],
  ),
  SettingEntry(
    'clearCache',
    SettingsTab.sources,
    (l) => l.settingsGroupCache,
    (l) => l.settingClearCache,
    keywords: ['refresh', 'reload', 'stale', 'memory'],
  ),
  SettingEntry(
    'sync',
    SettingsTab.library,
    (l) => l.settingsGroupSync,
    (l) => l.settingSync,
    keywords: ['sync', 'devices', 'account', 'code', 'cloud', 'backup', 'trakt', 'server', 'phone', 'tv'],
  ),
  SettingEntry(
    'libraryFile',
    SettingsTab.library,
    (l) => l.settingsGroupStorage,
    (l) => l.settingLibraryFile,
    keywords: ['folder', 'location', 'path', 'saved', 'json', 'show', 'finder', 'files'],
  ),
  SettingEntry(
    'offlineWifi',
    SettingsTab.library,
    (l) => l.settingsGroupStorage,
    (l) => l.settingOfflineWifi,
    keywords: const ['downloads', 'offline', 'cellular', 'mobile', 'data', 'metered'],
    available: OfflineDownloads.wifiSetting,
  ),
  SettingEntry(
    'offlineStorage',
    SettingsTab.library,
    (l) => l.settingsGroupStorage,
    (l) => l.settingOfflineStorage,
    keywords: ['downloads', 'offline', 'storage', 'space', 'delete', 'remove', 'folder', 'travel'],
  ),
  SettingEntry(
    'export',
    SettingsTab.library,
    (l) => l.settingsGroupTransfer,
    (l) => l.settingExport,
    name: (l) => l.settingExportName,
    keywords: ['backup', 'save', 'download', 'move', 'copy'],
  ),
  SettingEntry(
    'import',
    SettingsTab.library,
    (l) => l.settingsGroupTransfer,
    (l) => l.settingImport,
    name: (l) => l.settingImportName,
    keywords: ['restore', 'merge', 'replace', 'load', 'backup'],
  ),
  SettingEntry(
    'recentSearches',
    SettingsTab.library,
    (l) => l.settingsGroupHistory,
    (l) => l.settingRecentSearches,
    keywords: ['clear', 'history'],
  ),
  SettingEntry(
    'hiddenTitles',
    SettingsTab.library,
    (l) => l.settingsGroupHistory,
    (l) => l.settingHiddenTitles,
    keywords: ['not', 'interested', 'restore', 'unhide', 'hidden'],
  ),
  SettingEntry(
    'shortcuts',
    SettingsTab.about,
    (l) => l.settingsGroupAbout,
    (l) => l.settingShortcuts,
    keywords: const ['keys', 'hotkeys', 'bindings', 'keyboard'],
    available: _desktop,
  ),
  SettingEntry(
    'acknowledgements',
    SettingsTab.about,
    (l) => l.settingsGroupAbout,
    (l) => l.settingAcknowledgements,
    keywords: ['credits', 'licenses', 'open', 'source', 'tmdb', 'thanks'],
  ),
  SettingEntry('version', SettingsTab.about, (l) => l.settingsGroupAbout, (l) => l.settingVersion, keywords: ['about', 'update', 'build']),
  SettingEntry(
    'showFps',
    SettingsTab.about,
    (l) => l.settingsGroupDeveloper,
    (l) => l.settingShowFps,
    keywords: ['fps', 'performance', 'counter', 'overlay'],
  ),
];

/// Settings matching [query], best first.
List<SettingEntry> searchSettings(AppLocalizations l, String query) {
  final scored = [
    for (final e in settingsIndex.where((e) => e.available))
      if (e.score(l, query) case final s when s > 0) (e, s),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  return [for (final (e, _) in scored) e];
}

SettingEntry? settingById(String id) => settingsIndex.where((e) => e.id == id).firstOrNull;

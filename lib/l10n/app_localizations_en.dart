// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Maku';

  @override
  String get tabHome => 'Home';

  @override
  String get tabDiscover => 'Discover';

  @override
  String get tabLibrary => 'Library';

  @override
  String get tabDownloads => 'Downloads';

  @override
  String get tabCalendar => 'Calendar';

  @override
  String get tabAddons => 'Add-ons';

  @override
  String get back => 'Back';

  @override
  String get settings => 'Settings';

  @override
  String get search => 'Search';

  @override
  String get today => 'Today';

  @override
  String get yesterday => 'Yesterday';

  @override
  String daysAgoShort(int days) {
    return '${days}d';
  }

  @override
  String get notifications => 'Notifications';

  @override
  String get notificationsUnread => 'Notifications (unread)';

  @override
  String get downloadFailed => 'Download failed';

  @override
  String get downloadPaused => 'Download paused';

  @override
  String get downloadWaiting => 'Download waiting';

  @override
  String get downloading => 'Downloading';

  @override
  String moreDownloading(int count) {
    return '$count more downloading';
  }

  @override
  String get openDownloads => 'Open Downloads';

  @override
  String get downloaded => 'Downloaded';

  @override
  String get couldntCheckNewEpisodes => 'Couldn\'t check for new episodes';

  @override
  String get notificationsEmptyNoSeries =>
      'Add series to your watchlist to hear about new episodes here.';

  @override
  String get notificationsEmptyCaughtUp =>
      'You\'re all caught up. New episodes from your library show up here.';

  @override
  String get nowAvailable => 'Now available';

  @override
  String get newEpisode => 'New episode';

  @override
  String quoted(String text) {
    return '“$text”';
  }

  @override
  String playEpisode(String episode) {
    return 'Play $episode';
  }

  @override
  String goToTitle(String title) {
    return 'Go to $title';
  }

  @override
  String get markAsUnread => 'Mark as Unread';

  @override
  String get markAsRead => 'Mark as Read';

  @override
  String get markEpisodeAsWatched => 'Mark Episode as Watched';

  @override
  String get markAllAsRead => 'Mark all as read';

  @override
  String unreadNote(String title, String body) {
    return 'Unread: $title. $body';
  }

  @override
  String get browse => 'Browse';

  @override
  String get continueWatching => 'Continue watching';

  @override
  String get anime => 'Anime';

  @override
  String get movies => 'Movies';

  @override
  String get series => 'Series';

  @override
  String get open => 'Open';

  @override
  String openId(String id) {
    return 'Open $id';
  }

  @override
  String couldntOpenId(String id) {
    return 'Couldn\'t open $id';
  }

  @override
  String builtIntoMaku(String name) {
    return '$name is built into Maku';
  }

  @override
  String addonProvides(String resources) {
    return 'Provides $resources.';
  }

  @override
  String addonInstalled(String name) {
    return '$name installed';
  }

  @override
  String get couldntInstallAddon => 'Couldn\'t install that add-on';

  @override
  String get goTo => 'Go to';

  @override
  String get recent => 'Recent';

  @override
  String get resume => 'Resume';

  @override
  String get link => 'Link';

  @override
  String get installAddon => 'Install add-on';

  @override
  String get install => 'Install';

  @override
  String get openMagnetElsewhere => 'Open magnet link in another app';

  @override
  String get openLinkElsewhere => 'Open link in another app';

  @override
  String get exportLibrary => 'Export library';

  @override
  String get importLibrary => 'Import library';

  @override
  String get cast => 'Cast';

  @override
  String get castToTv => 'Cast to a TV';

  @override
  String disconnectFrom(String device) {
    return 'Disconnect from $device';
  }

  @override
  String genreMovies(String genre) {
    return '$genre movies';
  }

  @override
  String get paletteHintCompact => 'Search titles or paste a link';

  @override
  String get paletteHint =>
      'Search movies and series, or paste a link or IMDb id';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get closeSearch => 'Close search';

  @override
  String get searching => 'Searching';

  @override
  String noTitlesMatch(String query) {
    return 'No titles match “$query”.';
  }

  @override
  String get keepTypingToSearch => 'Keep typing to search titles.';

  @override
  String get navigate => 'Navigate';

  @override
  String seasonN(int season) {
    return 'Season $season';
  }

  @override
  String get statusEnded => 'Ended';

  @override
  String get statusContinuing => 'Continuing';

  @override
  String get statusUpcoming => 'Upcoming';

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String durationMinutes(int minutes) {
    return '${minutes}m';
  }

  @override
  String get seriesOne => 'Series';

  @override
  String get movie => 'Movie';

  @override
  String get animeMovie => 'Anime movie';

  @override
  String get animeSpecial => 'Anime special';

  @override
  String episodeCountTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Episodes',
      one: '1 Episode',
    );
    return '$_temp0';
  }

  @override
  String seasonCountTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Seasons',
      one: '1 Season',
    );
    return '$_temp0';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return '$_temp0';
  }

  @override
  String specialN(int number) {
    return 'Special $number';
  }

  @override
  String episodeN(int number) {
    return 'Episode $number';
  }

  @override
  String seasonEpisodeCode(int season, int episode) {
    return 'S$season · E$episode';
  }

  @override
  String get specials => 'Specials';

  @override
  String get upNext => 'Up next';

  @override
  String get almostDone => 'Almost done';

  @override
  String timeLeft(String time) {
    return '$time left';
  }

  @override
  String get resourceCatalogs => 'Catalogs';

  @override
  String get resourceMetadata => 'Metadata';

  @override
  String get resourceStreams => 'Streams';

  @override
  String get resourceSubtitles => 'Subtitles';

  @override
  String get catalogPopular => 'Popular';

  @override
  String get catalogFeatured => 'Featured';

  @override
  String get catalogNewReleases => 'New releases';

  @override
  String episodesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes left',
      one: '1 episode left',
    );
    return '$_temp0';
  }

  @override
  String get caughtUp => 'Caught up';

  @override
  String get ended => 'Ended';

  @override
  String get scheduleUnavailable => 'Schedule unavailable';

  @override
  String get allSeries => 'All series';

  @override
  String get episodesLeftFilter => 'Episodes left';

  @override
  String get sortRecentlyAdded => 'Recently added';

  @override
  String get sortTitle => 'Title';

  @override
  String get sortRating => 'Rating';

  @override
  String get sortReleaseYear => 'Release year';

  @override
  String get watchlistEmptyTitle => 'Your watchlist is empty';

  @override
  String get watchlistEmptyBody =>
      'Save movies and series from anywhere with the bookmark button and they’ll wait for you here.';

  @override
  String get inProgressEmptyTitle => 'Nothing in progress';

  @override
  String get inProgressEmptyBody =>
      'Anything you start watching shows up here so you can pick up where you left off.';

  @override
  String get historyEmptyTitle => 'No dated watches yet';

  @override
  String get historyEmptyBody =>
      'Finish a movie or episode to start your timeline.';

  @override
  String get seriesEmptyTitle => 'No series yet';

  @override
  String get seriesEmptyBody => 'Save or watch a series to see its progress.';

  @override
  String get watchedEmptyTitle => 'No watch history yet';

  @override
  String get watchedEmptyBody =>
      'Titles you finish, or mark as watched, are listed here.';

  @override
  String get watchlist => 'Watchlist';

  @override
  String get inProgress => 'In progress';

  @override
  String get watched => 'Watched';

  @override
  String get seriesProgress => 'Series progress';

  @override
  String get history => 'History';

  @override
  String get searchLibrary => 'Search library';

  @override
  String get progress => 'Progress';

  @override
  String get all => 'All';

  @override
  String get sort => 'Sort';

  @override
  String get noMatchingTitles => 'No matching titles';

  @override
  String get noMatchingTitlesBody =>
      'Nothing here matches your search and filters.';

  @override
  String get clearFilters => 'Clear filters';

  @override
  String get browseDiscover => 'Browse Discover';

  @override
  String removeFromWatchlist(String title) {
    return 'Remove $title from watchlist';
  }

  @override
  String addToWatchlist(String title) {
    return 'Add $title to watchlist';
  }

  @override
  String get newEpisodes => 'New episodes';

  @override
  String get top10Movies => 'Top 10 movies';

  @override
  String get top10Series => 'Top 10 series';

  @override
  String get newMovies => 'New movies';

  @override
  String get newSeries => 'New series';

  @override
  String topGenreSeries(String genre) {
    return 'Top $genre series';
  }

  @override
  String topGenreMovies(String genre) {
    return 'Top $genre movies';
  }

  @override
  String get topRatedMovies => 'Top rated movies';

  @override
  String get topRatedSeries => 'Top rated series';

  @override
  String get trendingAnime => 'Trending anime';

  @override
  String get airingAnime => 'Airing anime';

  @override
  String get browseMoviesByGenre => 'Browse movies by genre';

  @override
  String browseGenreSeries(String genre) {
    return 'Browse $genre Series';
  }

  @override
  String browseGenreMovies(String genre) {
    return 'Browse $genre Movies';
  }

  @override
  String browseGenre(String genre) {
    return 'Browse $genre';
  }

  @override
  String resumeEpisode(String episode) {
    return 'Resume $episode';
  }

  @override
  String get play => 'Play';

  @override
  String get inWatchlist => 'In watchlist';

  @override
  String get details => 'Details';

  @override
  String featureTitle(String title) {
    return 'Feature $title';
  }

  @override
  String get latest => 'Latest';

  @override
  String get loadMoreTitles => 'Load more titles';

  @override
  String get tryAgain => 'Try again';

  @override
  String noSubjectFound(String subject) {
    String _temp0 = intl.Intl.selectLogic(subject, {
      'anime': 'No anime found',
      'movies': 'No movies found',
      'other': 'No series found',
    });
    return '$_temp0';
  }

  @override
  String get catalogEmpty =>
      'This catalog is empty. Choose another catalog to keep browsing.';

  @override
  String noSubjectMatching(String subject, String genre) {
    String _temp0 = intl.Intl.selectLogic(subject, {
      'anime': 'There are no anime matching $genre in this catalog.',
      'movies': 'There are no movies matching $genre in this catalog.',
      'other': 'There are no series matching $genre in this catalog.',
    });
    return '$_temp0';
  }

  @override
  String get clearFilter => 'Clear filter';

  @override
  String get catalogTopRated => 'Top rated';

  @override
  String get catalogAiring => 'Airing';

  @override
  String get catalogNew => 'New';

  @override
  String get catalog => 'Catalog';

  @override
  String get type => 'Type';

  @override
  String get scrollBack => 'Scroll back';

  @override
  String get more => 'More';

  @override
  String rankedTitle(int rank, String title) {
    return 'Number $rank, $title';
  }

  @override
  String get numberAbbrev => 'No.';

  @override
  String get tomorrow => 'Tomorrow';

  @override
  String get checkingAirDates => 'Checking air dates';

  @override
  String dateRange(String start, String end) {
    return '$start – $end';
  }

  @override
  String get calendarPopularNoLibrary =>
      'Popular series. Add series to your library to see their episodes here.';

  @override
  String get calendarPopularQuiet =>
      'Popular series. None in your library air in the next three weeks.';

  @override
  String showingDay(String day) {
    return 'Showing $day';
  }

  @override
  String get showAllDays => 'Show all days';

  @override
  String get nothingAiringSoon => 'Nothing airing soon';

  @override
  String get nothingAiringThisDay => 'Nothing airing this day';

  @override
  String get calendarEmptyLibrary =>
      'None of your series have episodes in the next three weeks.';

  @override
  String get calendarEmptyPopular =>
      'Neither your series nor popular ones have episodes in the next three weeks.';

  @override
  String get calendarEmptyDay =>
      'Pick another day, or follow more series to fill up your calendar.';

  @override
  String inDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'in $days days',
      one: 'in 1 day',
    );
    return '$_temp0';
  }

  @override
  String dayEpisodes(int count, String day) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$day, $count episodes',
      one: '$day, 1 episode',
      zero: '$day, no episodes',
    );
    return '$_temp0';
  }

  @override
  String get reminderCancelled => 'Reminder cancelled';

  @override
  String get reminderSet => 'Reminder set';

  @override
  String reminderSetBody(String title, String episode, String date) {
    return '$title · $episode shows in Notifications on $date.';
  }

  @override
  String get removeShowFromWatchlist => 'Remove Show from Watchlist';

  @override
  String get addShowToWatchlist => 'Add Show to Watchlist';

  @override
  String get openOnKitsu => 'Open on Kitsu';

  @override
  String get openOnImdb => 'Open on IMDb';

  @override
  String get premiere => 'Premiere';

  @override
  String get cancelReminder => 'Cancel reminder';

  @override
  String get remindMe => 'Remind me';

  @override
  String get roleCast => 'Cast';

  @override
  String get roleDirector => 'Director';

  @override
  String get roleCreator => 'Creator';

  @override
  String get roleWriter => 'Writer';

  @override
  String viewPerson(String name) {
    return 'View $name';
  }

  @override
  String get searchInMaku => 'Search in Maku';

  @override
  String get searchOnImdb => 'Search on IMDb';

  @override
  String get copyName => 'Copy Name';

  @override
  String get nameCopied => 'Name copied';

  @override
  String get nothingFound => 'Nothing found';

  @override
  String get noTitlesForPerson => 'No titles listed under this name.';

  @override
  String get less => 'Less';

  @override
  String get fromWikipedia => 'From Wikipedia';

  @override
  String get installed => 'Installed';

  @override
  String get official => 'Official';

  @override
  String get community => 'Community';

  @override
  String get installFromUrl => 'Install from URL';

  @override
  String get noAddonsInstalled => 'No add-ons installed';

  @override
  String get noAddonsInstalledBody =>
      'Add-ons bring streams and subtitles from more sources. Cinemeta, Torrentio and OpenSubtitles are built in.';

  @override
  String get browseOfficialAddons => 'Browse official add-ons';

  @override
  String get loadingAddonCatalog => 'Loading add-on catalog';

  @override
  String get addonCatalogEmpty => 'This catalog is empty';

  @override
  String get communityCatalogEmptyBody =>
      'Stremio\'s community catalog lists no add-ons right now.';

  @override
  String get officialCatalogEmptyBody =>
      'Stremio\'s official catalog lists no add-ons right now.';

  @override
  String get manifestUrlHint => 'https://…/manifest.json or stremio://…';

  @override
  String get manifestUrl => 'Add-on manifest URL';

  @override
  String get addonStreamsNote => 'Its streams now show up on titles.';

  @override
  String get addonSubtitlesNote => 'Its subtitles now show up in the player.';

  @override
  String get configureInBrowser => 'Configure in browser';

  @override
  String get configureInBrowserMenu => 'Configure in Browser';

  @override
  String get copyManifestUrl => 'Copy manifest URL';

  @override
  String get copyManifestUrlMenu => 'Copy Manifest URL';

  @override
  String get manifestUrlCopied => 'Manifest URL copied';

  @override
  String get uninstall => 'Uninstall';

  @override
  String addonUninstalled(String name) {
    return '$name uninstalled';
  }

  @override
  String enableAddon(String name) {
    return 'Enable $name';
  }

  @override
  String addonEnabled(String name) {
    return '$name enabled';
  }

  @override
  String addonDisabled(String name) {
    return '$name disabled';
  }

  @override
  String get configure => 'Configure';

  @override
  String get disable => 'Disable';

  @override
  String get enable => 'Enable';

  @override
  String get notUsedByMaku => 'Not used by Maku';

  @override
  String get couldntOpenLink => 'Couldn\'t open the link';

  @override
  String get addedToWatchlist => 'Added to watchlist';

  @override
  String get removedFromWatchlist => 'Removed from watchlist';

  @override
  String get markedAsWatched => 'Marked as watched';

  @override
  String get markedAsUnwatched => 'Marked as unwatched';

  @override
  String rankedListTitle(int rank, String title) {
    return '$rank. $title';
  }

  @override
  String get watchedState => 'watched';

  @override
  String get inWatchlistState => 'in watchlist';

  @override
  String resumeEntry(String title, String episode, String remaining) {
    return 'Resume $title, $episode, $remaining';
  }

  @override
  String get scrollForward => 'Scroll forward';

  @override
  String percentWatched(String label, int percent) {
    return '$label, $percent% watched';
  }

  @override
  String seasonRange(int first, int last) {
    return 'Seasons $first–$last';
  }

  @override
  String seasonList(String seasons) {
    return 'Seasons $seasons';
  }

  @override
  String get noMatchingWatches => 'No matching watches';

  @override
  String get noWatchesYet => 'No watches yet';

  @override
  String get noMatchingWatchesBody => 'Try another title or episode.';

  @override
  String get noWatchesYetBody =>
      'Movies and episodes you finish show up here, by day.';

  @override
  String removeFromHistory(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Remove $count from History',
      one: 'Remove from History',
    );
    return '$_temp0';
  }

  @override
  String get removedFromHistory => 'Removed from history';

  @override
  String seasonEpisodeRange(int season, int first, int last) {
    return 'S$season · E$first–E$last';
  }

  @override
  String watchedTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Watched $count times',
      two: 'Watched twice',
    );
    return '$_temp0';
  }

  @override
  String specialShort(int number) {
    return 'SP$number';
  }

  @override
  String episodeShort(int number) {
    return 'E$number';
  }

  @override
  String get sortRecommended => 'Recommended';

  @override
  String get sortLargest => 'Largest first';

  @override
  String get sortSmallest => 'Smallest first';

  @override
  String get sortMostSeeders => 'Most seeders';

  @override
  String get episodes => 'Episodes';

  @override
  String get about => 'About';

  @override
  String get moreLikeThis => 'More like this';

  @override
  String get loadingEpisodes => 'Loading episodes';

  @override
  String get noEpisodesListed => 'No episodes listed';

  @override
  String get noEpisodesListedBody => 'No episodes listed for this series yet.';

  @override
  String episodeRange(int first, int last) {
    return 'Episodes $first–$last';
  }

  @override
  String resultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '1 result',
    );
    return '$_temp0';
  }

  @override
  String get searchEpisodes => 'Search episodes';

  @override
  String get season => 'Season';

  @override
  String get noMatchingEpisodes => 'No matching episodes';

  @override
  String noMatchingEpisodesBody(String query) {
    return 'Nothing in any season matches “$query”.';
  }

  @override
  String get tierOther => 'Other';

  @override
  String get lowerQuality => 'Lower quality';

  @override
  String get tierLinks => 'Links';

  @override
  String get qualityNotListed => 'Quality not listed';

  @override
  String get opensInAnotherApp => 'Opens in another app';

  @override
  String get noEpisodesYet => 'No episodes yet';

  @override
  String get noEpisodesYetStreamsBody =>
      'Streams are listed per episode, and none are listed for this series yet.';

  @override
  String askingAddons(String addons) {
    return 'Asking $addons…';
  }

  @override
  String get searchStreamsHint => 'Search releases, codecs, groups';

  @override
  String get searchStreams => 'Search streams';

  @override
  String get quality => 'Quality';

  @override
  String didntAnswer(String names) {
    return '$names didn\'t answer';
  }

  @override
  String lowerQualityHidden(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lower-quality sources hidden',
      one: '1 lower-quality source hidden',
    );
    return '$_temp0';
  }

  @override
  String get noMatchingStreams => 'No matching streams';

  @override
  String nothingInTierMatches(String tier, String query) {
    return 'Nothing in $tier matches “$query”.';
  }

  @override
  String nothingMatches(String query) {
    return 'Nothing matches “$query”.';
  }

  @override
  String noTierSourcesEpisode(String tier) {
    return 'No $tier sources for this episode.';
  }

  @override
  String noTierSourcesTitle(String tier) {
    return 'No $tier sources for this title.';
  }

  @override
  String get showAll => 'Show all';

  @override
  String get noStreamsFound => 'No streams found';

  @override
  String get lowerQualitySourcesHidden => 'Lower-quality sources hidden';

  @override
  String get noSourceForEpisode =>
      'No source was found for this episode. Try again later.';

  @override
  String get noSourceForTitle =>
      'No source was found for this title. Try again later.';

  @override
  String didntAnswerTryAgain(String names) {
    return '$names didn\'t answer. Try again.';
  }

  @override
  String get allSourcesLowerQuality =>
      'Every source found is a camera recording or below HD.';

  @override
  String get showThem => 'Show them';

  @override
  String get refresh => 'Refresh';

  @override
  String get show => 'Show';

  @override
  String get hideLowerQuality => 'Hide lower quality';

  @override
  String get castAndCrew => 'Cast & Crew';

  @override
  String get noCreditsListed => 'No credits listed';

  @override
  String get noCreditsListedBody => 'No cast or crew listed for this title.';

  @override
  String get information => 'Information';

  @override
  String get castFromTmdb => 'Cast photos and characters from TMDB.';

  @override
  String get factFirstAired => 'First aired';

  @override
  String get factReleased => 'Released';

  @override
  String get factLastAired => 'Last aired';

  @override
  String get factSeasons => 'Seasons';

  @override
  String get factFormat => 'Format';

  @override
  String get factEpisodeLength => 'Episode length';

  @override
  String get factRuntime => 'Runtime';

  @override
  String get factStatus => 'Status';

  @override
  String factContentRatingRegion(String region) {
    return 'Content rating ($region)';
  }

  @override
  String get factContentRating => 'Content rating';

  @override
  String get factNetworks => 'Networks';

  @override
  String get factStudios => 'Studios';

  @override
  String get factProductionCompanies => 'Production companies';

  @override
  String get factCountry => 'Country';

  @override
  String get factSpokenLanguages => 'Spoken languages';

  @override
  String get factOriginalTitle => 'Original title';

  @override
  String get factAlsoKnownAs => 'Also known as';

  @override
  String get factTagline => 'Tagline';

  @override
  String get factCollection => 'Collection';

  @override
  String get factBudget => 'Budget';

  @override
  String get factBoxOffice => 'Box office';

  @override
  String get factGenres => 'Genres';

  @override
  String get factAwards => 'Awards';

  @override
  String ratingOnImdb(String rating) {
    return '$rating on IMDb';
  }

  @override
  String get metascore => 'Metascore';

  @override
  String openOnSite(String site) {
    return 'Open on $site';
  }

  @override
  String dollarsBillion(String amount) {
    return '\$$amount billion';
  }

  @override
  String dollarsMillion(String amount) {
    return '\$$amount million';
  }

  @override
  String dollars(String amount) {
    return '\$$amount';
  }

  @override
  String get related => 'Related';

  @override
  String get noSimilarTitles => 'No similar titles found';

  @override
  String get showStreams => 'Show streams';

  @override
  String get copyImdbLink => 'Copy IMDb link';

  @override
  String get linkCopied => 'Link copied';

  @override
  String get readMore => 'Read more';

  @override
  String get removeFromWatchlistAction => 'Remove from watchlist';

  @override
  String get addToWatchlistAction => 'Add to watchlist';

  @override
  String get markAsUnwatched => 'Mark as unwatched';

  @override
  String get markAiredAsWatched => 'Mark aired episodes as watched';

  @override
  String get markAsWatched => 'Mark as watched';

  @override
  String get watchTrailer => 'Watch trailer';

  @override
  String seasonEpisodeShort(int season, int episode) {
    return 'S$season, E$episode';
  }

  @override
  String imdbRatingSpoken(String rating) {
    return 'IMDb rating $rating out of 10';
  }

  @override
  String metascoreSpoken(String score) {
    return 'Metascore $score out of 100';
  }

  @override
  String tomatometerSpoken(String score) {
    return 'Rotten Tomatoes $score percent';
  }

  @override
  String get starring => 'Starring';

  @override
  String get createdBy => 'Created by';

  @override
  String directors(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Directors',
      one: 'Director',
    );
    return '$_temp0';
  }

  @override
  String get ratings => 'Ratings';

  @override
  String get whereToWatch => 'Where to watch';

  @override
  String justWatchCredit(String region) {
    return 'Availability in $region from JustWatch.';
  }

  @override
  String get noSynopsis => 'No synopsis available.';

  @override
  String get directedBy => 'Directed by';

  @override
  String get writtenBy => 'Written by';

  @override
  String get guestStarring => 'Guest starring';

  @override
  String playEpisodeTitled(String code, String title) {
    return 'Play $code $title';
  }

  @override
  String get notAiredYet => 'not aired yet';

  @override
  String airsOn(String date) {
    return 'Airs $date';
  }

  @override
  String percentWatchedShort(int percent) {
    return '$percent% watched';
  }

  @override
  String markEpisodeUnwatched(String code) {
    return 'Mark $code unwatched';
  }

  @override
  String markEpisodeWatched(String code) {
    return 'Mark $code watched';
  }

  @override
  String get episodeDetails => 'Episode details';

  @override
  String get showEpisodeSynopsis => 'Show episode synopsis';

  @override
  String get hideEpisodeSynopsis => 'Hide episode synopsis';

  @override
  String get changeEpisode => 'Change episode';

  @override
  String get sourceNotListed => 'Source not listed';

  @override
  String get bestMatch => 'Best match';

  @override
  String sourceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sources',
      one: '1 source',
    );
    return '$_temp0';
  }

  @override
  String cameraRecordings(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count camera recordings',
      one: '1 camera recording',
    );
    return '$_temp0';
  }

  @override
  String sdSources(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count SD sources',
      one: '1 SD source',
    );
    return '$_temp0';
  }

  @override
  String lowerQualityBoth(String first, String second) {
    return '$first and $second';
  }

  @override
  String get hideLowerQualitySources => 'Hide lower quality sources';

  @override
  String showLowerQualitySources(String what) {
    return 'Show lower quality sources, $what';
  }

  @override
  String featuredStream(String action, String title) {
    return '$action best match, $title';
  }

  @override
  String openNamed(String name) {
    return 'Open $name';
  }

  @override
  String playNamed(String name) {
    return 'Play $name';
  }

  @override
  String get cameraRecording => 'Camera recording';

  @override
  String get qualityUnknown => 'Quality unknown';

  @override
  String get instant => 'Instant';

  @override
  String seeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seeders',
      one: '1 seeder',
    );
    return '$_temp0';
  }

  @override
  String seeds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seeds',
      one: '1 seed',
    );
    return '$_temp0';
  }

  @override
  String get notCached => 'Not cached';

  @override
  String get direct => 'Direct';

  @override
  String get factVideo => 'Video';

  @override
  String get factAudio => 'Audio';

  @override
  String get factSize => 'Size';

  @override
  String get factSource => 'Source';

  @override
  String get factFrom => 'From';

  @override
  String aboutMbps(String rate) {
    return 'about $rate Mbps';
  }

  @override
  String viaAddon(String addon) {
    return 'via $addon';
  }

  @override
  String providerViaAddon(String provider, String addon) {
    return '$provider via $addon';
  }

  @override
  String cachedOn(String service) {
    return 'Cached on $service, starts right away';
  }

  @override
  String notCachedOn(String service) {
    return 'Not cached on $service';
  }

  @override
  String get directLink => 'Direct link';

  @override
  String copiedThing(String what) {
    return '$what copied';
  }

  @override
  String get dvWarning =>
      'Dolby Vision with no HDR fallback. Colours can look green or purple on this display.';

  @override
  String get releaseName => 'Release name';

  @override
  String get openLink => 'Open Link';

  @override
  String get download => 'Download';

  @override
  String get copyMagnetLink => 'Copy magnet link';

  @override
  String get magnetLink => 'Magnet link';

  @override
  String get copyStreamUrl => 'Copy stream URL';

  @override
  String get streamUrl => 'Stream URL';

  @override
  String get copyReleaseName => 'Copy release name';

  @override
  String get hideDetails => 'Hide details';

  @override
  String get hideDetailsMenu => 'Hide Details';

  @override
  String get showDetailsMenu => 'Show Details';

  @override
  String get copyLinkMenu => 'Copy Link';

  @override
  String get copyReleaseNameMenu => 'Copy Release Name';

  @override
  String get openInAnotherApp => 'Open in Another App';

  @override
  String openInPlayer(String player) {
    return 'Open in $player';
  }

  @override
  String get couldntGetStream => 'Couldn’t get the stream';

  @override
  String playingIn(String player) {
    return 'Playing in $player';
  }

  @override
  String progressNotVisible(String title) {
    return '$title. Maku can’t see your progress in this player.';
  }

  @override
  String get openIn => 'Open In';

  @override
  String get otherApp => 'Other App…';

  @override
  String get settingAccount => 'Debrid service';

  @override
  String get settingShowRatings => 'Show ratings';

  @override
  String get settingSpoilerFree => 'Spoiler-free mode';

  @override
  String get settingReduceMotion => 'Reduce motion';

  @override
  String get settingQuality => 'Preferred quality';

  @override
  String get settingVideoProfile => 'Video rendering';

  @override
  String get settingMatchFrameRate => 'Match display frame rate';

  @override
  String get settingExternalPlayer => 'Play with';

  @override
  String get settingCastDevice => 'Cast to a TV';

  @override
  String get settingCastRelay => 'Relay secure links for DLNA TVs';

  @override
  String get settingAutoplayNext => 'Autoplay next episode';

  @override
  String get settingAutoSkip => 'Skip intros and recaps automatically';

  @override
  String get settingOnlineSkipTimes => 'Find intros and credits online';

  @override
  String get settingAudioLanguage => 'Audio language';

  @override
  String get settingBoostDialogue => 'Reduce loud sounds';

  @override
  String get settingAudioDelay => 'Audio delay';

  @override
  String get settingPassthrough => 'AV receiver passthrough';

  @override
  String get settingSubtitleLanguage => 'Subtitle language';

  @override
  String get settingSubtitleSize => 'Size';

  @override
  String get settingSubtitlePosition => 'Position';

  @override
  String get settingSubtitleBox => 'Background';

  @override
  String get settingOverrideAss => 'Override styled subtitles';

  @override
  String get settingShowUncached => 'Show uncached sources';

  @override
  String get settingHideLowQuality => 'Hide low-quality sources';

  @override
  String get settingCinemeta => 'Cinemeta';

  @override
  String get settingTorrentio => 'Torrentio';

  @override
  String get settingOpenSubtitles => 'OpenSubtitles';

  @override
  String get settingIntroDb => 'IntroDB';

  @override
  String get settingAddons => 'Add-ons';

  @override
  String get settingClearCache => 'Clear cache';

  @override
  String get settingLibraryFile => 'Library file';

  @override
  String get settingOfflineWifi => 'Download on Wi-Fi only';

  @override
  String get settingOfflineStorage => 'Downloaded files';

  @override
  String get settingExport => 'Export library…';

  @override
  String get settingImport => 'Import library…';

  @override
  String get settingRecentSearches => 'Recent searches';

  @override
  String get settingHiddenTitles => 'Hidden titles';

  @override
  String get settingShortcuts => 'Keyboard shortcuts';

  @override
  String get settingAcknowledgements => 'Acknowledgements';

  @override
  String get settingVersion => 'Version';

  @override
  String get settingShowFps => 'Show frame rate';

  @override
  String get settingCastRelayName => 'Relay secure links for DLNA';

  @override
  String get settingSubtitleSizeName => 'Subtitle size';

  @override
  String get settingSubtitlePositionName => 'Subtitle position';

  @override
  String get settingSubtitleBoxName => 'Subtitle background';

  @override
  String get settingExportName => 'Export library';

  @override
  String get settingImportName => 'Import library';

  @override
  String get settingsGroupAccount => 'Account';

  @override
  String get settingsGroupInterface => 'Interface';

  @override
  String get settingsGroupVideo => 'Video';

  @override
  String get settingsGroupCasting => 'Casting';

  @override
  String get settingsGroupEpisodes => 'Episodes';

  @override
  String get settingsGroupAudio => 'Audio';

  @override
  String get settingsGroupLanguage => 'Language';

  @override
  String get settingsGroupStyle => 'Style';

  @override
  String get settingsGroupStreams => 'Streams';

  @override
  String get settingsGroupServices => 'Services';

  @override
  String get settingsGroupCache => 'Cache';

  @override
  String get settingsGroupStorage => 'Storage';

  @override
  String get settingsGroupTransfer => 'Transfer';

  @override
  String get settingsGroupHistory => 'History';

  @override
  String get settingsGroupAbout => 'About';

  @override
  String get settingsGroupDeveloper => 'Developer';

  @override
  String get settingsTabGeneral => 'General';

  @override
  String get settingsTabPlayback => 'Playback';

  @override
  String get settingsTabSubtitles => 'Subtitles';

  @override
  String get settingsTabSources => 'Sources';

  @override
  String get settingsTabLibrary => 'Library';

  @override
  String get settingsTabAbout => 'About';

  @override
  String get closeSettings => 'Close Settings';

  @override
  String get inProgressStat => 'In Progress';

  @override
  String get notSavedOnDevice => 'Not saved on this device';

  @override
  String get showInFolder => 'Show in Folder';

  @override
  String get none => 'None';

  @override
  String titleCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titles',
      one: '1 title',
    );
    return '$_temp0';
  }

  @override
  String get deleteAll => 'Delete All';

  @override
  String deleteDownloadsTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count downloads?',
      one: 'Delete 1 download?',
    );
    return '$_temp0';
  }

  @override
  String get deleteDownloadsDescription =>
      'Downloaded files are removed from this device. You can download them again later.';

  @override
  String get delete => 'Delete';

  @override
  String get clear => 'Clear';

  @override
  String showHiddenTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show $count hidden titles?',
      one: 'Show 1 hidden title?',
    );
    return '$_temp0';
  }

  @override
  String versionNumber(String version) {
    return 'Version $version';
  }

  @override
  String get languageAutomatic => 'Automatic';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageSpanish => 'Spanish';

  @override
  String get languageFrench => 'French';

  @override
  String get languageGerman => 'German';

  @override
  String get languageItalian => 'Italian';

  @override
  String get languagePortuguese => 'Portuguese';

  @override
  String get languageJapanese => 'Japanese';

  @override
  String get languageKorean => 'Korean';

  @override
  String get languageChinese => 'Chinese';

  @override
  String get languageHindi => 'Hindi';

  @override
  String get languageArabic => 'Arabic';

  @override
  String get languageRussian => 'Russian';

  @override
  String get languagePolish => 'Polish';

  @override
  String get languageUkrainian => 'Ukrainian';

  @override
  String get languageTurkish => 'Turkish';

  @override
  String get languageDutch => 'Dutch';

  @override
  String get searchingEllipsis => 'Searching…';

  @override
  String get notConnected => 'Not connected';

  @override
  String get noTvsFound => 'No TVs found';

  @override
  String devicesFound(int count) {
    return '$count found';
  }

  @override
  String milliseconds(String value) {
    return '$value ms';
  }

  @override
  String get qualityBestAvailable => 'Best Available';

  @override
  String get qualityDataSaver => 'Data Saver';

  @override
  String get videoProfileAuto => 'Auto';

  @override
  String get videoProfileHigh => 'High Quality';

  @override
  String get videoProfileBatterySaver => 'Battery Saver';

  @override
  String get subtitleBottom => 'Bottom';

  @override
  String get subtitleRaised => 'Raised';

  @override
  String get subtitleMiddle => 'Middle';

  @override
  String get serviceCatalogs => 'Catalogs';

  @override
  String get serviceStreams => 'Streams';

  @override
  String streamsVia(String service) {
    return 'Streams via $service';
  }

  @override
  String get skipTimes => 'Skip times';

  @override
  String get off => 'Off';

  @override
  String get cacheCleared => 'Cache cleared';

  @override
  String responsesForgotten(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count responses forgotten.',
      one: '1 response forgotten.',
    );
    return '$_temp0';
  }

  @override
  String noResultsFor(String query) {
    return 'No Results for “$query”';
  }

  @override
  String playerNotFound(String player) {
    return '$player (not found)';
  }

  @override
  String get askEveryTime => 'Ask Every Time';

  @override
  String connectingTo(String device) {
    return 'Connecting to $device…';
  }

  @override
  String get shortcutSearch => 'Search and commands';

  @override
  String get shortcutPages => 'Home, Discover, Library, Calendar';

  @override
  String get shortcutFrameRate => 'Frame rate';

  @override
  String get shortcutPlayPause => 'Play or pause';

  @override
  String get shortcutSeek => 'Seek 10 seconds';

  @override
  String get shortcutVolume => 'Volume';

  @override
  String get shortcutMute => 'Mute';

  @override
  String get shortcutFullScreen => 'Full screen';

  @override
  String get shortcutNextEpisode => 'Next episode';

  @override
  String get shortcutSkip => 'Skip intro, recap or credits';

  @override
  String get shortcutPip => 'Picture in picture';

  @override
  String get shortcutFrameStep => 'Step a frame while paused';

  @override
  String get shortcutSubtitleSync => 'Subtitle sync';

  @override
  String get shortcutScreenshot => 'Screenshot';

  @override
  String get shortcutStats => 'Playback stats';

  @override
  String get shortcutAll => 'All shortcuts';

  @override
  String get player => 'Player';

  @override
  String get creditCinemeta => 'Catalogs and metadata, from Stremio';

  @override
  String get creditTorrentio => 'Stream discovery';

  @override
  String get creditDebridNames =>
      'Real-Debrid, AllDebrid, Premiumize, TorBox and Debrid-Link';

  @override
  String get creditDebrid => 'Cached streaming';

  @override
  String get creditIntroDb =>
      'Intro, recap and credits times, from introdb.app, under the Open Database License';

  @override
  String get creditTmdb =>
      'Title details and credits. This product uses the TMDB API but is not endorsed or certified by TMDB.';

  @override
  String get creditMpvNames => 'mpv and media_kit';

  @override
  String get creditMpv => 'Video playback';

  @override
  String get creditFlutter => 'Interface framework';

  @override
  String get creditInter => 'Typeface, SIL Open Font License';

  @override
  String get creditPhosphor => 'Icons, MIT License';

  @override
  String waitingFor(String service) {
    return 'Waiting for $service';
  }

  @override
  String downloadMissingFrom(String service) {
    return 'Download missing from $service';
  }

  @override
  String get readyToPlay => 'Ready to play';

  @override
  String downloadingTo(String service, int percent) {
    return 'Downloading to $service · $percent%';
  }

  @override
  String readyToPlayOn(String service) {
    return 'Ready to play on $service';
  }

  @override
  String serviceUnavailableRetrying(String service) {
    return '$service unavailable · retrying';
  }

  @override
  String episodeAvailable(String code, String title) {
    return '$code · $title is available';
  }

  @override
  String errorNetworkMessage(String service) {
    return 'The connection to $service dropped. Try again or choose another source.';
  }

  @override
  String get errorLinkExpiredMessage =>
      'The download link expired. Try again for a fresh link.';

  @override
  String errorNotReadyMessage(String service) {
    return '$service is preparing this file. Check back later or choose a cached source.';
  }

  @override
  String errorAuthMessage(String service) {
    return '$service rejected the credentials. Check your key in Settings.';
  }

  @override
  String errorNoPremiumMessage(String service) {
    return '$service account needs an active premium subscription.';
  }

  @override
  String errorBlockedMessage(String service) {
    return '$service blocked this connection. Check your network or VPN.';
  }

  @override
  String get errorUnsupportedMessage =>
      'This source could not be played. Choose another source or open it externally.';

  @override
  String get errorUnknownMessage =>
      'Playback stopped. Try again or choose another source.';

  @override
  String get findingStreams => 'Finding streams';

  @override
  String get openingDownload => 'Opening download';

  @override
  String contacting(String service) {
    return 'Contacting $service';
  }

  @override
  String tryingAnotherSource(int attempt, int total) {
    return 'Trying another source ($attempt of $total)';
  }

  @override
  String startingOn(String device) {
    return 'Starting on $device';
  }

  @override
  String get buffering => 'Buffering';

  @override
  String get recapSkipped => 'Recap skipped';

  @override
  String get introSkipped => 'Intro skipped';

  @override
  String get tvVolume => 'TV volume';

  @override
  String get castStarting => 'Starting…';

  @override
  String get castBuffering => 'Buffering…';

  @override
  String get castPlaying => 'Playing';

  @override
  String get castPaused => 'Paused';

  @override
  String get castFinished => 'Finished';

  @override
  String get castStopped => 'Stopped on the TV';

  @override
  String get castFailed => 'The TV stopped playing';

  @override
  String playingOn(String device) {
    return 'Playing on $device';
  }

  @override
  String get stopCasting => 'Stop casting';

  @override
  String subtitlesOffset(String offset) {
    return 'Subtitles $offset';
  }

  @override
  String get screenshotSaved => 'Screenshot saved to Pictures';

  @override
  String get screenshotFailed => 'Could not save the screenshot';

  @override
  String get shortcutMiniplayer => 'Miniplayer';

  @override
  String get sourceIsSlow => 'This source is slow';

  @override
  String bufferingPercent(int percent) {
    return 'Buffering $percent%';
  }

  @override
  String get tryAnotherSource => 'Try another source';

  @override
  String get anotherApp => 'another app';

  @override
  String progressHiddenIn(String player) {
    return 'Maku can’t see your progress in $player.';
  }

  @override
  String progressSavedOnClose(String player) {
    return 'When you close $player, Maku saves where you stopped.';
  }

  @override
  String get playInApp => 'Play in Maku';

  @override
  String get openAgain => 'Open Again';

  @override
  String get sources => 'Sources';

  @override
  String get sourceReady => 'Your source is ready.';

  @override
  String get retryOrChooseAnother => 'Retry this source or choose another.';

  @override
  String get downloadLeavePlayer =>
      'You can leave the player. Check the notification bell for updates.';

  @override
  String get tvCantPlay => 'The TV can’t play this file';

  @override
  String tvCantPlayMessage(String device) {
    return '$device couldn’t open this source. Try another source, or play it here.';
  }

  @override
  String get tvLostStream => 'The TV lost the stream';

  @override
  String tvLostStreamMessage(String device) {
    return '$device stopped answering or couldn’t reach the stream. Try again, or play it here.';
  }

  @override
  String get somethingWentWrong => 'Something went wrong';

  @override
  String connectService(String service) {
    return 'Connect $service';
  }

  @override
  String connectServiceMessage(String service) {
    return 'Maku plays cached sources through your $service account.';
  }

  @override
  String get nothingCachedYet => 'Nothing cached yet';

  @override
  String get nothingCachedYetMessage =>
      'Turn on Show uncached sources in Settings → Sources to see download options.';

  @override
  String get playsOutsideApp => 'Plays outside Maku';

  @override
  String get playsOutsideAppMessage =>
      'Open this source in your preferred player.';

  @override
  String get linksOnly => 'Links only';

  @override
  String get linksOnlyMessage => 'Open one from Sources.';

  @override
  String get addonsDidntAnswer => 'Add-ons didn’t answer';

  @override
  String addonsDidntAnswerMessage(String addons) {
    return '$addons didn’t answer. Try again.';
  }

  @override
  String get noSourcesFound => 'No sources found';

  @override
  String get noSourcesFoundMessage => 'No playable streams for this title yet.';

  @override
  String serviceAccount(String service) {
    return '$service account';
  }

  @override
  String get playNow => 'Play now';

  @override
  String get playHere => 'Play here';

  @override
  String get openMagnetLink => 'Open magnet link';

  @override
  String get openExternally => 'Open externally';

  @override
  String get copyLink => 'Copy link';

  @override
  String get streamLinkCopied => 'Stream link copied';

  @override
  String seconds(String value) {
    return '$value s';
  }

  @override
  String get auto => 'Auto';

  @override
  String trackN(String id) {
    return 'Track $id';
  }

  @override
  String get forced => 'Forced';

  @override
  String get errorNetwork => 'Connection lost';

  @override
  String get errorLinkExpired => 'Link expired';

  @override
  String get errorNotReady => 'Not cached yet';

  @override
  String errorAuth(String service) {
    return '$service sign-in failed';
  }

  @override
  String get errorNoPremium => 'Premium required';

  @override
  String get errorBlocked => 'Connection blocked';

  @override
  String get errorUnsupported => 'Can’t play this file';

  @override
  String get errorUnknown => 'Playback stopped';

  @override
  String get failureNetwork => 'Connection dropped';

  @override
  String get failureNotReady => 'Not cached';

  @override
  String get failureAuth => 'Rejected';

  @override
  String get failureNoPremium => 'No premium';

  @override
  String get failureBlocked => 'Blocked';

  @override
  String get failureUnsupported => 'Can’t play';

  @override
  String get failureUnknown => 'Failed';

  @override
  String get statResolution => 'Resolution';

  @override
  String get statDecoder => 'Decoder';

  @override
  String get statSoftware => 'Software';

  @override
  String get statDropped => 'Dropped';

  @override
  String framesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count frames',
      one: '1 frame',
    );
    return '$_temp0';
  }

  @override
  String get statCache => 'Cache';

  @override
  String get statInput => 'Input';

  @override
  String get statFirstFrame => 'First frame';

  @override
  String get playback => 'Playback';

  @override
  String get audioAndSubtitles => 'Audio and subtitles';

  @override
  String get sleepTimer => 'Sleep timer';

  @override
  String minutesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String get cancelTimer => 'Cancel timer';

  @override
  String get stopAfterThisEpisode => 'Stop after this episode';

  @override
  String get pause => 'Pause';

  @override
  String get nextEpisodeMenu => 'Next Episode';

  @override
  String get startOverMenu => 'Start Over';

  @override
  String get subtitles => 'Subtitles';

  @override
  String get speed => 'Speed';

  @override
  String get normalSpeed => 'Normal';

  @override
  String get exitFullScreenMenu => 'Exit Full Screen';

  @override
  String get fullScreenMenu => 'Full Screen';

  @override
  String get stopCastingMenu => 'Stop Casting';

  @override
  String get castToTvMenu => 'Cast to TV…';

  @override
  String get hideStatsMenu => 'Hide Stats';

  @override
  String get showStatsMenu => 'Show Stats';

  @override
  String get takeScreenshotMenu => 'Take Screenshot';

  @override
  String get copyStreamLinkMenu => 'Copy Stream Link';

  @override
  String get streamLink => 'Stream link';

  @override
  String get keyboardShortcutsMenu => 'Keyboard Shortcuts';

  @override
  String get playbackSettings => 'Playback settings';

  @override
  String sourcesPlaying(String quality) {
    return 'Sources, playing $quality';
  }

  @override
  String get unmute => 'Unmute';

  @override
  String get back10Seconds => 'Back 10 seconds';

  @override
  String get forward10Seconds => 'Forward 10 seconds';

  @override
  String get exitFullScreen => 'Exit full screen';

  @override
  String get startOver => 'Start over';

  @override
  String get seek => 'Seek';

  @override
  String timeOf(String position, String length) {
    return '$position of $length';
  }

  @override
  String percent(int value) {
    return '$value%';
  }

  @override
  String get online => 'Online';

  @override
  String get sync => 'Sync';

  @override
  String get earlier => 'Earlier';

  @override
  String get later => 'Later';

  @override
  String get cachedState => 'cached';

  @override
  String cachedOnShort(String service) {
    return 'Cached on $service';
  }

  @override
  String playNextEpisode(String title) {
    return 'Play next episode, $title';
  }

  @override
  String upNextIn(int seconds) {
    return 'Up next in ${seconds}s';
  }

  @override
  String get chapters => 'Chapters';

  @override
  String get chaptersAndIntroDb => 'Chapters and IntroDB';

  @override
  String get noDownloadsYet => 'No downloads yet';

  @override
  String get noDownloadsYetBody =>
      'Choose Download on a movie, an episode’s menu or a stream to watch it later without a connection.';

  @override
  String connectToDownload(String service) {
    return 'Connect $service in Settings to save movies and episodes on this device.';
  }

  @override
  String get openSettings => 'Open Settings';

  @override
  String get onThisDevice => 'On this device';

  @override
  String pausedCount(int count) {
    return '$count paused';
  }

  @override
  String get nothingDownloading => 'Nothing downloading';

  @override
  String downloadingCount(int count) {
    return '$count downloading';
  }

  @override
  String downloadingOf(int count, int total) {
    return '$count of $total downloading';
  }

  @override
  String peakSpeed(String speed) {
    return 'Peak $speed/s';
  }

  @override
  String amountLeft(String amount) {
    return '$amount left';
  }

  @override
  String aboutToGo(String duration) {
    return 'about $duration to go';
  }

  @override
  String get downloadSpeed => 'Download speed';

  @override
  String get waitingForWifi => 'Waiting for Wi-Fi';

  @override
  String get idle => 'Idle';

  @override
  String get storage => 'Storage';

  @override
  String movieCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count movies',
      one: '1 movie',
    );
    return '$_temp0';
  }

  @override
  String get used => 'used';

  @override
  String usedAndFree(String free) {
    return 'used · $free free';
  }

  @override
  String get downloads => 'Downloads';

  @override
  String get other => 'Other';

  @override
  String get free => 'Free';

  @override
  String get notEnoughSpace => 'Not enough free space to finish';

  @override
  String get largest => 'Largest';

  @override
  String diskUsage(String downloads, String free, Object other) {
    return 'Downloads $downloads, other $other, free $free';
  }

  @override
  String get downloadRemoved => 'Download removed';

  @override
  String get downloadCancelled => 'Download cancelled';

  @override
  String get goToSeries => 'Go to Series';

  @override
  String get goToMovie => 'Go to Movie';

  @override
  String get tryAgainMenu => 'Try Again';

  @override
  String get removeDownload => 'Remove Download';

  @override
  String get cancelDownload => 'Cancel download';

  @override
  String sizeOf(String done, String total) {
    return '$done of $total';
  }

  @override
  String get paused => 'Paused';

  @override
  String get waitingForConnection => 'Waiting for a connection';

  @override
  String durationSeconds(int seconds) {
    return '$seconds s';
  }

  @override
  String durationLeft(String duration) {
    return '$duration left';
  }

  @override
  String minutesShort(int minutes) {
    return '$minutes min';
  }

  @override
  String hoursMinutesShort(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String get restartEpisode => 'Restart Episode';

  @override
  String get playFromBeginning => 'Play from Beginning';

  @override
  String get removeFromWatchlistMenu => 'Remove from Watchlist';

  @override
  String get addToWatchlistMenu => 'Add to Watchlist';

  @override
  String get markAsUnwatchedMenu => 'Mark as Unwatched';

  @override
  String get markAsWatchedMenu => 'Mark as Watched';

  @override
  String get showInRecommendations => 'Show in recommendations';

  @override
  String get notInterested => 'Not interested';

  @override
  String get removeFromContinueWatchingMenu => 'Remove from Continue Watching';

  @override
  String get removedFromContinueWatching => 'Removed from Continue watching';

  @override
  String moreLike(String kind, String genre) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'anime': 'More $genre Anime',
      'series': 'More $genre Series',
      'other': 'More $genre Movies',
    });
    return '$_temp0';
  }

  @override
  String get chooseStreamMenu => 'Choose Stream…';

  @override
  String get markWatchedUpToHere => 'Mark Watched Up to Here';

  @override
  String markedUpTo(String code) {
    return 'Marked $code and earlier as watched';
  }

  @override
  String get watchTrailerMenu => 'Watch Trailer';

  @override
  String get keepItOnTop => 'Keep it on top';

  @override
  String get keepItOnTopBody =>
      'This desktop doesn’t let apps float above other windows. Right-click the video and choose Always on Top.';

  @override
  String get expand => 'Expand';

  @override
  String get pictureInPictureMenu => 'Picture in Picture';

  @override
  String get stop => 'Stop';

  @override
  String miniplayerTitled(String title) {
    return 'Miniplayer, $title';
  }

  @override
  String get backToApp => 'Back to App';

  @override
  String summaryToWatchlist(int count) {
    return '$count to watchlist';
  }

  @override
  String summaryInWatchlist(int count) {
    return '$count in watchlist';
  }

  @override
  String summaryWatched(int count) {
    return '$count watched';
  }

  @override
  String summaryEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count watched episodes',
      one: '1 watched episode',
    );
    return '$_temp0';
  }

  @override
  String summaryInProgress(int count) {
    return '$count in progress';
  }

  @override
  String summaryAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count add-ons',
      one: '1 add-on',
    );
    return '$_temp0';
  }

  @override
  String summaryReminders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reminders',
      one: '1 reminder',
    );
    return '$_temp0';
  }

  @override
  String get summaryPreferences => 'a few saved preferences';

  @override
  String get summaryNothing => 'nothing';

  @override
  String get libraryExported => 'Library exported';

  @override
  String get couldntExportLibrary => 'Couldn’t export the library';

  @override
  String get couldntImportFile => 'Couldn’t import that file';

  @override
  String get couldntOpenFile => 'Couldn’t open that file';

  @override
  String get libraryReplaced => 'Library replaced';

  @override
  String backupSavedAs(String file) {
    return 'Backup saved as $file';
  }

  @override
  String get libraryImported => 'Library imported';

  @override
  String addedSummary(String summary) {
    return 'Added $summary';
  }

  @override
  String get couldntReplaceLibrary => 'Couldn’t replace the library';

  @override
  String get backupFailedNothingChanged =>
      'The backup couldn’t be saved, so nothing changed.';

  @override
  String fileHas(String summary) {
    return 'This file has $summary.';
  }

  @override
  String get alreadyInLibrary =>
      'Everything in this file is already in your library.';

  @override
  String addsSummary(String summary) {
    return 'Adds $summary.';
  }

  @override
  String get merge => 'Merge';

  @override
  String get replace => 'Replace';

  @override
  String get importMode => 'Import mode';

  @override
  String get replaceWarning =>
      'Your library and settings on this device are replaced. A backup is saved first.';

  @override
  String get cancel => 'Cancel';

  @override
  String get lookingForTvs => 'Looking for TVs…';

  @override
  String get searchAgain => 'Search again';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get castFirewallLinux =>
      'A firewall such as ufw can hide them: allow UDP 5353 (mDNS) and 1900 (SSDP) from your network.';

  @override
  String get castFirewallDesktop =>
      'A firewall can hide them: let Maku accept incoming connections.';

  @override
  String get castHelp =>
      'Maku looks for Chromecasts, AirPlay receivers and DLNA TVs on this network. Check the TV is on and on the same Wi-Fi.';

  @override
  String castingTo(String device) {
    return 'Casting to $device';
  }

  @override
  String get couldntLoadThis => 'Couldn’t load this';

  @override
  String get catalogNoTitles => 'No titles in this catalog yet.';

  @override
  String get speedChartEmpty => 'Download speed: no data yet';

  @override
  String speedChartLabel(String peak) {
    return 'Download speed over the last few minutes, peak $peak a second';
  }

  @override
  String agoTime(String time) {
    return '$time ago';
  }

  @override
  String get now => 'Now';

  @override
  String get lastDownload => 'Last download';

  @override
  String get speedChartHint => 'The speed shows here while something downloads';

  @override
  String get nowLower => 'now';

  @override
  String get atTheEnd => 'at the end';

  @override
  String minutesSecondsShort(int minutes, int seconds) {
    return '$minutes min $seconds s';
  }

  @override
  String get reset => 'Reset';

  @override
  String get subtitlePreviewText =>
      'You said this would only take a minute.\nIt never takes a minute.';

  @override
  String get apiToken => 'API token';

  @override
  String get apiKey => 'API key';

  @override
  String get debridService => 'Debrid service';

  @override
  String debridRejectedToken(String service, String token) {
    return '$service didn’t accept that $token';
  }

  @override
  String debridBlocked(String service) {
    return '$service blocked this connection';
  }

  @override
  String debridNeedsPremium(String service) {
    return '$service needs a premium account for this';
  }

  @override
  String couldntReach(String service) {
    return 'Couldn’t reach $service';
  }

  @override
  String debridServiceNamed(String service) {
    return 'Debrid service: $service';
  }

  @override
  String get keyRejected => 'Key rejected';

  @override
  String get premiumRequired => 'Premium required';

  @override
  String get connectionBlocked => 'Connection blocked';

  @override
  String cantReach(String service) {
    return 'Can’t reach $service';
  }

  @override
  String get accountProblem => 'Account problem';

  @override
  String get connected => 'Connected';

  @override
  String get premium => 'Premium';

  @override
  String get endsToday => 'ends today';

  @override
  String daysLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days left',
      one: '1 day left',
    );
    return '$_temp0';
  }

  @override
  String pasteTokenFirst(String token) {
    return 'Paste your $token first';
  }

  @override
  String get keyringSaveFailed =>
      'Couldn’t save the key to your system keyring';

  @override
  String get keyringRemoveFailed =>
      'Couldn’t remove the key from your system keyring';

  @override
  String get renewPremium => 'Renew premium';

  @override
  String get update => 'Update';

  @override
  String get checkAgain => 'Check again';

  @override
  String get service => 'Service';

  @override
  String get connect => 'Connect';

  @override
  String untilDate(String date) {
    return 'until $date';
  }

  @override
  String get signOut => 'Sign out';

  @override
  String get connectDebridService => 'Connect a debrid service';

  @override
  String get toPlayInApp => 'to play in Maku';

  @override
  String get premiumEndsToday => 'Premium ends today';

  @override
  String premiumEndsIn(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Premium ends in $count days',
      one: 'Premium ends tomorrow',
    );
    return '$_temp0';
  }

  @override
  String get manage => 'Manage';

  @override
  String getYourToken(String token) {
    return 'Get your $token';
  }

  @override
  String pasteToken(String token) {
    return 'Paste $token';
  }

  @override
  String get blurbRealDebrid => 'The most widely used, with the largest cache.';

  @override
  String get blurbAllDebrid => 'A large cache and many supported file hosts.';

  @override
  String get blurbPremiumize => 'Cloud storage and Usenet in one plan.';

  @override
  String get blurbTorBox => 'A newer service with fast downloads and Usenet.';

  @override
  String get blurbDebridLink => 'A European service with a built-in seedbox.';

  @override
  String get welcomeTitle => 'Welcome to Maku';

  @override
  String onboardingRejectedToken(String service, String token) {
    return '$service didn’t accept that $token. Check you copied all of it.';
  }

  @override
  String onboardingBlocked(String service) {
    return '$service blocked this connection. Try turning off your VPN.';
  }

  @override
  String onboardingNeedsPremium(String service) {
    return '$service needs a premium account for this.';
  }

  @override
  String onboardingCouldntReach(String service) {
    return 'Couldn’t reach $service. Check your connection and try again.';
  }

  @override
  String get getStarted => 'Get started';

  @override
  String get continueAction => 'Continue';

  @override
  String get startWatching => 'Start watching';

  @override
  String get chooseYourService => 'Choose your service';

  @override
  String get chooseServiceBody =>
      'Maku doesn’t host any video. It finds sources through Torrentio, and a debrid service turns them into direct, high-speed streams. Pick the one you have an account with.';

  @override
  String get switchServicesLater =>
      'You can switch services later in Settings.';

  @override
  String connectServiceBody(String service) {
    return 'Maku plays through your $service account. Playback starts in seconds and nothing is torrented from your computer.';
  }

  @override
  String signInStep(String service) {
    return 'Sign in to $service. Playing needs a premium plan.';
  }

  @override
  String copyTokenStep(String token) {
    return 'Copy the $token from your account.';
  }

  @override
  String openTokenPage(String token) {
    return 'Open $token page';
  }

  @override
  String get pasteItHere => 'Paste it here.';

  @override
  String keptInKeyring(String service) {
    return 'Kept in your system keyring and only sent to $service and Torrentio.';
  }

  @override
  String get welcomeBody =>
      'Movies and series in one calm place. Find something to watch, keep track of what you’ve seen, and play it right here.';

  @override
  String get featureDiscover =>
      'What’s popular, top rated and new, by genre or year.';

  @override
  String get featureTrackTitle => 'Keep track';

  @override
  String get featureTrack =>
      'A watchlist, Continue watching, and a calendar of new episodes.';

  @override
  String get featurePlayTitle => 'Press Play';

  @override
  String get featurePlay =>
      'Maku picks the best source for your screen and plays it in its own player.';

  @override
  String get featureAddons =>
      'Works with Stremio add-ons for more sources and subtitles.';

  @override
  String signedInTo(String service) {
    return 'Signed in to $service.';
  }

  @override
  String signedInAs(String service, String name) {
    return 'Signed in to $service as $name.';
  }

  @override
  String get allSet => 'You’re all set';

  @override
  String streamsWontPlay(String problem) {
    return '$problem. Streams won’t play until this is fixed.';
  }

  @override
  String get premiumActive => 'Premium is active.';

  @override
  String premiumUntil(String date) {
    return 'Premium until $date.';
  }

  @override
  String get tipSearch => 'Search for any movie, series or person';

  @override
  String get tipRightClick => 'Any title, for more options';

  @override
  String connectedAs(String name) {
    return 'Connected as $name';
  }

  @override
  String get change => 'Change';

  @override
  String get rightClick => 'Right-click';

  @override
  String stepOf(int current, int total) {
    return 'Step $current of $total';
  }

  @override
  String get connectDebridToDownload => 'Connect a debrid service to download';

  @override
  String downloadsSavedFrom(String service) {
    return 'Downloads are saved from $service links.';
  }

  @override
  String get preparingDownload => 'Preparing download';

  @override
  String get waitsForWifi => 'waits for Wi-Fi';

  @override
  String noCachedSource(String service) {
    return 'No cached $service source was found. Pick one from Streams.';
  }

  @override
  String get couldntDownload => 'Couldn’t download';

  @override
  String get checkConnectionTryAgain => 'Check your connection and try again.';

  @override
  String get waitingForWifiOrConnection => 'Waiting for Wi-Fi or a connection';

  @override
  String get queued => 'Queued';

  @override
  String bytesOf(String done, String total) {
    return '$done of $total';
  }

  @override
  String get pauseDownload => 'Pause download';

  @override
  String get resumeDownload => 'Resume download';

  @override
  String get downloadEpisode => 'Download Episode';

  @override
  String get downloadForOffline => 'Download for offline';

  @override
  String get removeDownloadItem => 'Remove download';

  @override
  String get languageMultiple => 'Multiple languages';

  @override
  String get languageDualAudio => 'Dual audio';

  @override
  String get languageLatinSpanish => 'Latin Spanish';

  @override
  String get languageCantonese => 'Cantonese';

  @override
  String get languageCzech => 'Czech';

  @override
  String get languageSlovak => 'Slovak';

  @override
  String get languageDanish => 'Danish';

  @override
  String get languageSwedish => 'Swedish';

  @override
  String get languageNorwegian => 'Norwegian';

  @override
  String get languageFinnish => 'Finnish';

  @override
  String get languageThai => 'Thai';

  @override
  String get languageGreek => 'Greek';

  @override
  String get languageHungarian => 'Hungarian';

  @override
  String get languageRomanian => 'Romanian';

  @override
  String get languageBulgarian => 'Bulgarian';

  @override
  String get languageCroatian => 'Croatian';

  @override
  String get languageSerbian => 'Serbian';

  @override
  String get languageHebrew => 'Hebrew';

  @override
  String get languageVietnamese => 'Vietnamese';

  @override
  String get languageIndonesian => 'Indonesian';

  @override
  String get languageMalay => 'Malay';

  @override
  String get languageFilipino => 'Filipino';

  @override
  String get languagePersian => 'Persian';

  @override
  String get languageUrdu => 'Urdu';

  @override
  String get languageLithuanian => 'Lithuanian';

  @override
  String get languageLatvian => 'Latvian';

  @override
  String get languageEstonian => 'Estonian';

  @override
  String get matchesQualitySetting => 'Matches your quality setting';

  @override
  String qualityFallback(String quality, String target) {
    return '$quality fallback for $target';
  }

  @override
  String get dataSaver => 'Data saver';

  @override
  String get sizeUnknown => 'Size unknown';

  @override
  String get directSource => 'Direct source';

  @override
  String get seedCountUnknown => 'Seed count unknown';

  @override
  String apiAnswered(String service, String status) {
    return '$service answered $status';
  }

  @override
  String apiTookTooLong(String service) {
    return '$service took too long to answer';
  }

  @override
  String apiNoRecord(String service, String id) {
    return '$service has no record of $id';
  }

  @override
  String apiDebridManifest(String service) {
    return 'Connect $service from Settings instead of installing a manifest with a token';
  }

  @override
  String apiNoManifestAt(String host) {
    return 'No add-on manifest at $host';
  }

  @override
  String get apiNoManifestHere => 'No add-on manifest at that address';

  @override
  String get apiNotManifest =>
      'That URL doesn’t serve a Stremio add-on manifest';

  @override
  String get couldntReachAddon => 'Couldn’t reach that add-on';

  @override
  String get searchFailed => 'Search didn’t work. Try again.';

  @override
  String get watchSubscription => 'Subscription';

  @override
  String get watchFree => 'Free';

  @override
  String get watchFreeWithAds => 'Free with ads';

  @override
  String get watchRentOrBuy => 'Rent or buy';

  @override
  String get watchRent => 'Rent';

  @override
  String get watchBuy => 'Buy';

  @override
  String get watchSubAndDub => 'Sub and dub';

  @override
  String get watchSubtitled => 'Subtitled';

  @override
  String get offlineFileRemoved => 'The file was removed. Download it again.';

  @override
  String get offlineCouldNotStart => 'The download could not start.';

  @override
  String get offlineNoConnection => 'No connection. Resume to try again.';

  @override
  String get offlineNoSpace => 'Not enough free space.';

  @override
  String offlineServerRefused(String code) {
    return 'The server refused the download (HTTP $code).';
  }

  @override
  String get offlineFailed => 'The download failed. Resume to try again.';

  @override
  String get offlineFileMissing =>
      'The finished file is missing. Download it again.';

  @override
  String get downloadedForOffline => 'Downloaded for offline';

  @override
  String get noPlayerChosen => 'No player chosen';

  @override
  String get couldntOpenThePlayer => 'Couldn’t open the player';

  @override
  String couldntStartPlayer(String player) {
    return 'Couldn’t start $player';
  }

  @override
  String couldntOpenPlayer(String player) {
    return 'Couldn’t open $player';
  }

  @override
  String get hashMatch => 'Hash match';

  @override
  String get filenameMatch => 'Filename match';

  @override
  String castUnreachable(String device) {
    return 'Couldn’t reach $device. Check it is on and on the same network.';
  }

  @override
  String castLost(String device) {
    return 'Lost the connection to $device.';
  }

  @override
  String castNeedsPairing(String device) {
    return '$device needs pairing or a password, which Maku can’t do yet.';
  }

  @override
  String get libraryNotMaku => 'This file isn’t a Maku library.';

  @override
  String get libraryNewerVersion =>
      'This library was exported by a newer version of Maku. Update Maku to import it.';

  @override
  String get libraryTooLarge => 'This file is too large to be a Maku library.';

  @override
  String get close => 'Close';

  @override
  String get save => 'Save';

  @override
  String get seeAll => 'See all';

  @override
  String get loadingEllipsis => 'Loading…';

  @override
  String get noMatches => 'No matches';

  @override
  String get chooseEllipsis => 'Choose…';

  @override
  String get dismiss => 'Dismiss';

  @override
  String get verified => 'Verified';

  @override
  String get minimize => 'Minimize';

  @override
  String get maximize => 'Maximize';

  @override
  String get restore => 'Restore';

  @override
  String get scrollLeft => 'Scroll left';

  @override
  String get scrollRight => 'Scroll right';

  @override
  String get loading => 'Loading';

  @override
  String countUnread(String label, int count) {
    return '$label, $count unread';
  }

  @override
  String ratedOutOf10(String rating) {
    return 'Rated $rating out of 10';
  }

  @override
  String get settingsGroupSync => 'Sync';

  @override
  String get settingSync => 'Sync';

  @override
  String get settingSyncCode => 'Sync code';

  @override
  String get settingSyncServer => 'Sync server';

  @override
  String get syncIntro =>
      'Keep your watchlist, progress and history the same on every device. The library is encrypted on this device before it\'s sent, so the server can\'t read it.';

  @override
  String get syncStart => 'Start syncing';

  @override
  String get syncJoin => 'Join';

  @override
  String get syncHaveCode => 'Have a code from another device?';

  @override
  String get syncCodeHint => 'XXXXX-XXXXX-XXXXX-XXXXX';

  @override
  String get syncServerHint => 'https://sync.example.com';

  @override
  String get syncEnterCode =>
      'Enter the sync code from your other device first';

  @override
  String get syncCodeDescription =>
      'Enter this code on your other devices. Anyone with it can see your library, so keep it private.';

  @override
  String get syncNow => 'Sync now';

  @override
  String get syncing => 'Syncing…';

  @override
  String get syncedJustNow => 'Synced just now';

  @override
  String syncedAgo(String time) {
    return 'Synced $time ago';
  }

  @override
  String get syncOn => 'On';

  @override
  String get syncTurnOff => 'Turn off';

  @override
  String get syncTurnOffTitle => 'Turn off sync on this device?';

  @override
  String get syncTurnOffDescription =>
      'The library here stays as it is. Other devices keep syncing with each other.';

  @override
  String get syncEraseTitle => 'Delete the synced library?';

  @override
  String get syncEraseDescription =>
      'Deletes the encrypted copy on the server and turns off sync here. Each device keeps its own library, but they stop syncing.';

  @override
  String get syncErase => 'Delete from server';

  @override
  String get syncCodeLabel => 'Sync code';

  @override
  String get copy => 'Copy';

  @override
  String get hide => 'Hide';

  @override
  String get syncNoServer =>
      'This build has no sync server. Enter the address of one.';

  @override
  String get syncOffline => 'Couldn\'t reach the sync server.';

  @override
  String get syncServerError =>
      'The sync server had a problem. Try again later.';

  @override
  String get syncCodeNotFound =>
      'No library uses this code. Check it and try again.';

  @override
  String get syncTooLarge => 'The library is too large to sync.';

  @override
  String get syncNewerVersion =>
      'A newer version of Maku synced this library. Update Maku to keep syncing.';

  @override
  String get syncDamaged => 'The synced library can\'t be read with this code.';
}

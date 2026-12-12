import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Maku'**
  String get appTitle;

  /// No description provided for @tabHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get tabHome;

  /// No description provided for @tabDiscover.
  ///
  /// In en, this message translates to:
  /// **'Discover'**
  String get tabDiscover;

  /// No description provided for @tabLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get tabLibrary;

  /// No description provided for @tabDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get tabDownloads;

  /// No description provided for @tabCalendar.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get tabCalendar;

  /// No description provided for @tabAddons.
  ///
  /// In en, this message translates to:
  /// **'Add-ons'**
  String get tabAddons;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// No description provided for @daysAgoShort.
  ///
  /// In en, this message translates to:
  /// **'{days}d'**
  String daysAgoShort(int days);

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @notificationsUnread.
  ///
  /// In en, this message translates to:
  /// **'Notifications (unread)'**
  String get notificationsUnread;

  /// No description provided for @downloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed'**
  String get downloadFailed;

  /// No description provided for @downloadPaused.
  ///
  /// In en, this message translates to:
  /// **'Download paused'**
  String get downloadPaused;

  /// No description provided for @downloadWaiting.
  ///
  /// In en, this message translates to:
  /// **'Download waiting'**
  String get downloadWaiting;

  /// No description provided for @downloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get downloading;

  /// No description provided for @moreDownloading.
  ///
  /// In en, this message translates to:
  /// **'{count} more downloading'**
  String moreDownloading(int count);

  /// No description provided for @openDownloads.
  ///
  /// In en, this message translates to:
  /// **'Open Downloads'**
  String get openDownloads;

  /// No description provided for @downloaded.
  ///
  /// In en, this message translates to:
  /// **'Downloaded'**
  String get downloaded;

  /// No description provided for @couldntCheckNewEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check for new episodes'**
  String get couldntCheckNewEpisodes;

  /// No description provided for @notificationsEmptyNoSeries.
  ///
  /// In en, this message translates to:
  /// **'Add series to your watchlist to hear about new episodes here.'**
  String get notificationsEmptyNoSeries;

  /// No description provided for @notificationsEmptyCaughtUp.
  ///
  /// In en, this message translates to:
  /// **'You\'re all caught up. New episodes from your library show up here.'**
  String get notificationsEmptyCaughtUp;

  /// No description provided for @nowAvailable.
  ///
  /// In en, this message translates to:
  /// **'Now available'**
  String get nowAvailable;

  /// No description provided for @newEpisode.
  ///
  /// In en, this message translates to:
  /// **'New episode'**
  String get newEpisode;

  /// No description provided for @quoted.
  ///
  /// In en, this message translates to:
  /// **'“{text}”'**
  String quoted(String text);

  /// No description provided for @playEpisode.
  ///
  /// In en, this message translates to:
  /// **'Play {episode}'**
  String playEpisode(String episode);

  /// No description provided for @goToTitle.
  ///
  /// In en, this message translates to:
  /// **'Go to {title}'**
  String goToTitle(String title);

  /// No description provided for @markAsUnread.
  ///
  /// In en, this message translates to:
  /// **'Mark as Unread'**
  String get markAsUnread;

  /// No description provided for @markAsRead.
  ///
  /// In en, this message translates to:
  /// **'Mark as Read'**
  String get markAsRead;

  /// No description provided for @markEpisodeAsWatched.
  ///
  /// In en, this message translates to:
  /// **'Mark Episode as Watched'**
  String get markEpisodeAsWatched;

  /// No description provided for @markAllAsRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all as read'**
  String get markAllAsRead;

  /// No description provided for @unreadNote.
  ///
  /// In en, this message translates to:
  /// **'Unread: {title}. {body}'**
  String unreadNote(String title, String body);

  /// No description provided for @browse.
  ///
  /// In en, this message translates to:
  /// **'Browse'**
  String get browse;

  /// No description provided for @continueWatching.
  ///
  /// In en, this message translates to:
  /// **'Continue watching'**
  String get continueWatching;

  /// No description provided for @anime.
  ///
  /// In en, this message translates to:
  /// **'Anime'**
  String get anime;

  /// No description provided for @movies.
  ///
  /// In en, this message translates to:
  /// **'Movies'**
  String get movies;

  /// No description provided for @series.
  ///
  /// In en, this message translates to:
  /// **'Series'**
  String get series;

  /// No description provided for @open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get open;

  /// No description provided for @openId.
  ///
  /// In en, this message translates to:
  /// **'Open {id}'**
  String openId(String id);

  /// No description provided for @couldntOpenId.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open {id}'**
  String couldntOpenId(String id);

  /// No description provided for @builtIntoMaku.
  ///
  /// In en, this message translates to:
  /// **'{name} is built into Maku'**
  String builtIntoMaku(String name);

  /// No description provided for @addonProvides.
  ///
  /// In en, this message translates to:
  /// **'Provides {resources}.'**
  String addonProvides(String resources);

  /// No description provided for @addonInstalled.
  ///
  /// In en, this message translates to:
  /// **'{name} installed'**
  String addonInstalled(String name);

  /// No description provided for @couldntInstallAddon.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t install that add-on'**
  String get couldntInstallAddon;

  /// No description provided for @goTo.
  ///
  /// In en, this message translates to:
  /// **'Go to'**
  String get goTo;

  /// No description provided for @recent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get recent;

  /// No description provided for @resume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get resume;

  /// No description provided for @link.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get link;

  /// No description provided for @installAddon.
  ///
  /// In en, this message translates to:
  /// **'Install add-on'**
  String get installAddon;

  /// No description provided for @install.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get install;

  /// No description provided for @openMagnetElsewhere.
  ///
  /// In en, this message translates to:
  /// **'Open magnet link in another app'**
  String get openMagnetElsewhere;

  /// No description provided for @openLinkElsewhere.
  ///
  /// In en, this message translates to:
  /// **'Open link in another app'**
  String get openLinkElsewhere;

  /// No description provided for @exportLibrary.
  ///
  /// In en, this message translates to:
  /// **'Export library'**
  String get exportLibrary;

  /// No description provided for @importLibrary.
  ///
  /// In en, this message translates to:
  /// **'Import library'**
  String get importLibrary;

  /// No description provided for @cast.
  ///
  /// In en, this message translates to:
  /// **'Cast'**
  String get cast;

  /// No description provided for @castToTv.
  ///
  /// In en, this message translates to:
  /// **'Cast to a TV'**
  String get castToTv;

  /// No description provided for @disconnectFrom.
  ///
  /// In en, this message translates to:
  /// **'Disconnect from {device}'**
  String disconnectFrom(String device);

  /// No description provided for @genreMovies.
  ///
  /// In en, this message translates to:
  /// **'{genre} movies'**
  String genreMovies(String genre);

  /// No description provided for @paletteHintCompact.
  ///
  /// In en, this message translates to:
  /// **'Search titles or paste a link'**
  String get paletteHintCompact;

  /// No description provided for @paletteHint.
  ///
  /// In en, this message translates to:
  /// **'Search movies and series, or paste a link or IMDb id'**
  String get paletteHint;

  /// No description provided for @clearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get clearSearch;

  /// No description provided for @closeSearch.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get closeSearch;

  /// No description provided for @searching.
  ///
  /// In en, this message translates to:
  /// **'Searching'**
  String get searching;

  /// No description provided for @noTitlesMatch.
  ///
  /// In en, this message translates to:
  /// **'No titles match “{query}”.'**
  String noTitlesMatch(String query);

  /// No description provided for @keepTypingToSearch.
  ///
  /// In en, this message translates to:
  /// **'Keep typing to search titles.'**
  String get keepTypingToSearch;

  /// No description provided for @navigate.
  ///
  /// In en, this message translates to:
  /// **'Navigate'**
  String get navigate;

  /// No description provided for @seasonN.
  ///
  /// In en, this message translates to:
  /// **'Season {season}'**
  String seasonN(int season);

  /// No description provided for @statusEnded.
  ///
  /// In en, this message translates to:
  /// **'Ended'**
  String get statusEnded;

  /// No description provided for @statusContinuing.
  ///
  /// In en, this message translates to:
  /// **'Continuing'**
  String get statusContinuing;

  /// No description provided for @statusUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get statusUpcoming;

  /// No description provided for @durationHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m'**
  String durationHoursMinutes(int hours, int minutes);

  /// No description provided for @durationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m'**
  String durationMinutes(int minutes);

  /// No description provided for @seriesOne.
  ///
  /// In en, this message translates to:
  /// **'Series'**
  String get seriesOne;

  /// No description provided for @movie.
  ///
  /// In en, this message translates to:
  /// **'Movie'**
  String get movie;

  /// No description provided for @animeMovie.
  ///
  /// In en, this message translates to:
  /// **'Anime movie'**
  String get animeMovie;

  /// No description provided for @animeSpecial.
  ///
  /// In en, this message translates to:
  /// **'Anime special'**
  String get animeSpecial;

  /// No description provided for @episodeCountTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Episode} other{{count} Episodes}}'**
  String episodeCountTitle(int count);

  /// No description provided for @seasonCountTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Season} other{{count} Seasons}}'**
  String seasonCountTitle(int count);

  /// No description provided for @episodeCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 episode} other{{count} episodes}}'**
  String episodeCount(int count);

  /// No description provided for @specialN.
  ///
  /// In en, this message translates to:
  /// **'Special {number}'**
  String specialN(int number);

  /// No description provided for @episodeN.
  ///
  /// In en, this message translates to:
  /// **'Episode {number}'**
  String episodeN(int number);

  /// No description provided for @seasonEpisodeCode.
  ///
  /// In en, this message translates to:
  /// **'S{season} · E{episode}'**
  String seasonEpisodeCode(int season, int episode);

  /// No description provided for @specials.
  ///
  /// In en, this message translates to:
  /// **'Specials'**
  String get specials;

  /// No description provided for @upNext.
  ///
  /// In en, this message translates to:
  /// **'Up next'**
  String get upNext;

  /// No description provided for @almostDone.
  ///
  /// In en, this message translates to:
  /// **'Almost done'**
  String get almostDone;

  /// No description provided for @timeLeft.
  ///
  /// In en, this message translates to:
  /// **'{time} left'**
  String timeLeft(String time);

  /// No description provided for @resourceCatalogs.
  ///
  /// In en, this message translates to:
  /// **'Catalogs'**
  String get resourceCatalogs;

  /// No description provided for @resourceMetadata.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get resourceMetadata;

  /// No description provided for @resourceStreams.
  ///
  /// In en, this message translates to:
  /// **'Streams'**
  String get resourceStreams;

  /// No description provided for @resourceSubtitles.
  ///
  /// In en, this message translates to:
  /// **'Subtitles'**
  String get resourceSubtitles;

  /// No description provided for @catalogPopular.
  ///
  /// In en, this message translates to:
  /// **'Popular'**
  String get catalogPopular;

  /// No description provided for @catalogFeatured.
  ///
  /// In en, this message translates to:
  /// **'Featured'**
  String get catalogFeatured;

  /// No description provided for @catalogNewReleases.
  ///
  /// In en, this message translates to:
  /// **'New releases'**
  String get catalogNewReleases;

  /// No description provided for @episodesLeft.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 episode left} other{{count} episodes left}}'**
  String episodesLeft(int count);

  /// No description provided for @caughtUp.
  ///
  /// In en, this message translates to:
  /// **'Caught up'**
  String get caughtUp;

  /// No description provided for @ended.
  ///
  /// In en, this message translates to:
  /// **'Ended'**
  String get ended;

  /// No description provided for @scheduleUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Schedule unavailable'**
  String get scheduleUnavailable;

  /// No description provided for @allSeries.
  ///
  /// In en, this message translates to:
  /// **'All series'**
  String get allSeries;

  /// No description provided for @episodesLeftFilter.
  ///
  /// In en, this message translates to:
  /// **'Episodes left'**
  String get episodesLeftFilter;

  /// No description provided for @sortRecentlyAdded.
  ///
  /// In en, this message translates to:
  /// **'Recently added'**
  String get sortRecentlyAdded;

  /// No description provided for @sortTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get sortTitle;

  /// No description provided for @sortRating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get sortRating;

  /// No description provided for @sortReleaseYear.
  ///
  /// In en, this message translates to:
  /// **'Release year'**
  String get sortReleaseYear;

  /// No description provided for @watchlistEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your watchlist is empty'**
  String get watchlistEmptyTitle;

  /// No description provided for @watchlistEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Save movies and series from anywhere with the bookmark button and they’ll wait for you here.'**
  String get watchlistEmptyBody;

  /// No description provided for @inProgressEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing in progress'**
  String get inProgressEmptyTitle;

  /// No description provided for @inProgressEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Anything you start watching shows up here so you can pick up where you left off.'**
  String get inProgressEmptyBody;

  /// No description provided for @historyEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No dated watches yet'**
  String get historyEmptyTitle;

  /// No description provided for @historyEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Finish a movie or episode to start your timeline.'**
  String get historyEmptyBody;

  /// No description provided for @seriesEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No series yet'**
  String get seriesEmptyTitle;

  /// No description provided for @seriesEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Save or watch a series to see its progress.'**
  String get seriesEmptyBody;

  /// No description provided for @watchedEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No watch history yet'**
  String get watchedEmptyTitle;

  /// No description provided for @watchedEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Titles you finish, or mark as watched, are listed here.'**
  String get watchedEmptyBody;

  /// No description provided for @watchlist.
  ///
  /// In en, this message translates to:
  /// **'Watchlist'**
  String get watchlist;

  /// No description provided for @inProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get inProgress;

  /// No description provided for @watched.
  ///
  /// In en, this message translates to:
  /// **'Watched'**
  String get watched;

  /// No description provided for @seriesProgress.
  ///
  /// In en, this message translates to:
  /// **'Series progress'**
  String get seriesProgress;

  /// No description provided for @history.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get history;

  /// No description provided for @searchLibrary.
  ///
  /// In en, this message translates to:
  /// **'Search library'**
  String get searchLibrary;

  /// No description provided for @progress.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get progress;

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @sort.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get sort;

  /// No description provided for @noMatchingTitles.
  ///
  /// In en, this message translates to:
  /// **'No matching titles'**
  String get noMatchingTitles;

  /// No description provided for @noMatchingTitlesBody.
  ///
  /// In en, this message translates to:
  /// **'Nothing here matches your search and filters.'**
  String get noMatchingTitlesBody;

  /// No description provided for @clearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get clearFilters;

  /// No description provided for @browseDiscover.
  ///
  /// In en, this message translates to:
  /// **'Browse Discover'**
  String get browseDiscover;

  /// No description provided for @removeFromWatchlist.
  ///
  /// In en, this message translates to:
  /// **'Remove {title} from watchlist'**
  String removeFromWatchlist(String title);

  /// No description provided for @addToWatchlist.
  ///
  /// In en, this message translates to:
  /// **'Add {title} to watchlist'**
  String addToWatchlist(String title);

  /// No description provided for @newEpisodes.
  ///
  /// In en, this message translates to:
  /// **'New episodes'**
  String get newEpisodes;

  /// No description provided for @top10Movies.
  ///
  /// In en, this message translates to:
  /// **'Top 10 movies'**
  String get top10Movies;

  /// No description provided for @top10Series.
  ///
  /// In en, this message translates to:
  /// **'Top 10 series'**
  String get top10Series;

  /// No description provided for @newMovies.
  ///
  /// In en, this message translates to:
  /// **'New movies'**
  String get newMovies;

  /// No description provided for @newSeries.
  ///
  /// In en, this message translates to:
  /// **'New series'**
  String get newSeries;

  /// No description provided for @topGenreSeries.
  ///
  /// In en, this message translates to:
  /// **'Top {genre} series'**
  String topGenreSeries(String genre);

  /// No description provided for @topGenreMovies.
  ///
  /// In en, this message translates to:
  /// **'Top {genre} movies'**
  String topGenreMovies(String genre);

  /// No description provided for @topRatedMovies.
  ///
  /// In en, this message translates to:
  /// **'Top rated movies'**
  String get topRatedMovies;

  /// No description provided for @topRatedSeries.
  ///
  /// In en, this message translates to:
  /// **'Top rated series'**
  String get topRatedSeries;

  /// No description provided for @trendingAnime.
  ///
  /// In en, this message translates to:
  /// **'Trending anime'**
  String get trendingAnime;

  /// No description provided for @airingAnime.
  ///
  /// In en, this message translates to:
  /// **'Airing anime'**
  String get airingAnime;

  /// No description provided for @browseMoviesByGenre.
  ///
  /// In en, this message translates to:
  /// **'Browse movies by genre'**
  String get browseMoviesByGenre;

  /// No description provided for @browseGenreSeries.
  ///
  /// In en, this message translates to:
  /// **'Browse {genre} Series'**
  String browseGenreSeries(String genre);

  /// No description provided for @browseGenreMovies.
  ///
  /// In en, this message translates to:
  /// **'Browse {genre} Movies'**
  String browseGenreMovies(String genre);

  /// No description provided for @browseGenre.
  ///
  /// In en, this message translates to:
  /// **'Browse {genre}'**
  String browseGenre(String genre);

  /// No description provided for @resumeEpisode.
  ///
  /// In en, this message translates to:
  /// **'Resume {episode}'**
  String resumeEpisode(String episode);

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @inWatchlist.
  ///
  /// In en, this message translates to:
  /// **'In watchlist'**
  String get inWatchlist;

  /// No description provided for @details.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get details;

  /// No description provided for @featureTitle.
  ///
  /// In en, this message translates to:
  /// **'Feature {title}'**
  String featureTitle(String title);

  /// No description provided for @latest.
  ///
  /// In en, this message translates to:
  /// **'Latest'**
  String get latest;

  /// No description provided for @loadMoreTitles.
  ///
  /// In en, this message translates to:
  /// **'Load more titles'**
  String get loadMoreTitles;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @noSubjectFound.
  ///
  /// In en, this message translates to:
  /// **'{subject, select, anime{No anime found} movies{No movies found} other{No series found}}'**
  String noSubjectFound(String subject);

  /// No description provided for @catalogEmpty.
  ///
  /// In en, this message translates to:
  /// **'This catalog is empty. Choose another catalog to keep browsing.'**
  String get catalogEmpty;

  /// No description provided for @noSubjectMatching.
  ///
  /// In en, this message translates to:
  /// **'{subject, select, anime{There are no anime matching {genre} in this catalog.} movies{There are no movies matching {genre} in this catalog.} other{There are no series matching {genre} in this catalog.}}'**
  String noSubjectMatching(String subject, String genre);

  /// No description provided for @clearFilter.
  ///
  /// In en, this message translates to:
  /// **'Clear filter'**
  String get clearFilter;

  /// No description provided for @catalogTopRated.
  ///
  /// In en, this message translates to:
  /// **'Top rated'**
  String get catalogTopRated;

  /// No description provided for @catalogAiring.
  ///
  /// In en, this message translates to:
  /// **'Airing'**
  String get catalogAiring;

  /// No description provided for @catalogNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get catalogNew;

  /// No description provided for @catalog.
  ///
  /// In en, this message translates to:
  /// **'Catalog'**
  String get catalog;

  /// No description provided for @type.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get type;

  /// No description provided for @scrollBack.
  ///
  /// In en, this message translates to:
  /// **'Scroll back'**
  String get scrollBack;

  /// No description provided for @more.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// No description provided for @rankedTitle.
  ///
  /// In en, this message translates to:
  /// **'Number {rank}, {title}'**
  String rankedTitle(int rank, String title);

  /// No description provided for @numberAbbrev.
  ///
  /// In en, this message translates to:
  /// **'No.'**
  String get numberAbbrev;

  /// No description provided for @tomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get tomorrow;

  /// No description provided for @checkingAirDates.
  ///
  /// In en, this message translates to:
  /// **'Checking air dates'**
  String get checkingAirDates;

  /// No description provided for @dateRange.
  ///
  /// In en, this message translates to:
  /// **'{start} – {end}'**
  String dateRange(String start, String end);

  /// No description provided for @calendarPopularNoLibrary.
  ///
  /// In en, this message translates to:
  /// **'Popular series. Add series to your library to see their episodes here.'**
  String get calendarPopularNoLibrary;

  /// No description provided for @calendarPopularQuiet.
  ///
  /// In en, this message translates to:
  /// **'Popular series. None in your library air in the next three weeks.'**
  String get calendarPopularQuiet;

  /// No description provided for @showingDay.
  ///
  /// In en, this message translates to:
  /// **'Showing {day}'**
  String showingDay(String day);

  /// No description provided for @showAllDays.
  ///
  /// In en, this message translates to:
  /// **'Show all days'**
  String get showAllDays;

  /// No description provided for @nothingAiringSoon.
  ///
  /// In en, this message translates to:
  /// **'Nothing airing soon'**
  String get nothingAiringSoon;

  /// No description provided for @nothingAiringThisDay.
  ///
  /// In en, this message translates to:
  /// **'Nothing airing this day'**
  String get nothingAiringThisDay;

  /// No description provided for @calendarEmptyLibrary.
  ///
  /// In en, this message translates to:
  /// **'None of your series have episodes in the next three weeks.'**
  String get calendarEmptyLibrary;

  /// No description provided for @calendarEmptyPopular.
  ///
  /// In en, this message translates to:
  /// **'Neither your series nor popular ones have episodes in the next three weeks.'**
  String get calendarEmptyPopular;

  /// No description provided for @calendarEmptyDay.
  ///
  /// In en, this message translates to:
  /// **'Pick another day, or follow more series to fill up your calendar.'**
  String get calendarEmptyDay;

  /// No description provided for @inDays.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{in 1 day} other{in {days} days}}'**
  String inDays(int days);

  /// No description provided for @dayEpisodes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{{day}, no episodes} =1{{day}, 1 episode} other{{day}, {count} episodes}}'**
  String dayEpisodes(int count, String day);

  /// No description provided for @reminderCancelled.
  ///
  /// In en, this message translates to:
  /// **'Reminder cancelled'**
  String get reminderCancelled;

  /// No description provided for @reminderSet.
  ///
  /// In en, this message translates to:
  /// **'Reminder set'**
  String get reminderSet;

  /// No description provided for @reminderSetBody.
  ///
  /// In en, this message translates to:
  /// **'{title} · {episode} shows in Notifications on {date}.'**
  String reminderSetBody(String title, String episode, String date);

  /// No description provided for @removeShowFromWatchlist.
  ///
  /// In en, this message translates to:
  /// **'Remove Show from Watchlist'**
  String get removeShowFromWatchlist;

  /// No description provided for @addShowToWatchlist.
  ///
  /// In en, this message translates to:
  /// **'Add Show to Watchlist'**
  String get addShowToWatchlist;

  /// No description provided for @openOnKitsu.
  ///
  /// In en, this message translates to:
  /// **'Open on Kitsu'**
  String get openOnKitsu;

  /// No description provided for @openOnImdb.
  ///
  /// In en, this message translates to:
  /// **'Open on IMDb'**
  String get openOnImdb;

  /// No description provided for @premiere.
  ///
  /// In en, this message translates to:
  /// **'Premiere'**
  String get premiere;

  /// No description provided for @cancelReminder.
  ///
  /// In en, this message translates to:
  /// **'Cancel reminder'**
  String get cancelReminder;

  /// No description provided for @remindMe.
  ///
  /// In en, this message translates to:
  /// **'Remind me'**
  String get remindMe;

  /// No description provided for @roleCast.
  ///
  /// In en, this message translates to:
  /// **'Cast'**
  String get roleCast;

  /// No description provided for @roleDirector.
  ///
  /// In en, this message translates to:
  /// **'Director'**
  String get roleDirector;

  /// No description provided for @roleCreator.
  ///
  /// In en, this message translates to:
  /// **'Creator'**
  String get roleCreator;

  /// No description provided for @roleWriter.
  ///
  /// In en, this message translates to:
  /// **'Writer'**
  String get roleWriter;

  /// No description provided for @viewPerson.
  ///
  /// In en, this message translates to:
  /// **'View {name}'**
  String viewPerson(String name);

  /// No description provided for @searchInMaku.
  ///
  /// In en, this message translates to:
  /// **'Search in Maku'**
  String get searchInMaku;

  /// No description provided for @searchOnImdb.
  ///
  /// In en, this message translates to:
  /// **'Search on IMDb'**
  String get searchOnImdb;

  /// No description provided for @copyName.
  ///
  /// In en, this message translates to:
  /// **'Copy Name'**
  String get copyName;

  /// No description provided for @nameCopied.
  ///
  /// In en, this message translates to:
  /// **'Name copied'**
  String get nameCopied;

  /// No description provided for @nothingFound.
  ///
  /// In en, this message translates to:
  /// **'Nothing found'**
  String get nothingFound;

  /// No description provided for @noTitlesForPerson.
  ///
  /// In en, this message translates to:
  /// **'No titles listed under this name.'**
  String get noTitlesForPerson;

  /// No description provided for @less.
  ///
  /// In en, this message translates to:
  /// **'Less'**
  String get less;

  /// No description provided for @fromWikipedia.
  ///
  /// In en, this message translates to:
  /// **'From Wikipedia'**
  String get fromWikipedia;

  /// No description provided for @installed.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get installed;

  /// No description provided for @official.
  ///
  /// In en, this message translates to:
  /// **'Official'**
  String get official;

  /// No description provided for @community.
  ///
  /// In en, this message translates to:
  /// **'Community'**
  String get community;

  /// No description provided for @installFromUrl.
  ///
  /// In en, this message translates to:
  /// **'Install from URL'**
  String get installFromUrl;

  /// No description provided for @noAddonsInstalled.
  ///
  /// In en, this message translates to:
  /// **'No add-ons installed'**
  String get noAddonsInstalled;

  /// No description provided for @noAddonsInstalledBody.
  ///
  /// In en, this message translates to:
  /// **'Add-ons bring streams and subtitles from more sources. Cinemeta, Torrentio and OpenSubtitles are built in.'**
  String get noAddonsInstalledBody;

  /// No description provided for @browseOfficialAddons.
  ///
  /// In en, this message translates to:
  /// **'Browse official add-ons'**
  String get browseOfficialAddons;

  /// No description provided for @loadingAddonCatalog.
  ///
  /// In en, this message translates to:
  /// **'Loading add-on catalog'**
  String get loadingAddonCatalog;

  /// No description provided for @addonCatalogEmpty.
  ///
  /// In en, this message translates to:
  /// **'This catalog is empty'**
  String get addonCatalogEmpty;

  /// No description provided for @communityCatalogEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Stremio\'s community catalog lists no add-ons right now.'**
  String get communityCatalogEmptyBody;

  /// No description provided for @officialCatalogEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Stremio\'s official catalog lists no add-ons right now.'**
  String get officialCatalogEmptyBody;

  /// No description provided for @manifestUrlHint.
  ///
  /// In en, this message translates to:
  /// **'https://…/manifest.json or stremio://…'**
  String get manifestUrlHint;

  /// No description provided for @manifestUrl.
  ///
  /// In en, this message translates to:
  /// **'Add-on manifest URL'**
  String get manifestUrl;

  /// No description provided for @addonStreamsNote.
  ///
  /// In en, this message translates to:
  /// **'Its streams now show up on titles.'**
  String get addonStreamsNote;

  /// No description provided for @addonSubtitlesNote.
  ///
  /// In en, this message translates to:
  /// **'Its subtitles now show up in the player.'**
  String get addonSubtitlesNote;

  /// No description provided for @configureInBrowser.
  ///
  /// In en, this message translates to:
  /// **'Configure in browser'**
  String get configureInBrowser;

  /// No description provided for @configureInBrowserMenu.
  ///
  /// In en, this message translates to:
  /// **'Configure in Browser'**
  String get configureInBrowserMenu;

  /// No description provided for @copyManifestUrl.
  ///
  /// In en, this message translates to:
  /// **'Copy manifest URL'**
  String get copyManifestUrl;

  /// No description provided for @copyManifestUrlMenu.
  ///
  /// In en, this message translates to:
  /// **'Copy Manifest URL'**
  String get copyManifestUrlMenu;

  /// No description provided for @manifestUrlCopied.
  ///
  /// In en, this message translates to:
  /// **'Manifest URL copied'**
  String get manifestUrlCopied;

  /// No description provided for @uninstall.
  ///
  /// In en, this message translates to:
  /// **'Uninstall'**
  String get uninstall;

  /// No description provided for @addonUninstalled.
  ///
  /// In en, this message translates to:
  /// **'{name} uninstalled'**
  String addonUninstalled(String name);

  /// No description provided for @enableAddon.
  ///
  /// In en, this message translates to:
  /// **'Enable {name}'**
  String enableAddon(String name);

  /// No description provided for @addonEnabled.
  ///
  /// In en, this message translates to:
  /// **'{name} enabled'**
  String addonEnabled(String name);

  /// No description provided for @addonDisabled.
  ///
  /// In en, this message translates to:
  /// **'{name} disabled'**
  String addonDisabled(String name);

  /// No description provided for @configure.
  ///
  /// In en, this message translates to:
  /// **'Configure'**
  String get configure;

  /// No description provided for @disable.
  ///
  /// In en, this message translates to:
  /// **'Disable'**
  String get disable;

  /// No description provided for @enable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get enable;

  /// No description provided for @notUsedByMaku.
  ///
  /// In en, this message translates to:
  /// **'Not used by Maku'**
  String get notUsedByMaku;

  /// No description provided for @couldntOpenLink.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the link'**
  String get couldntOpenLink;

  /// No description provided for @addedToWatchlist.
  ///
  /// In en, this message translates to:
  /// **'Added to watchlist'**
  String get addedToWatchlist;

  /// No description provided for @removedFromWatchlist.
  ///
  /// In en, this message translates to:
  /// **'Removed from watchlist'**
  String get removedFromWatchlist;

  /// No description provided for @markedAsWatched.
  ///
  /// In en, this message translates to:
  /// **'Marked as watched'**
  String get markedAsWatched;

  /// No description provided for @markedAsUnwatched.
  ///
  /// In en, this message translates to:
  /// **'Marked as unwatched'**
  String get markedAsUnwatched;

  /// No description provided for @rankedListTitle.
  ///
  /// In en, this message translates to:
  /// **'{rank}. {title}'**
  String rankedListTitle(int rank, String title);

  /// No description provided for @watchedState.
  ///
  /// In en, this message translates to:
  /// **'watched'**
  String get watchedState;

  /// No description provided for @inWatchlistState.
  ///
  /// In en, this message translates to:
  /// **'in watchlist'**
  String get inWatchlistState;

  /// No description provided for @resumeEntry.
  ///
  /// In en, this message translates to:
  /// **'Resume {title}, {episode}, {remaining}'**
  String resumeEntry(String title, String episode, String remaining);

  /// No description provided for @scrollForward.
  ///
  /// In en, this message translates to:
  /// **'Scroll forward'**
  String get scrollForward;

  /// No description provided for @percentWatched.
  ///
  /// In en, this message translates to:
  /// **'{label}, {percent}% watched'**
  String percentWatched(String label, int percent);

  /// No description provided for @seasonRange.
  ///
  /// In en, this message translates to:
  /// **'Seasons {first}–{last}'**
  String seasonRange(int first, int last);

  /// No description provided for @seasonList.
  ///
  /// In en, this message translates to:
  /// **'Seasons {seasons}'**
  String seasonList(String seasons);

  /// No description provided for @noMatchingWatches.
  ///
  /// In en, this message translates to:
  /// **'No matching watches'**
  String get noMatchingWatches;

  /// No description provided for @noWatchesYet.
  ///
  /// In en, this message translates to:
  /// **'No watches yet'**
  String get noWatchesYet;

  /// No description provided for @noMatchingWatchesBody.
  ///
  /// In en, this message translates to:
  /// **'Try another title or episode.'**
  String get noMatchingWatchesBody;

  /// No description provided for @noWatchesYetBody.
  ///
  /// In en, this message translates to:
  /// **'Movies and episodes you finish show up here, by day.'**
  String get noWatchesYetBody;

  /// No description provided for @removeFromHistory.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Remove from History} other{Remove {count} from History}}'**
  String removeFromHistory(int count);

  /// No description provided for @removedFromHistory.
  ///
  /// In en, this message translates to:
  /// **'Removed from history'**
  String get removedFromHistory;

  /// No description provided for @seasonEpisodeRange.
  ///
  /// In en, this message translates to:
  /// **'S{season} · E{first}–E{last}'**
  String seasonEpisodeRange(int season, int first, int last);

  /// No description provided for @watchedTimes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =2{Watched twice} other{Watched {count} times}}'**
  String watchedTimes(int count);

  /// No description provided for @specialShort.
  ///
  /// In en, this message translates to:
  /// **'SP{number}'**
  String specialShort(int number);

  /// No description provided for @episodeShort.
  ///
  /// In en, this message translates to:
  /// **'E{number}'**
  String episodeShort(int number);

  /// No description provided for @sortRecommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get sortRecommended;

  /// No description provided for @sortLargest.
  ///
  /// In en, this message translates to:
  /// **'Largest first'**
  String get sortLargest;

  /// No description provided for @sortSmallest.
  ///
  /// In en, this message translates to:
  /// **'Smallest first'**
  String get sortSmallest;

  /// No description provided for @sortMostSeeders.
  ///
  /// In en, this message translates to:
  /// **'Most seeders'**
  String get sortMostSeeders;

  /// No description provided for @episodes.
  ///
  /// In en, this message translates to:
  /// **'Episodes'**
  String get episodes;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @moreLikeThis.
  ///
  /// In en, this message translates to:
  /// **'More like this'**
  String get moreLikeThis;

  /// No description provided for @loadingEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Loading episodes'**
  String get loadingEpisodes;

  /// No description provided for @noEpisodesListed.
  ///
  /// In en, this message translates to:
  /// **'No episodes listed'**
  String get noEpisodesListed;

  /// No description provided for @noEpisodesListedBody.
  ///
  /// In en, this message translates to:
  /// **'No episodes listed for this series yet.'**
  String get noEpisodesListedBody;

  /// No description provided for @episodeRange.
  ///
  /// In en, this message translates to:
  /// **'Episodes {first}–{last}'**
  String episodeRange(int first, int last);

  /// No description provided for @resultCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 result} other{{count} results}}'**
  String resultCount(int count);

  /// No description provided for @searchEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Search episodes'**
  String get searchEpisodes;

  /// No description provided for @season.
  ///
  /// In en, this message translates to:
  /// **'Season'**
  String get season;

  /// No description provided for @noMatchingEpisodes.
  ///
  /// In en, this message translates to:
  /// **'No matching episodes'**
  String get noMatchingEpisodes;

  /// No description provided for @noMatchingEpisodesBody.
  ///
  /// In en, this message translates to:
  /// **'Nothing in any season matches “{query}”.'**
  String noMatchingEpisodesBody(String query);

  /// No description provided for @tierOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get tierOther;

  /// No description provided for @lowerQuality.
  ///
  /// In en, this message translates to:
  /// **'Lower quality'**
  String get lowerQuality;

  /// No description provided for @tierLinks.
  ///
  /// In en, this message translates to:
  /// **'Links'**
  String get tierLinks;

  /// No description provided for @qualityNotListed.
  ///
  /// In en, this message translates to:
  /// **'Quality not listed'**
  String get qualityNotListed;

  /// No description provided for @opensInAnotherApp.
  ///
  /// In en, this message translates to:
  /// **'Opens in another app'**
  String get opensInAnotherApp;

  /// No description provided for @noEpisodesYet.
  ///
  /// In en, this message translates to:
  /// **'No episodes yet'**
  String get noEpisodesYet;

  /// No description provided for @noEpisodesYetStreamsBody.
  ///
  /// In en, this message translates to:
  /// **'Streams are listed per episode, and none are listed for this series yet.'**
  String get noEpisodesYetStreamsBody;

  /// No description provided for @askingAddons.
  ///
  /// In en, this message translates to:
  /// **'Asking {addons}…'**
  String askingAddons(String addons);

  /// No description provided for @searchStreamsHint.
  ///
  /// In en, this message translates to:
  /// **'Search releases, codecs, groups'**
  String get searchStreamsHint;

  /// No description provided for @searchStreams.
  ///
  /// In en, this message translates to:
  /// **'Search streams'**
  String get searchStreams;

  /// No description provided for @quality.
  ///
  /// In en, this message translates to:
  /// **'Quality'**
  String get quality;

  /// No description provided for @didntAnswer.
  ///
  /// In en, this message translates to:
  /// **'{names} didn\'t answer'**
  String didntAnswer(String names);

  /// No description provided for @lowerQualityHidden.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 lower-quality source hidden} other{{count} lower-quality sources hidden}}'**
  String lowerQualityHidden(int count);

  /// No description provided for @noMatchingStreams.
  ///
  /// In en, this message translates to:
  /// **'No matching streams'**
  String get noMatchingStreams;

  /// No description provided for @nothingInTierMatches.
  ///
  /// In en, this message translates to:
  /// **'Nothing in {tier} matches “{query}”.'**
  String nothingInTierMatches(String tier, String query);

  /// No description provided for @nothingMatches.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches “{query}”.'**
  String nothingMatches(String query);

  /// No description provided for @noTierSourcesEpisode.
  ///
  /// In en, this message translates to:
  /// **'No {tier} sources for this episode.'**
  String noTierSourcesEpisode(String tier);

  /// No description provided for @noTierSourcesTitle.
  ///
  /// In en, this message translates to:
  /// **'No {tier} sources for this title.'**
  String noTierSourcesTitle(String tier);

  /// No description provided for @showAll.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get showAll;

  /// No description provided for @noStreamsFound.
  ///
  /// In en, this message translates to:
  /// **'No streams found'**
  String get noStreamsFound;

  /// No description provided for @lowerQualitySourcesHidden.
  ///
  /// In en, this message translates to:
  /// **'Lower-quality sources hidden'**
  String get lowerQualitySourcesHidden;

  /// No description provided for @noSourceForEpisode.
  ///
  /// In en, this message translates to:
  /// **'No source was found for this episode. Try again later.'**
  String get noSourceForEpisode;

  /// No description provided for @noSourceForTitle.
  ///
  /// In en, this message translates to:
  /// **'No source was found for this title. Try again later.'**
  String get noSourceForTitle;

  /// No description provided for @didntAnswerTryAgain.
  ///
  /// In en, this message translates to:
  /// **'{names} didn\'t answer. Try again.'**
  String didntAnswerTryAgain(String names);

  /// No description provided for @allSourcesLowerQuality.
  ///
  /// In en, this message translates to:
  /// **'Every source found is a camera recording or below HD.'**
  String get allSourcesLowerQuality;

  /// No description provided for @showThem.
  ///
  /// In en, this message translates to:
  /// **'Show them'**
  String get showThem;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @show.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get show;

  /// No description provided for @hideLowerQuality.
  ///
  /// In en, this message translates to:
  /// **'Hide lower quality'**
  String get hideLowerQuality;

  /// No description provided for @castAndCrew.
  ///
  /// In en, this message translates to:
  /// **'Cast & Crew'**
  String get castAndCrew;

  /// No description provided for @noCreditsListed.
  ///
  /// In en, this message translates to:
  /// **'No credits listed'**
  String get noCreditsListed;

  /// No description provided for @noCreditsListedBody.
  ///
  /// In en, this message translates to:
  /// **'No cast or crew listed for this title.'**
  String get noCreditsListedBody;

  /// No description provided for @information.
  ///
  /// In en, this message translates to:
  /// **'Information'**
  String get information;

  /// No description provided for @castFromTmdb.
  ///
  /// In en, this message translates to:
  /// **'Cast photos and characters from TMDB.'**
  String get castFromTmdb;

  /// No description provided for @factFirstAired.
  ///
  /// In en, this message translates to:
  /// **'First aired'**
  String get factFirstAired;

  /// No description provided for @factReleased.
  ///
  /// In en, this message translates to:
  /// **'Released'**
  String get factReleased;

  /// No description provided for @factLastAired.
  ///
  /// In en, this message translates to:
  /// **'Last aired'**
  String get factLastAired;

  /// No description provided for @factSeasons.
  ///
  /// In en, this message translates to:
  /// **'Seasons'**
  String get factSeasons;

  /// No description provided for @factFormat.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get factFormat;

  /// No description provided for @factEpisodeLength.
  ///
  /// In en, this message translates to:
  /// **'Episode length'**
  String get factEpisodeLength;

  /// No description provided for @factRuntime.
  ///
  /// In en, this message translates to:
  /// **'Runtime'**
  String get factRuntime;

  /// No description provided for @factStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get factStatus;

  /// No description provided for @factContentRatingRegion.
  ///
  /// In en, this message translates to:
  /// **'Content rating ({region})'**
  String factContentRatingRegion(String region);

  /// No description provided for @factContentRating.
  ///
  /// In en, this message translates to:
  /// **'Content rating'**
  String get factContentRating;

  /// No description provided for @factNetworks.
  ///
  /// In en, this message translates to:
  /// **'Networks'**
  String get factNetworks;

  /// No description provided for @factStudios.
  ///
  /// In en, this message translates to:
  /// **'Studios'**
  String get factStudios;

  /// No description provided for @factProductionCompanies.
  ///
  /// In en, this message translates to:
  /// **'Production companies'**
  String get factProductionCompanies;

  /// No description provided for @factCountry.
  ///
  /// In en, this message translates to:
  /// **'Country'**
  String get factCountry;

  /// No description provided for @factSpokenLanguages.
  ///
  /// In en, this message translates to:
  /// **'Spoken languages'**
  String get factSpokenLanguages;

  /// No description provided for @factOriginalTitle.
  ///
  /// In en, this message translates to:
  /// **'Original title'**
  String get factOriginalTitle;

  /// No description provided for @factAlsoKnownAs.
  ///
  /// In en, this message translates to:
  /// **'Also known as'**
  String get factAlsoKnownAs;

  /// No description provided for @factTagline.
  ///
  /// In en, this message translates to:
  /// **'Tagline'**
  String get factTagline;

  /// No description provided for @factCollection.
  ///
  /// In en, this message translates to:
  /// **'Collection'**
  String get factCollection;

  /// No description provided for @factBudget.
  ///
  /// In en, this message translates to:
  /// **'Budget'**
  String get factBudget;

  /// No description provided for @factBoxOffice.
  ///
  /// In en, this message translates to:
  /// **'Box office'**
  String get factBoxOffice;

  /// No description provided for @factGenres.
  ///
  /// In en, this message translates to:
  /// **'Genres'**
  String get factGenres;

  /// No description provided for @factAwards.
  ///
  /// In en, this message translates to:
  /// **'Awards'**
  String get factAwards;

  /// No description provided for @ratingOnImdb.
  ///
  /// In en, this message translates to:
  /// **'{rating} on IMDb'**
  String ratingOnImdb(String rating);

  /// No description provided for @metascore.
  ///
  /// In en, this message translates to:
  /// **'Metascore'**
  String get metascore;

  /// No description provided for @openOnSite.
  ///
  /// In en, this message translates to:
  /// **'Open on {site}'**
  String openOnSite(String site);

  /// No description provided for @dollarsBillion.
  ///
  /// In en, this message translates to:
  /// **'\${amount} billion'**
  String dollarsBillion(String amount);

  /// No description provided for @dollarsMillion.
  ///
  /// In en, this message translates to:
  /// **'\${amount} million'**
  String dollarsMillion(String amount);

  /// No description provided for @dollars.
  ///
  /// In en, this message translates to:
  /// **'\${amount}'**
  String dollars(String amount);

  /// No description provided for @related.
  ///
  /// In en, this message translates to:
  /// **'Related'**
  String get related;

  /// No description provided for @noSimilarTitles.
  ///
  /// In en, this message translates to:
  /// **'No similar titles found'**
  String get noSimilarTitles;

  /// No description provided for @showStreams.
  ///
  /// In en, this message translates to:
  /// **'Show streams'**
  String get showStreams;

  /// No description provided for @copyImdbLink.
  ///
  /// In en, this message translates to:
  /// **'Copy IMDb link'**
  String get copyImdbLink;

  /// No description provided for @linkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get linkCopied;

  /// No description provided for @readMore.
  ///
  /// In en, this message translates to:
  /// **'Read more'**
  String get readMore;

  /// No description provided for @removeFromWatchlistAction.
  ///
  /// In en, this message translates to:
  /// **'Remove from watchlist'**
  String get removeFromWatchlistAction;

  /// No description provided for @addToWatchlistAction.
  ///
  /// In en, this message translates to:
  /// **'Add to watchlist'**
  String get addToWatchlistAction;

  /// No description provided for @markAsUnwatched.
  ///
  /// In en, this message translates to:
  /// **'Mark as unwatched'**
  String get markAsUnwatched;

  /// No description provided for @markAiredAsWatched.
  ///
  /// In en, this message translates to:
  /// **'Mark aired episodes as watched'**
  String get markAiredAsWatched;

  /// No description provided for @markAsWatched.
  ///
  /// In en, this message translates to:
  /// **'Mark as watched'**
  String get markAsWatched;

  /// No description provided for @watchTrailer.
  ///
  /// In en, this message translates to:
  /// **'Watch trailer'**
  String get watchTrailer;

  /// No description provided for @seasonEpisodeShort.
  ///
  /// In en, this message translates to:
  /// **'S{season}, E{episode}'**
  String seasonEpisodeShort(int season, int episode);

  /// No description provided for @imdbRatingSpoken.
  ///
  /// In en, this message translates to:
  /// **'IMDb rating {rating} out of 10'**
  String imdbRatingSpoken(String rating);

  /// No description provided for @metascoreSpoken.
  ///
  /// In en, this message translates to:
  /// **'Metascore {score} out of 100'**
  String metascoreSpoken(String score);

  /// No description provided for @tomatometerSpoken.
  ///
  /// In en, this message translates to:
  /// **'Rotten Tomatoes {score} percent'**
  String tomatometerSpoken(String score);

  /// No description provided for @starring.
  ///
  /// In en, this message translates to:
  /// **'Starring'**
  String get starring;

  /// No description provided for @createdBy.
  ///
  /// In en, this message translates to:
  /// **'Created by'**
  String get createdBy;

  /// No description provided for @directors.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Director} other{Directors}}'**
  String directors(int count);

  /// No description provided for @ratings.
  ///
  /// In en, this message translates to:
  /// **'Ratings'**
  String get ratings;

  /// No description provided for @whereToWatch.
  ///
  /// In en, this message translates to:
  /// **'Where to watch'**
  String get whereToWatch;

  /// No description provided for @justWatchCredit.
  ///
  /// In en, this message translates to:
  /// **'Availability in {region} from JustWatch.'**
  String justWatchCredit(String region);

  /// No description provided for @noSynopsis.
  ///
  /// In en, this message translates to:
  /// **'No synopsis available.'**
  String get noSynopsis;

  /// No description provided for @directedBy.
  ///
  /// In en, this message translates to:
  /// **'Directed by'**
  String get directedBy;

  /// No description provided for @writtenBy.
  ///
  /// In en, this message translates to:
  /// **'Written by'**
  String get writtenBy;

  /// No description provided for @guestStarring.
  ///
  /// In en, this message translates to:
  /// **'Guest starring'**
  String get guestStarring;

  /// No description provided for @playEpisodeTitled.
  ///
  /// In en, this message translates to:
  /// **'Play {code} {title}'**
  String playEpisodeTitled(String code, String title);

  /// No description provided for @notAiredYet.
  ///
  /// In en, this message translates to:
  /// **'not aired yet'**
  String get notAiredYet;

  /// No description provided for @airsOn.
  ///
  /// In en, this message translates to:
  /// **'Airs {date}'**
  String airsOn(String date);

  /// No description provided for @percentWatchedShort.
  ///
  /// In en, this message translates to:
  /// **'{percent}% watched'**
  String percentWatchedShort(int percent);

  /// No description provided for @markEpisodeUnwatched.
  ///
  /// In en, this message translates to:
  /// **'Mark {code} unwatched'**
  String markEpisodeUnwatched(String code);

  /// No description provided for @markEpisodeWatched.
  ///
  /// In en, this message translates to:
  /// **'Mark {code} watched'**
  String markEpisodeWatched(String code);

  /// No description provided for @episodeDetails.
  ///
  /// In en, this message translates to:
  /// **'Episode details'**
  String get episodeDetails;

  /// No description provided for @showEpisodeSynopsis.
  ///
  /// In en, this message translates to:
  /// **'Show episode synopsis'**
  String get showEpisodeSynopsis;

  /// No description provided for @hideEpisodeSynopsis.
  ///
  /// In en, this message translates to:
  /// **'Hide episode synopsis'**
  String get hideEpisodeSynopsis;

  /// No description provided for @changeEpisode.
  ///
  /// In en, this message translates to:
  /// **'Change episode'**
  String get changeEpisode;

  /// No description provided for @sourceNotListed.
  ///
  /// In en, this message translates to:
  /// **'Source not listed'**
  String get sourceNotListed;

  /// No description provided for @bestMatch.
  ///
  /// In en, this message translates to:
  /// **'Best match'**
  String get bestMatch;

  /// No description provided for @sourceCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 source} other{{count} sources}}'**
  String sourceCount(int count);

  /// No description provided for @cameraRecordings.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 camera recording} other{{count} camera recordings}}'**
  String cameraRecordings(int count);

  /// No description provided for @sdSources.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 SD source} other{{count} SD sources}}'**
  String sdSources(int count);

  /// No description provided for @lowerQualityBoth.
  ///
  /// In en, this message translates to:
  /// **'{first} and {second}'**
  String lowerQualityBoth(String first, String second);

  /// No description provided for @hideLowerQualitySources.
  ///
  /// In en, this message translates to:
  /// **'Hide lower quality sources'**
  String get hideLowerQualitySources;

  /// No description provided for @showLowerQualitySources.
  ///
  /// In en, this message translates to:
  /// **'Show lower quality sources, {what}'**
  String showLowerQualitySources(String what);

  /// No description provided for @featuredStream.
  ///
  /// In en, this message translates to:
  /// **'{action} best match, {title}'**
  String featuredStream(String action, String title);

  /// No description provided for @openNamed.
  ///
  /// In en, this message translates to:
  /// **'Open {name}'**
  String openNamed(String name);

  /// No description provided for @playNamed.
  ///
  /// In en, this message translates to:
  /// **'Play {name}'**
  String playNamed(String name);

  /// No description provided for @cameraRecording.
  ///
  /// In en, this message translates to:
  /// **'Camera recording'**
  String get cameraRecording;

  /// No description provided for @qualityUnknown.
  ///
  /// In en, this message translates to:
  /// **'Quality unknown'**
  String get qualityUnknown;

  /// No description provided for @instant.
  ///
  /// In en, this message translates to:
  /// **'Instant'**
  String get instant;

  /// No description provided for @seeders.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 seeder} other{{count} seeders}}'**
  String seeders(int count);

  /// No description provided for @seeds.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 seed} other{{count} seeds}}'**
  String seeds(int count);

  /// No description provided for @notCached.
  ///
  /// In en, this message translates to:
  /// **'Not cached'**
  String get notCached;

  /// No description provided for @direct.
  ///
  /// In en, this message translates to:
  /// **'Direct'**
  String get direct;

  /// No description provided for @factVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get factVideo;

  /// No description provided for @factAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get factAudio;

  /// No description provided for @factSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get factSize;

  /// No description provided for @factSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get factSource;

  /// No description provided for @factFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get factFrom;

  /// No description provided for @aboutMbps.
  ///
  /// In en, this message translates to:
  /// **'about {rate} Mbps'**
  String aboutMbps(String rate);

  /// No description provided for @viaAddon.
  ///
  /// In en, this message translates to:
  /// **'via {addon}'**
  String viaAddon(String addon);

  /// No description provided for @providerViaAddon.
  ///
  /// In en, this message translates to:
  /// **'{provider} via {addon}'**
  String providerViaAddon(String provider, String addon);

  /// No description provided for @cachedOn.
  ///
  /// In en, this message translates to:
  /// **'Cached on {service}, starts right away'**
  String cachedOn(String service);

  /// No description provided for @notCachedOn.
  ///
  /// In en, this message translates to:
  /// **'Not cached on {service}'**
  String notCachedOn(String service);

  /// No description provided for @directLink.
  ///
  /// In en, this message translates to:
  /// **'Direct link'**
  String get directLink;

  /// No description provided for @copiedThing.
  ///
  /// In en, this message translates to:
  /// **'{what} copied'**
  String copiedThing(String what);

  /// No description provided for @dvWarning.
  ///
  /// In en, this message translates to:
  /// **'Dolby Vision with no HDR fallback. Colours can look green or purple on this display.'**
  String get dvWarning;

  /// No description provided for @releaseName.
  ///
  /// In en, this message translates to:
  /// **'Release name'**
  String get releaseName;

  /// No description provided for @openLink.
  ///
  /// In en, this message translates to:
  /// **'Open Link'**
  String get openLink;

  /// No description provided for @download.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// No description provided for @copyMagnetLink.
  ///
  /// In en, this message translates to:
  /// **'Copy magnet link'**
  String get copyMagnetLink;

  /// No description provided for @magnetLink.
  ///
  /// In en, this message translates to:
  /// **'Magnet link'**
  String get magnetLink;

  /// No description provided for @copyStreamUrl.
  ///
  /// In en, this message translates to:
  /// **'Copy stream URL'**
  String get copyStreamUrl;

  /// No description provided for @streamUrl.
  ///
  /// In en, this message translates to:
  /// **'Stream URL'**
  String get streamUrl;

  /// No description provided for @copyReleaseName.
  ///
  /// In en, this message translates to:
  /// **'Copy release name'**
  String get copyReleaseName;

  /// No description provided for @hideDetails.
  ///
  /// In en, this message translates to:
  /// **'Hide details'**
  String get hideDetails;

  /// No description provided for @hideDetailsMenu.
  ///
  /// In en, this message translates to:
  /// **'Hide Details'**
  String get hideDetailsMenu;

  /// No description provided for @showDetailsMenu.
  ///
  /// In en, this message translates to:
  /// **'Show Details'**
  String get showDetailsMenu;

  /// No description provided for @copyLinkMenu.
  ///
  /// In en, this message translates to:
  /// **'Copy Link'**
  String get copyLinkMenu;

  /// No description provided for @copyReleaseNameMenu.
  ///
  /// In en, this message translates to:
  /// **'Copy Release Name'**
  String get copyReleaseNameMenu;

  /// No description provided for @openInAnotherApp.
  ///
  /// In en, this message translates to:
  /// **'Open in Another App'**
  String get openInAnotherApp;

  /// No description provided for @openInPlayer.
  ///
  /// In en, this message translates to:
  /// **'Open in {player}'**
  String openInPlayer(String player);

  /// No description provided for @couldntGetStream.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t get the stream'**
  String get couldntGetStream;

  /// No description provided for @playingIn.
  ///
  /// In en, this message translates to:
  /// **'Playing in {player}'**
  String playingIn(String player);

  /// No description provided for @progressNotVisible.
  ///
  /// In en, this message translates to:
  /// **'{title}. Maku can’t see your progress in this player.'**
  String progressNotVisible(String title);

  /// No description provided for @openIn.
  ///
  /// In en, this message translates to:
  /// **'Open In'**
  String get openIn;

  /// No description provided for @otherApp.
  ///
  /// In en, this message translates to:
  /// **'Other App…'**
  String get otherApp;

  /// No description provided for @settingAccount.
  ///
  /// In en, this message translates to:
  /// **'Debrid service'**
  String get settingAccount;

  /// No description provided for @settingShowRatings.
  ///
  /// In en, this message translates to:
  /// **'Show ratings'**
  String get settingShowRatings;

  /// No description provided for @settingSpoilerFree.
  ///
  /// In en, this message translates to:
  /// **'Spoiler-free mode'**
  String get settingSpoilerFree;

  /// No description provided for @settingReduceMotion.
  ///
  /// In en, this message translates to:
  /// **'Reduce motion'**
  String get settingReduceMotion;

  /// No description provided for @settingQuality.
  ///
  /// In en, this message translates to:
  /// **'Preferred quality'**
  String get settingQuality;

  /// No description provided for @settingVideoProfile.
  ///
  /// In en, this message translates to:
  /// **'Video rendering'**
  String get settingVideoProfile;

  /// No description provided for @settingMatchFrameRate.
  ///
  /// In en, this message translates to:
  /// **'Match display frame rate'**
  String get settingMatchFrameRate;

  /// No description provided for @settingExternalPlayer.
  ///
  /// In en, this message translates to:
  /// **'Play with'**
  String get settingExternalPlayer;

  /// No description provided for @settingCastDevice.
  ///
  /// In en, this message translates to:
  /// **'Cast to a TV'**
  String get settingCastDevice;

  /// No description provided for @settingCastRelay.
  ///
  /// In en, this message translates to:
  /// **'Relay secure links for DLNA TVs'**
  String get settingCastRelay;

  /// No description provided for @settingAutoplayNext.
  ///
  /// In en, this message translates to:
  /// **'Autoplay next episode'**
  String get settingAutoplayNext;

  /// No description provided for @settingAutoSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip intros and recaps automatically'**
  String get settingAutoSkip;

  /// No description provided for @settingOnlineSkipTimes.
  ///
  /// In en, this message translates to:
  /// **'Find intros and credits online'**
  String get settingOnlineSkipTimes;

  /// No description provided for @settingAudioLanguage.
  ///
  /// In en, this message translates to:
  /// **'Audio language'**
  String get settingAudioLanguage;

  /// No description provided for @settingBoostDialogue.
  ///
  /// In en, this message translates to:
  /// **'Reduce loud sounds'**
  String get settingBoostDialogue;

  /// No description provided for @settingAudioDelay.
  ///
  /// In en, this message translates to:
  /// **'Audio delay'**
  String get settingAudioDelay;

  /// No description provided for @settingPassthrough.
  ///
  /// In en, this message translates to:
  /// **'AV receiver passthrough'**
  String get settingPassthrough;

  /// No description provided for @settingSubtitleLanguage.
  ///
  /// In en, this message translates to:
  /// **'Subtitle language'**
  String get settingSubtitleLanguage;

  /// No description provided for @settingSubtitleSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get settingSubtitleSize;

  /// No description provided for @settingSubtitlePosition.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get settingSubtitlePosition;

  /// No description provided for @settingSubtitleBox.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get settingSubtitleBox;

  /// No description provided for @settingOverrideAss.
  ///
  /// In en, this message translates to:
  /// **'Override styled subtitles'**
  String get settingOverrideAss;

  /// No description provided for @settingShowUncached.
  ///
  /// In en, this message translates to:
  /// **'Show uncached sources'**
  String get settingShowUncached;

  /// No description provided for @settingHideLowQuality.
  ///
  /// In en, this message translates to:
  /// **'Hide low-quality sources'**
  String get settingHideLowQuality;

  /// No description provided for @settingCinemeta.
  ///
  /// In en, this message translates to:
  /// **'Cinemeta'**
  String get settingCinemeta;

  /// No description provided for @settingTorrentio.
  ///
  /// In en, this message translates to:
  /// **'Torrentio'**
  String get settingTorrentio;

  /// No description provided for @settingOpenSubtitles.
  ///
  /// In en, this message translates to:
  /// **'OpenSubtitles'**
  String get settingOpenSubtitles;

  /// No description provided for @settingIntroDb.
  ///
  /// In en, this message translates to:
  /// **'IntroDB'**
  String get settingIntroDb;

  /// No description provided for @settingAddons.
  ///
  /// In en, this message translates to:
  /// **'Add-ons'**
  String get settingAddons;

  /// No description provided for @settingClearCache.
  ///
  /// In en, this message translates to:
  /// **'Clear cache'**
  String get settingClearCache;

  /// No description provided for @settingLibraryFile.
  ///
  /// In en, this message translates to:
  /// **'Library file'**
  String get settingLibraryFile;

  /// No description provided for @settingOfflineWifi.
  ///
  /// In en, this message translates to:
  /// **'Download on Wi-Fi only'**
  String get settingOfflineWifi;

  /// No description provided for @settingOfflineStorage.
  ///
  /// In en, this message translates to:
  /// **'Downloaded files'**
  String get settingOfflineStorage;

  /// No description provided for @settingExport.
  ///
  /// In en, this message translates to:
  /// **'Export library…'**
  String get settingExport;

  /// No description provided for @settingImport.
  ///
  /// In en, this message translates to:
  /// **'Import library…'**
  String get settingImport;

  /// No description provided for @settingRecentSearches.
  ///
  /// In en, this message translates to:
  /// **'Recent searches'**
  String get settingRecentSearches;

  /// No description provided for @settingHiddenTitles.
  ///
  /// In en, this message translates to:
  /// **'Hidden titles'**
  String get settingHiddenTitles;

  /// No description provided for @settingShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts'**
  String get settingShortcuts;

  /// No description provided for @settingAcknowledgements.
  ///
  /// In en, this message translates to:
  /// **'Acknowledgements'**
  String get settingAcknowledgements;

  /// No description provided for @settingVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get settingVersion;

  /// No description provided for @settingShowFps.
  ///
  /// In en, this message translates to:
  /// **'Show frame rate'**
  String get settingShowFps;

  /// No description provided for @settingCastRelayName.
  ///
  /// In en, this message translates to:
  /// **'Relay secure links for DLNA'**
  String get settingCastRelayName;

  /// No description provided for @settingSubtitleSizeName.
  ///
  /// In en, this message translates to:
  /// **'Subtitle size'**
  String get settingSubtitleSizeName;

  /// No description provided for @settingSubtitlePositionName.
  ///
  /// In en, this message translates to:
  /// **'Subtitle position'**
  String get settingSubtitlePositionName;

  /// No description provided for @settingSubtitleBoxName.
  ///
  /// In en, this message translates to:
  /// **'Subtitle background'**
  String get settingSubtitleBoxName;

  /// No description provided for @settingExportName.
  ///
  /// In en, this message translates to:
  /// **'Export library'**
  String get settingExportName;

  /// No description provided for @settingImportName.
  ///
  /// In en, this message translates to:
  /// **'Import library'**
  String get settingImportName;

  /// No description provided for @settingsGroupAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get settingsGroupAccount;

  /// No description provided for @settingsGroupInterface.
  ///
  /// In en, this message translates to:
  /// **'Interface'**
  String get settingsGroupInterface;

  /// No description provided for @settingsGroupVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get settingsGroupVideo;

  /// No description provided for @settingsGroupCasting.
  ///
  /// In en, this message translates to:
  /// **'Casting'**
  String get settingsGroupCasting;

  /// No description provided for @settingsGroupEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Episodes'**
  String get settingsGroupEpisodes;

  /// No description provided for @settingsGroupAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get settingsGroupAudio;

  /// No description provided for @settingsGroupLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsGroupLanguage;

  /// No description provided for @settingsGroupStyle.
  ///
  /// In en, this message translates to:
  /// **'Style'**
  String get settingsGroupStyle;

  /// No description provided for @settingsGroupStreams.
  ///
  /// In en, this message translates to:
  /// **'Streams'**
  String get settingsGroupStreams;

  /// No description provided for @settingsGroupServices.
  ///
  /// In en, this message translates to:
  /// **'Services'**
  String get settingsGroupServices;

  /// No description provided for @settingsGroupCache.
  ///
  /// In en, this message translates to:
  /// **'Cache'**
  String get settingsGroupCache;

  /// No description provided for @settingsGroupStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get settingsGroupStorage;

  /// No description provided for @settingsGroupTransfer.
  ///
  /// In en, this message translates to:
  /// **'Transfer'**
  String get settingsGroupTransfer;

  /// No description provided for @settingsGroupHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get settingsGroupHistory;

  /// No description provided for @settingsGroupAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsGroupAbout;

  /// No description provided for @settingsGroupDeveloper.
  ///
  /// In en, this message translates to:
  /// **'Developer'**
  String get settingsGroupDeveloper;

  /// No description provided for @settingsTabGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsTabGeneral;

  /// No description provided for @settingsTabPlayback.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get settingsTabPlayback;

  /// No description provided for @settingsTabSubtitles.
  ///
  /// In en, this message translates to:
  /// **'Subtitles'**
  String get settingsTabSubtitles;

  /// No description provided for @settingsTabSources.
  ///
  /// In en, this message translates to:
  /// **'Sources'**
  String get settingsTabSources;

  /// No description provided for @settingsTabLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get settingsTabLibrary;

  /// No description provided for @settingsTabAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsTabAbout;

  /// No description provided for @closeSettings.
  ///
  /// In en, this message translates to:
  /// **'Close Settings'**
  String get closeSettings;

  /// No description provided for @inProgressStat.
  ///
  /// In en, this message translates to:
  /// **'In Progress'**
  String get inProgressStat;

  /// No description provided for @notSavedOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Not saved on this device'**
  String get notSavedOnDevice;

  /// No description provided for @showInFolder.
  ///
  /// In en, this message translates to:
  /// **'Show in Folder'**
  String get showInFolder;

  /// No description provided for @none.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get none;

  /// No description provided for @titleCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 title} other{{count} titles}}'**
  String titleCount(int count);

  /// No description provided for @deleteAll.
  ///
  /// In en, this message translates to:
  /// **'Delete All'**
  String get deleteAll;

  /// No description provided for @deleteDownloadsTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Delete 1 download?} other{Delete {count} downloads?}}'**
  String deleteDownloadsTitle(int count);

  /// No description provided for @deleteDownloadsDescription.
  ///
  /// In en, this message translates to:
  /// **'Downloaded files are removed from this device. You can download them again later.'**
  String get deleteDownloadsDescription;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @showHiddenTitles.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Show 1 hidden title?} other{Show {count} hidden titles?}}'**
  String showHiddenTitles(int count);

  /// No description provided for @versionNumber.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String versionNumber(String version);

  /// No description provided for @languageAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get languageAutomatic;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageSpanish.
  ///
  /// In en, this message translates to:
  /// **'Spanish'**
  String get languageSpanish;

  /// No description provided for @languageFrench.
  ///
  /// In en, this message translates to:
  /// **'French'**
  String get languageFrench;

  /// No description provided for @languageGerman.
  ///
  /// In en, this message translates to:
  /// **'German'**
  String get languageGerman;

  /// No description provided for @languageItalian.
  ///
  /// In en, this message translates to:
  /// **'Italian'**
  String get languageItalian;

  /// No description provided for @languagePortuguese.
  ///
  /// In en, this message translates to:
  /// **'Portuguese'**
  String get languagePortuguese;

  /// No description provided for @languageJapanese.
  ///
  /// In en, this message translates to:
  /// **'Japanese'**
  String get languageJapanese;

  /// No description provided for @languageKorean.
  ///
  /// In en, this message translates to:
  /// **'Korean'**
  String get languageKorean;

  /// No description provided for @languageChinese.
  ///
  /// In en, this message translates to:
  /// **'Chinese'**
  String get languageChinese;

  /// No description provided for @languageHindi.
  ///
  /// In en, this message translates to:
  /// **'Hindi'**
  String get languageHindi;

  /// No description provided for @languageArabic.
  ///
  /// In en, this message translates to:
  /// **'Arabic'**
  String get languageArabic;

  /// No description provided for @languageRussian.
  ///
  /// In en, this message translates to:
  /// **'Russian'**
  String get languageRussian;

  /// No description provided for @languagePolish.
  ///
  /// In en, this message translates to:
  /// **'Polish'**
  String get languagePolish;

  /// No description provided for @languageUkrainian.
  ///
  /// In en, this message translates to:
  /// **'Ukrainian'**
  String get languageUkrainian;

  /// No description provided for @languageTurkish.
  ///
  /// In en, this message translates to:
  /// **'Turkish'**
  String get languageTurkish;

  /// No description provided for @languageDutch.
  ///
  /// In en, this message translates to:
  /// **'Dutch'**
  String get languageDutch;

  /// No description provided for @searchingEllipsis.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get searchingEllipsis;

  /// No description provided for @notConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get notConnected;

  /// No description provided for @noTvsFound.
  ///
  /// In en, this message translates to:
  /// **'No TVs found'**
  String get noTvsFound;

  /// No description provided for @devicesFound.
  ///
  /// In en, this message translates to:
  /// **'{count} found'**
  String devicesFound(int count);

  /// No description provided for @milliseconds.
  ///
  /// In en, this message translates to:
  /// **'{value} ms'**
  String milliseconds(String value);

  /// No description provided for @qualityBestAvailable.
  ///
  /// In en, this message translates to:
  /// **'Best Available'**
  String get qualityBestAvailable;

  /// No description provided for @qualityDataSaver.
  ///
  /// In en, this message translates to:
  /// **'Data Saver'**
  String get qualityDataSaver;

  /// No description provided for @videoProfileAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get videoProfileAuto;

  /// No description provided for @videoProfileHigh.
  ///
  /// In en, this message translates to:
  /// **'High Quality'**
  String get videoProfileHigh;

  /// No description provided for @videoProfileBatterySaver.
  ///
  /// In en, this message translates to:
  /// **'Battery Saver'**
  String get videoProfileBatterySaver;

  /// No description provided for @subtitleBottom.
  ///
  /// In en, this message translates to:
  /// **'Bottom'**
  String get subtitleBottom;

  /// No description provided for @subtitleRaised.
  ///
  /// In en, this message translates to:
  /// **'Raised'**
  String get subtitleRaised;

  /// No description provided for @subtitleMiddle.
  ///
  /// In en, this message translates to:
  /// **'Middle'**
  String get subtitleMiddle;

  /// No description provided for @serviceCatalogs.
  ///
  /// In en, this message translates to:
  /// **'Catalogs'**
  String get serviceCatalogs;

  /// No description provided for @serviceStreams.
  ///
  /// In en, this message translates to:
  /// **'Streams'**
  String get serviceStreams;

  /// No description provided for @streamsVia.
  ///
  /// In en, this message translates to:
  /// **'Streams via {service}'**
  String streamsVia(String service);

  /// No description provided for @skipTimes.
  ///
  /// In en, this message translates to:
  /// **'Skip times'**
  String get skipTimes;

  /// No description provided for @off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get off;

  /// No description provided for @cacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Cache cleared'**
  String get cacheCleared;

  /// No description provided for @responsesForgotten.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 response forgotten.} other{{count} responses forgotten.}}'**
  String responsesForgotten(int count);

  /// No description provided for @noResultsFor.
  ///
  /// In en, this message translates to:
  /// **'No Results for “{query}”'**
  String noResultsFor(String query);

  /// No description provided for @playerNotFound.
  ///
  /// In en, this message translates to:
  /// **'{player} (not found)'**
  String playerNotFound(String player);

  /// No description provided for @askEveryTime.
  ///
  /// In en, this message translates to:
  /// **'Ask Every Time'**
  String get askEveryTime;

  /// No description provided for @connectingTo.
  ///
  /// In en, this message translates to:
  /// **'Connecting to {device}…'**
  String connectingTo(String device);

  /// No description provided for @shortcutSearch.
  ///
  /// In en, this message translates to:
  /// **'Search and commands'**
  String get shortcutSearch;

  /// No description provided for @shortcutPages.
  ///
  /// In en, this message translates to:
  /// **'Home, Discover, Library, Calendar'**
  String get shortcutPages;

  /// No description provided for @shortcutFrameRate.
  ///
  /// In en, this message translates to:
  /// **'Frame rate'**
  String get shortcutFrameRate;

  /// No description provided for @shortcutPlayPause.
  ///
  /// In en, this message translates to:
  /// **'Play or pause'**
  String get shortcutPlayPause;

  /// No description provided for @shortcutSeek.
  ///
  /// In en, this message translates to:
  /// **'Seek 10 seconds'**
  String get shortcutSeek;

  /// No description provided for @shortcutVolume.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get shortcutVolume;

  /// No description provided for @shortcutMute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get shortcutMute;

  /// No description provided for @shortcutFullScreen.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get shortcutFullScreen;

  /// No description provided for @shortcutNextEpisode.
  ///
  /// In en, this message translates to:
  /// **'Next episode'**
  String get shortcutNextEpisode;

  /// No description provided for @shortcutSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip intro, recap or credits'**
  String get shortcutSkip;

  /// No description provided for @shortcutPip.
  ///
  /// In en, this message translates to:
  /// **'Picture in picture'**
  String get shortcutPip;

  /// No description provided for @shortcutFrameStep.
  ///
  /// In en, this message translates to:
  /// **'Step a frame while paused'**
  String get shortcutFrameStep;

  /// No description provided for @shortcutSubtitleSync.
  ///
  /// In en, this message translates to:
  /// **'Subtitle sync'**
  String get shortcutSubtitleSync;

  /// No description provided for @shortcutScreenshot.
  ///
  /// In en, this message translates to:
  /// **'Screenshot'**
  String get shortcutScreenshot;

  /// No description provided for @shortcutStats.
  ///
  /// In en, this message translates to:
  /// **'Playback stats'**
  String get shortcutStats;

  /// No description provided for @shortcutAll.
  ///
  /// In en, this message translates to:
  /// **'All shortcuts'**
  String get shortcutAll;

  /// No description provided for @player.
  ///
  /// In en, this message translates to:
  /// **'Player'**
  String get player;

  /// No description provided for @creditCinemeta.
  ///
  /// In en, this message translates to:
  /// **'Catalogs and metadata, from Stremio'**
  String get creditCinemeta;

  /// No description provided for @creditTorrentio.
  ///
  /// In en, this message translates to:
  /// **'Stream discovery'**
  String get creditTorrentio;

  /// No description provided for @creditDebridNames.
  ///
  /// In en, this message translates to:
  /// **'Real-Debrid, AllDebrid, Premiumize, TorBox and Debrid-Link'**
  String get creditDebridNames;

  /// No description provided for @creditDebrid.
  ///
  /// In en, this message translates to:
  /// **'Cached streaming'**
  String get creditDebrid;

  /// No description provided for @creditIntroDb.
  ///
  /// In en, this message translates to:
  /// **'Intro, recap and credits times, from introdb.app, under the Open Database License'**
  String get creditIntroDb;

  /// No description provided for @creditTmdb.
  ///
  /// In en, this message translates to:
  /// **'Title details and credits. This product uses the TMDB API but is not endorsed or certified by TMDB.'**
  String get creditTmdb;

  /// No description provided for @creditMpvNames.
  ///
  /// In en, this message translates to:
  /// **'mpv and media_kit'**
  String get creditMpvNames;

  /// No description provided for @creditMpv.
  ///
  /// In en, this message translates to:
  /// **'Video playback'**
  String get creditMpv;

  /// No description provided for @creditFlutter.
  ///
  /// In en, this message translates to:
  /// **'Interface framework'**
  String get creditFlutter;

  /// No description provided for @creditInter.
  ///
  /// In en, this message translates to:
  /// **'Typeface, SIL Open Font License'**
  String get creditInter;

  /// No description provided for @creditPhosphor.
  ///
  /// In en, this message translates to:
  /// **'Icons, MIT License'**
  String get creditPhosphor;

  /// No description provided for @waitingFor.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {service}'**
  String waitingFor(String service);

  /// No description provided for @downloadMissingFrom.
  ///
  /// In en, this message translates to:
  /// **'Download missing from {service}'**
  String downloadMissingFrom(String service);

  /// No description provided for @readyToPlay.
  ///
  /// In en, this message translates to:
  /// **'Ready to play'**
  String get readyToPlay;

  /// No description provided for @downloadingTo.
  ///
  /// In en, this message translates to:
  /// **'Downloading to {service} · {percent}%'**
  String downloadingTo(String service, int percent);

  /// No description provided for @readyToPlayOn.
  ///
  /// In en, this message translates to:
  /// **'Ready to play on {service}'**
  String readyToPlayOn(String service);

  /// No description provided for @serviceUnavailableRetrying.
  ///
  /// In en, this message translates to:
  /// **'{service} unavailable · retrying'**
  String serviceUnavailableRetrying(String service);

  /// No description provided for @episodeAvailable.
  ///
  /// In en, this message translates to:
  /// **'{code} · {title} is available'**
  String episodeAvailable(String code, String title);

  /// No description provided for @errorNetworkMessage.
  ///
  /// In en, this message translates to:
  /// **'The connection to {service} dropped. Try again or choose another source.'**
  String errorNetworkMessage(String service);

  /// No description provided for @errorLinkExpiredMessage.
  ///
  /// In en, this message translates to:
  /// **'The download link expired. Try again for a fresh link.'**
  String get errorLinkExpiredMessage;

  /// No description provided for @errorNotReadyMessage.
  ///
  /// In en, this message translates to:
  /// **'{service} is preparing this file. Check back later or choose a cached source.'**
  String errorNotReadyMessage(String service);

  /// No description provided for @errorAuthMessage.
  ///
  /// In en, this message translates to:
  /// **'{service} rejected the credentials. Check your key in Settings.'**
  String errorAuthMessage(String service);

  /// No description provided for @errorNoPremiumMessage.
  ///
  /// In en, this message translates to:
  /// **'{service} account needs an active premium subscription.'**
  String errorNoPremiumMessage(String service);

  /// No description provided for @errorBlockedMessage.
  ///
  /// In en, this message translates to:
  /// **'{service} blocked this connection. Check your network or VPN.'**
  String errorBlockedMessage(String service);

  /// No description provided for @errorUnsupportedMessage.
  ///
  /// In en, this message translates to:
  /// **'This source could not be played. Choose another source or open it externally.'**
  String get errorUnsupportedMessage;

  /// No description provided for @errorUnknownMessage.
  ///
  /// In en, this message translates to:
  /// **'Playback stopped. Try again or choose another source.'**
  String get errorUnknownMessage;

  /// No description provided for @findingStreams.
  ///
  /// In en, this message translates to:
  /// **'Finding streams'**
  String get findingStreams;

  /// No description provided for @openingDownload.
  ///
  /// In en, this message translates to:
  /// **'Opening download'**
  String get openingDownload;

  /// No description provided for @contacting.
  ///
  /// In en, this message translates to:
  /// **'Contacting {service}'**
  String contacting(String service);

  /// No description provided for @tryingAnotherSource.
  ///
  /// In en, this message translates to:
  /// **'Trying another source ({attempt} of {total})'**
  String tryingAnotherSource(int attempt, int total);

  /// No description provided for @startingOn.
  ///
  /// In en, this message translates to:
  /// **'Starting on {device}'**
  String startingOn(String device);

  /// No description provided for @buffering.
  ///
  /// In en, this message translates to:
  /// **'Buffering'**
  String get buffering;

  /// No description provided for @recapSkipped.
  ///
  /// In en, this message translates to:
  /// **'Recap skipped'**
  String get recapSkipped;

  /// No description provided for @introSkipped.
  ///
  /// In en, this message translates to:
  /// **'Intro skipped'**
  String get introSkipped;

  /// No description provided for @tvVolume.
  ///
  /// In en, this message translates to:
  /// **'TV volume'**
  String get tvVolume;

  /// No description provided for @castStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting…'**
  String get castStarting;

  /// No description provided for @castBuffering.
  ///
  /// In en, this message translates to:
  /// **'Buffering…'**
  String get castBuffering;

  /// No description provided for @castPlaying.
  ///
  /// In en, this message translates to:
  /// **'Playing'**
  String get castPlaying;

  /// No description provided for @castPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get castPaused;

  /// No description provided for @castFinished.
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get castFinished;

  /// No description provided for @castStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped on the TV'**
  String get castStopped;

  /// No description provided for @castFailed.
  ///
  /// In en, this message translates to:
  /// **'The TV stopped playing'**
  String get castFailed;

  /// No description provided for @playingOn.
  ///
  /// In en, this message translates to:
  /// **'Playing on {device}'**
  String playingOn(String device);

  /// No description provided for @stopCasting.
  ///
  /// In en, this message translates to:
  /// **'Stop casting'**
  String get stopCasting;

  /// No description provided for @subtitlesOffset.
  ///
  /// In en, this message translates to:
  /// **'Subtitles {offset}'**
  String subtitlesOffset(String offset);

  /// No description provided for @screenshotSaved.
  ///
  /// In en, this message translates to:
  /// **'Screenshot saved to Pictures'**
  String get screenshotSaved;

  /// No description provided for @screenshotFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the screenshot'**
  String get screenshotFailed;

  /// No description provided for @shortcutMiniplayer.
  ///
  /// In en, this message translates to:
  /// **'Miniplayer'**
  String get shortcutMiniplayer;

  /// No description provided for @sourceIsSlow.
  ///
  /// In en, this message translates to:
  /// **'This source is slow'**
  String get sourceIsSlow;

  /// No description provided for @bufferingPercent.
  ///
  /// In en, this message translates to:
  /// **'Buffering {percent}%'**
  String bufferingPercent(int percent);

  /// No description provided for @tryAnotherSource.
  ///
  /// In en, this message translates to:
  /// **'Try another source'**
  String get tryAnotherSource;

  /// No description provided for @anotherApp.
  ///
  /// In en, this message translates to:
  /// **'another app'**
  String get anotherApp;

  /// No description provided for @progressHiddenIn.
  ///
  /// In en, this message translates to:
  /// **'Maku can’t see your progress in {player}.'**
  String progressHiddenIn(String player);

  /// No description provided for @progressSavedOnClose.
  ///
  /// In en, this message translates to:
  /// **'When you close {player}, Maku saves where you stopped.'**
  String progressSavedOnClose(String player);

  /// No description provided for @playInApp.
  ///
  /// In en, this message translates to:
  /// **'Play in Maku'**
  String get playInApp;

  /// No description provided for @openAgain.
  ///
  /// In en, this message translates to:
  /// **'Open Again'**
  String get openAgain;

  /// No description provided for @sources.
  ///
  /// In en, this message translates to:
  /// **'Sources'**
  String get sources;

  /// No description provided for @sourceReady.
  ///
  /// In en, this message translates to:
  /// **'Your source is ready.'**
  String get sourceReady;

  /// No description provided for @retryOrChooseAnother.
  ///
  /// In en, this message translates to:
  /// **'Retry this source or choose another.'**
  String get retryOrChooseAnother;

  /// No description provided for @downloadLeavePlayer.
  ///
  /// In en, this message translates to:
  /// **'You can leave the player. Check the notification bell for updates.'**
  String get downloadLeavePlayer;

  /// No description provided for @tvCantPlay.
  ///
  /// In en, this message translates to:
  /// **'The TV can’t play this file'**
  String get tvCantPlay;

  /// No description provided for @tvCantPlayMessage.
  ///
  /// In en, this message translates to:
  /// **'{device} couldn’t open this source. Try another source, or play it here.'**
  String tvCantPlayMessage(String device);

  /// No description provided for @tvLostStream.
  ///
  /// In en, this message translates to:
  /// **'The TV lost the stream'**
  String get tvLostStream;

  /// No description provided for @tvLostStreamMessage.
  ///
  /// In en, this message translates to:
  /// **'{device} stopped answering or couldn’t reach the stream. Try again, or play it here.'**
  String tvLostStreamMessage(String device);

  /// No description provided for @somethingWentWrong.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get somethingWentWrong;

  /// No description provided for @connectService.
  ///
  /// In en, this message translates to:
  /// **'Connect {service}'**
  String connectService(String service);

  /// No description provided for @connectServiceMessage.
  ///
  /// In en, this message translates to:
  /// **'Maku plays cached sources through your {service} account.'**
  String connectServiceMessage(String service);

  /// No description provided for @nothingCachedYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing cached yet'**
  String get nothingCachedYet;

  /// No description provided for @nothingCachedYetMessage.
  ///
  /// In en, this message translates to:
  /// **'Turn on Show uncached sources in Settings → Sources to see download options.'**
  String get nothingCachedYetMessage;

  /// No description provided for @playsOutsideApp.
  ///
  /// In en, this message translates to:
  /// **'Plays outside Maku'**
  String get playsOutsideApp;

  /// No description provided for @playsOutsideAppMessage.
  ///
  /// In en, this message translates to:
  /// **'Open this source in your preferred player.'**
  String get playsOutsideAppMessage;

  /// No description provided for @linksOnly.
  ///
  /// In en, this message translates to:
  /// **'Links only'**
  String get linksOnly;

  /// No description provided for @linksOnlyMessage.
  ///
  /// In en, this message translates to:
  /// **'Open one from Sources.'**
  String get linksOnlyMessage;

  /// No description provided for @addonsDidntAnswer.
  ///
  /// In en, this message translates to:
  /// **'Add-ons didn’t answer'**
  String get addonsDidntAnswer;

  /// No description provided for @addonsDidntAnswerMessage.
  ///
  /// In en, this message translates to:
  /// **'{addons} didn’t answer. Try again.'**
  String addonsDidntAnswerMessage(String addons);

  /// No description provided for @noSourcesFound.
  ///
  /// In en, this message translates to:
  /// **'No sources found'**
  String get noSourcesFound;

  /// No description provided for @noSourcesFoundMessage.
  ///
  /// In en, this message translates to:
  /// **'No playable streams for this title yet.'**
  String get noSourcesFoundMessage;

  /// No description provided for @serviceAccount.
  ///
  /// In en, this message translates to:
  /// **'{service} account'**
  String serviceAccount(String service);

  /// No description provided for @playNow.
  ///
  /// In en, this message translates to:
  /// **'Play now'**
  String get playNow;

  /// No description provided for @playHere.
  ///
  /// In en, this message translates to:
  /// **'Play here'**
  String get playHere;

  /// No description provided for @openMagnetLink.
  ///
  /// In en, this message translates to:
  /// **'Open magnet link'**
  String get openMagnetLink;

  /// No description provided for @openExternally.
  ///
  /// In en, this message translates to:
  /// **'Open externally'**
  String get openExternally;

  /// No description provided for @copyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get copyLink;

  /// No description provided for @streamLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Stream link copied'**
  String get streamLinkCopied;

  /// No description provided for @seconds.
  ///
  /// In en, this message translates to:
  /// **'{value} s'**
  String seconds(String value);

  /// No description provided for @auto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get auto;

  /// No description provided for @trackN.
  ///
  /// In en, this message translates to:
  /// **'Track {id}'**
  String trackN(String id);

  /// No description provided for @forced.
  ///
  /// In en, this message translates to:
  /// **'Forced'**
  String get forced;

  /// No description provided for @errorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Connection lost'**
  String get errorNetwork;

  /// No description provided for @errorLinkExpired.
  ///
  /// In en, this message translates to:
  /// **'Link expired'**
  String get errorLinkExpired;

  /// No description provided for @errorNotReady.
  ///
  /// In en, this message translates to:
  /// **'Not cached yet'**
  String get errorNotReady;

  /// No description provided for @errorAuth.
  ///
  /// In en, this message translates to:
  /// **'{service} sign-in failed'**
  String errorAuth(String service);

  /// No description provided for @errorNoPremium.
  ///
  /// In en, this message translates to:
  /// **'Premium required'**
  String get errorNoPremium;

  /// No description provided for @errorBlocked.
  ///
  /// In en, this message translates to:
  /// **'Connection blocked'**
  String get errorBlocked;

  /// No description provided for @errorUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Can’t play this file'**
  String get errorUnsupported;

  /// No description provided for @errorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Playback stopped'**
  String get errorUnknown;

  /// No description provided for @failureNetwork.
  ///
  /// In en, this message translates to:
  /// **'Connection dropped'**
  String get failureNetwork;

  /// No description provided for @failureNotReady.
  ///
  /// In en, this message translates to:
  /// **'Not cached'**
  String get failureNotReady;

  /// No description provided for @failureAuth.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get failureAuth;

  /// No description provided for @failureNoPremium.
  ///
  /// In en, this message translates to:
  /// **'No premium'**
  String get failureNoPremium;

  /// No description provided for @failureBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get failureBlocked;

  /// No description provided for @failureUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Can’t play'**
  String get failureUnsupported;

  /// No description provided for @failureUnknown.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get failureUnknown;

  /// No description provided for @statResolution.
  ///
  /// In en, this message translates to:
  /// **'Resolution'**
  String get statResolution;

  /// No description provided for @statDecoder.
  ///
  /// In en, this message translates to:
  /// **'Decoder'**
  String get statDecoder;

  /// No description provided for @statSoftware.
  ///
  /// In en, this message translates to:
  /// **'Software'**
  String get statSoftware;

  /// No description provided for @statDropped.
  ///
  /// In en, this message translates to:
  /// **'Dropped'**
  String get statDropped;

  /// No description provided for @framesCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 frame} other{{count} frames}}'**
  String framesCount(int count);

  /// No description provided for @statCache.
  ///
  /// In en, this message translates to:
  /// **'Cache'**
  String get statCache;

  /// No description provided for @statInput.
  ///
  /// In en, this message translates to:
  /// **'Input'**
  String get statInput;

  /// No description provided for @statFirstFrame.
  ///
  /// In en, this message translates to:
  /// **'First frame'**
  String get statFirstFrame;

  /// No description provided for @playback.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get playback;

  /// No description provided for @audioAndSubtitles.
  ///
  /// In en, this message translates to:
  /// **'Audio and subtitles'**
  String get audioAndSubtitles;

  /// No description provided for @sleepTimer.
  ///
  /// In en, this message translates to:
  /// **'Sleep timer'**
  String get sleepTimer;

  /// No description provided for @minutesCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute} other{{count} minutes}}'**
  String minutesCount(int count);

  /// No description provided for @cancelTimer.
  ///
  /// In en, this message translates to:
  /// **'Cancel timer'**
  String get cancelTimer;

  /// No description provided for @stopAfterThisEpisode.
  ///
  /// In en, this message translates to:
  /// **'Stop after this episode'**
  String get stopAfterThisEpisode;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @nextEpisodeMenu.
  ///
  /// In en, this message translates to:
  /// **'Next Episode'**
  String get nextEpisodeMenu;

  /// No description provided for @startOverMenu.
  ///
  /// In en, this message translates to:
  /// **'Start Over'**
  String get startOverMenu;

  /// No description provided for @subtitles.
  ///
  /// In en, this message translates to:
  /// **'Subtitles'**
  String get subtitles;

  /// No description provided for @speed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get speed;

  /// No description provided for @normalSpeed.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get normalSpeed;

  /// No description provided for @exitFullScreenMenu.
  ///
  /// In en, this message translates to:
  /// **'Exit Full Screen'**
  String get exitFullScreenMenu;

  /// No description provided for @fullScreenMenu.
  ///
  /// In en, this message translates to:
  /// **'Full Screen'**
  String get fullScreenMenu;

  /// No description provided for @stopCastingMenu.
  ///
  /// In en, this message translates to:
  /// **'Stop Casting'**
  String get stopCastingMenu;

  /// No description provided for @castToTvMenu.
  ///
  /// In en, this message translates to:
  /// **'Cast to TV…'**
  String get castToTvMenu;

  /// No description provided for @hideStatsMenu.
  ///
  /// In en, this message translates to:
  /// **'Hide Stats'**
  String get hideStatsMenu;

  /// No description provided for @showStatsMenu.
  ///
  /// In en, this message translates to:
  /// **'Show Stats'**
  String get showStatsMenu;

  /// No description provided for @takeScreenshotMenu.
  ///
  /// In en, this message translates to:
  /// **'Take Screenshot'**
  String get takeScreenshotMenu;

  /// No description provided for @copyStreamLinkMenu.
  ///
  /// In en, this message translates to:
  /// **'Copy Stream Link'**
  String get copyStreamLinkMenu;

  /// No description provided for @streamLink.
  ///
  /// In en, this message translates to:
  /// **'Stream link'**
  String get streamLink;

  /// No description provided for @keyboardShortcutsMenu.
  ///
  /// In en, this message translates to:
  /// **'Keyboard Shortcuts'**
  String get keyboardShortcutsMenu;

  /// No description provided for @playbackSettings.
  ///
  /// In en, this message translates to:
  /// **'Playback settings'**
  String get playbackSettings;

  /// No description provided for @sourcesPlaying.
  ///
  /// In en, this message translates to:
  /// **'Sources, playing {quality}'**
  String sourcesPlaying(String quality);

  /// No description provided for @unmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get unmute;

  /// No description provided for @back10Seconds.
  ///
  /// In en, this message translates to:
  /// **'Back 10 seconds'**
  String get back10Seconds;

  /// No description provided for @forward10Seconds.
  ///
  /// In en, this message translates to:
  /// **'Forward 10 seconds'**
  String get forward10Seconds;

  /// No description provided for @exitFullScreen.
  ///
  /// In en, this message translates to:
  /// **'Exit full screen'**
  String get exitFullScreen;

  /// No description provided for @startOver.
  ///
  /// In en, this message translates to:
  /// **'Start over'**
  String get startOver;

  /// No description provided for @seek.
  ///
  /// In en, this message translates to:
  /// **'Seek'**
  String get seek;

  /// No description provided for @timeOf.
  ///
  /// In en, this message translates to:
  /// **'{position} of {length}'**
  String timeOf(String position, String length);

  /// No description provided for @percent.
  ///
  /// In en, this message translates to:
  /// **'{value}%'**
  String percent(int value);

  /// No description provided for @online.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get online;

  /// No description provided for @sync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get sync;

  /// No description provided for @earlier.
  ///
  /// In en, this message translates to:
  /// **'Earlier'**
  String get earlier;

  /// No description provided for @later.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get later;

  /// No description provided for @cachedState.
  ///
  /// In en, this message translates to:
  /// **'cached'**
  String get cachedState;

  /// No description provided for @cachedOnShort.
  ///
  /// In en, this message translates to:
  /// **'Cached on {service}'**
  String cachedOnShort(String service);

  /// No description provided for @playNextEpisode.
  ///
  /// In en, this message translates to:
  /// **'Play next episode, {title}'**
  String playNextEpisode(String title);

  /// No description provided for @upNextIn.
  ///
  /// In en, this message translates to:
  /// **'Up next in {seconds}s'**
  String upNextIn(int seconds);

  /// No description provided for @chapters.
  ///
  /// In en, this message translates to:
  /// **'Chapters'**
  String get chapters;

  /// No description provided for @chaptersAndIntroDb.
  ///
  /// In en, this message translates to:
  /// **'Chapters and IntroDB'**
  String get chaptersAndIntroDb;

  /// No description provided for @noDownloadsYet.
  ///
  /// In en, this message translates to:
  /// **'No downloads yet'**
  String get noDownloadsYet;

  /// No description provided for @noDownloadsYetBody.
  ///
  /// In en, this message translates to:
  /// **'Choose Download on a movie, an episode’s menu or a stream to watch it later without a connection.'**
  String get noDownloadsYetBody;

  /// No description provided for @connectToDownload.
  ///
  /// In en, this message translates to:
  /// **'Connect {service} in Settings to save movies and episodes on this device.'**
  String connectToDownload(String service);

  /// No description provided for @openSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get openSettings;

  /// No description provided for @onThisDevice.
  ///
  /// In en, this message translates to:
  /// **'On this device'**
  String get onThisDevice;

  /// No description provided for @pausedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} paused'**
  String pausedCount(int count);

  /// No description provided for @nothingDownloading.
  ///
  /// In en, this message translates to:
  /// **'Nothing downloading'**
  String get nothingDownloading;

  /// No description provided for @downloadingCount.
  ///
  /// In en, this message translates to:
  /// **'{count} downloading'**
  String downloadingCount(int count);

  /// No description provided for @downloadingOf.
  ///
  /// In en, this message translates to:
  /// **'{count} of {total} downloading'**
  String downloadingOf(int count, int total);

  /// No description provided for @peakSpeed.
  ///
  /// In en, this message translates to:
  /// **'Peak {speed}/s'**
  String peakSpeed(String speed);

  /// No description provided for @amountLeft.
  ///
  /// In en, this message translates to:
  /// **'{amount} left'**
  String amountLeft(String amount);

  /// No description provided for @aboutToGo.
  ///
  /// In en, this message translates to:
  /// **'about {duration} to go'**
  String aboutToGo(String duration);

  /// No description provided for @downloadSpeed.
  ///
  /// In en, this message translates to:
  /// **'Download speed'**
  String get downloadSpeed;

  /// No description provided for @waitingForWifi.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Wi-Fi'**
  String get waitingForWifi;

  /// No description provided for @idle.
  ///
  /// In en, this message translates to:
  /// **'Idle'**
  String get idle;

  /// No description provided for @storage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get storage;

  /// No description provided for @movieCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 movie} other{{count} movies}}'**
  String movieCount(int count);

  /// No description provided for @used.
  ///
  /// In en, this message translates to:
  /// **'used'**
  String get used;

  /// No description provided for @usedAndFree.
  ///
  /// In en, this message translates to:
  /// **'used · {free} free'**
  String usedAndFree(String free);

  /// No description provided for @downloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get downloads;

  /// No description provided for @other.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get other;

  /// No description provided for @free.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get free;

  /// No description provided for @notEnoughSpace.
  ///
  /// In en, this message translates to:
  /// **'Not enough free space to finish'**
  String get notEnoughSpace;

  /// No description provided for @largest.
  ///
  /// In en, this message translates to:
  /// **'Largest'**
  String get largest;

  /// No description provided for @diskUsage.
  ///
  /// In en, this message translates to:
  /// **'Downloads {downloads}, other {other}, free {free}'**
  String diskUsage(String downloads, String free, Object other);

  /// No description provided for @downloadRemoved.
  ///
  /// In en, this message translates to:
  /// **'Download removed'**
  String get downloadRemoved;

  /// No description provided for @downloadCancelled.
  ///
  /// In en, this message translates to:
  /// **'Download cancelled'**
  String get downloadCancelled;

  /// No description provided for @goToSeries.
  ///
  /// In en, this message translates to:
  /// **'Go to Series'**
  String get goToSeries;

  /// No description provided for @goToMovie.
  ///
  /// In en, this message translates to:
  /// **'Go to Movie'**
  String get goToMovie;

  /// No description provided for @tryAgainMenu.
  ///
  /// In en, this message translates to:
  /// **'Try Again'**
  String get tryAgainMenu;

  /// No description provided for @removeDownload.
  ///
  /// In en, this message translates to:
  /// **'Remove Download'**
  String get removeDownload;

  /// No description provided for @cancelDownload.
  ///
  /// In en, this message translates to:
  /// **'Cancel download'**
  String get cancelDownload;

  /// No description provided for @sizeOf.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total}'**
  String sizeOf(String done, String total);

  /// No description provided for @paused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get paused;

  /// No description provided for @waitingForConnection.
  ///
  /// In en, this message translates to:
  /// **'Waiting for a connection'**
  String get waitingForConnection;

  /// No description provided for @durationSeconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s'**
  String durationSeconds(int seconds);

  /// No description provided for @durationLeft.
  ///
  /// In en, this message translates to:
  /// **'{duration} left'**
  String durationLeft(String duration);

  /// No description provided for @minutesShort.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String minutesShort(int minutes);

  /// No description provided for @hoursMinutesShort.
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} min'**
  String hoursMinutesShort(int hours, int minutes);

  /// No description provided for @restartEpisode.
  ///
  /// In en, this message translates to:
  /// **'Restart Episode'**
  String get restartEpisode;

  /// No description provided for @playFromBeginning.
  ///
  /// In en, this message translates to:
  /// **'Play from Beginning'**
  String get playFromBeginning;

  /// No description provided for @removeFromWatchlistMenu.
  ///
  /// In en, this message translates to:
  /// **'Remove from Watchlist'**
  String get removeFromWatchlistMenu;

  /// No description provided for @addToWatchlistMenu.
  ///
  /// In en, this message translates to:
  /// **'Add to Watchlist'**
  String get addToWatchlistMenu;

  /// No description provided for @markAsUnwatchedMenu.
  ///
  /// In en, this message translates to:
  /// **'Mark as Unwatched'**
  String get markAsUnwatchedMenu;

  /// No description provided for @markAsWatchedMenu.
  ///
  /// In en, this message translates to:
  /// **'Mark as Watched'**
  String get markAsWatchedMenu;

  /// No description provided for @showInRecommendations.
  ///
  /// In en, this message translates to:
  /// **'Show in recommendations'**
  String get showInRecommendations;

  /// No description provided for @notInterested.
  ///
  /// In en, this message translates to:
  /// **'Not interested'**
  String get notInterested;

  /// No description provided for @removeFromContinueWatchingMenu.
  ///
  /// In en, this message translates to:
  /// **'Remove from Continue Watching'**
  String get removeFromContinueWatchingMenu;

  /// No description provided for @removedFromContinueWatching.
  ///
  /// In en, this message translates to:
  /// **'Removed from Continue watching'**
  String get removedFromContinueWatching;

  /// No description provided for @moreLike.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, anime{More {genre} Anime} series{More {genre} Series} other{More {genre} Movies}}'**
  String moreLike(String kind, String genre);

  /// No description provided for @chooseStreamMenu.
  ///
  /// In en, this message translates to:
  /// **'Choose Stream…'**
  String get chooseStreamMenu;

  /// No description provided for @markWatchedUpToHere.
  ///
  /// In en, this message translates to:
  /// **'Mark Watched Up to Here'**
  String get markWatchedUpToHere;

  /// No description provided for @markedUpTo.
  ///
  /// In en, this message translates to:
  /// **'Marked {code} and earlier as watched'**
  String markedUpTo(String code);

  /// No description provided for @watchTrailerMenu.
  ///
  /// In en, this message translates to:
  /// **'Watch Trailer'**
  String get watchTrailerMenu;

  /// No description provided for @keepItOnTop.
  ///
  /// In en, this message translates to:
  /// **'Keep it on top'**
  String get keepItOnTop;

  /// No description provided for @keepItOnTopBody.
  ///
  /// In en, this message translates to:
  /// **'This desktop doesn’t let apps float above other windows. Right-click the video and choose Always on Top.'**
  String get keepItOnTopBody;

  /// No description provided for @expand.
  ///
  /// In en, this message translates to:
  /// **'Expand'**
  String get expand;

  /// No description provided for @pictureInPictureMenu.
  ///
  /// In en, this message translates to:
  /// **'Picture in Picture'**
  String get pictureInPictureMenu;

  /// No description provided for @stop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stop;

  /// No description provided for @miniplayerTitled.
  ///
  /// In en, this message translates to:
  /// **'Miniplayer, {title}'**
  String miniplayerTitled(String title);

  /// No description provided for @backToApp.
  ///
  /// In en, this message translates to:
  /// **'Back to App'**
  String get backToApp;

  /// No description provided for @summaryToWatchlist.
  ///
  /// In en, this message translates to:
  /// **'{count} to watchlist'**
  String summaryToWatchlist(int count);

  /// No description provided for @summaryInWatchlist.
  ///
  /// In en, this message translates to:
  /// **'{count} in watchlist'**
  String summaryInWatchlist(int count);

  /// No description provided for @summaryWatched.
  ///
  /// In en, this message translates to:
  /// **'{count} watched'**
  String summaryWatched(int count);

  /// No description provided for @summaryEpisodes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 watched episode} other{{count} watched episodes}}'**
  String summaryEpisodes(int count);

  /// No description provided for @summaryInProgress.
  ///
  /// In en, this message translates to:
  /// **'{count} in progress'**
  String summaryInProgress(int count);

  /// No description provided for @summaryAddons.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 add-on} other{{count} add-ons}}'**
  String summaryAddons(int count);

  /// No description provided for @summaryReminders.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 reminder} other{{count} reminders}}'**
  String summaryReminders(int count);

  /// No description provided for @summaryPreferences.
  ///
  /// In en, this message translates to:
  /// **'a few saved preferences'**
  String get summaryPreferences;

  /// No description provided for @summaryNothing.
  ///
  /// In en, this message translates to:
  /// **'nothing'**
  String get summaryNothing;

  /// No description provided for @libraryExported.
  ///
  /// In en, this message translates to:
  /// **'Library exported'**
  String get libraryExported;

  /// No description provided for @couldntExportLibrary.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t export the library'**
  String get couldntExportLibrary;

  /// No description provided for @couldntImportFile.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t import that file'**
  String get couldntImportFile;

  /// No description provided for @couldntOpenFile.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open that file'**
  String get couldntOpenFile;

  /// No description provided for @libraryReplaced.
  ///
  /// In en, this message translates to:
  /// **'Library replaced'**
  String get libraryReplaced;

  /// No description provided for @backupSavedAs.
  ///
  /// In en, this message translates to:
  /// **'Backup saved as {file}'**
  String backupSavedAs(String file);

  /// No description provided for @libraryImported.
  ///
  /// In en, this message translates to:
  /// **'Library imported'**
  String get libraryImported;

  /// No description provided for @addedSummary.
  ///
  /// In en, this message translates to:
  /// **'Added {summary}'**
  String addedSummary(String summary);

  /// No description provided for @couldntReplaceLibrary.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t replace the library'**
  String get couldntReplaceLibrary;

  /// No description provided for @backupFailedNothingChanged.
  ///
  /// In en, this message translates to:
  /// **'The backup couldn’t be saved, so nothing changed.'**
  String get backupFailedNothingChanged;

  /// No description provided for @fileHas.
  ///
  /// In en, this message translates to:
  /// **'This file has {summary}.'**
  String fileHas(String summary);

  /// No description provided for @alreadyInLibrary.
  ///
  /// In en, this message translates to:
  /// **'Everything in this file is already in your library.'**
  String get alreadyInLibrary;

  /// No description provided for @addsSummary.
  ///
  /// In en, this message translates to:
  /// **'Adds {summary}.'**
  String addsSummary(String summary);

  /// No description provided for @merge.
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get merge;

  /// No description provided for @replace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get replace;

  /// No description provided for @importMode.
  ///
  /// In en, this message translates to:
  /// **'Import mode'**
  String get importMode;

  /// No description provided for @replaceWarning.
  ///
  /// In en, this message translates to:
  /// **'Your library and settings on this device are replaced. A backup is saved first.'**
  String get replaceWarning;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @lookingForTvs.
  ///
  /// In en, this message translates to:
  /// **'Looking for TVs…'**
  String get lookingForTvs;

  /// No description provided for @searchAgain.
  ///
  /// In en, this message translates to:
  /// **'Search again'**
  String get searchAgain;

  /// No description provided for @disconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// No description provided for @castFirewallLinux.
  ///
  /// In en, this message translates to:
  /// **'A firewall such as ufw can hide them: allow UDP 5353 (mDNS) and 1900 (SSDP) from your network.'**
  String get castFirewallLinux;

  /// No description provided for @castFirewallDesktop.
  ///
  /// In en, this message translates to:
  /// **'A firewall can hide them: let Maku accept incoming connections.'**
  String get castFirewallDesktop;

  /// No description provided for @castHelp.
  ///
  /// In en, this message translates to:
  /// **'Maku looks for Chromecasts, AirPlay receivers and DLNA TVs on this network. Check the TV is on and on the same Wi-Fi.'**
  String get castHelp;

  /// No description provided for @castingTo.
  ///
  /// In en, this message translates to:
  /// **'Casting to {device}'**
  String castingTo(String device);

  /// No description provided for @couldntLoadThis.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load this'**
  String get couldntLoadThis;

  /// No description provided for @catalogNoTitles.
  ///
  /// In en, this message translates to:
  /// **'No titles in this catalog yet.'**
  String get catalogNoTitles;

  /// No description provided for @speedChartEmpty.
  ///
  /// In en, this message translates to:
  /// **'Download speed: no data yet'**
  String get speedChartEmpty;

  /// No description provided for @speedChartLabel.
  ///
  /// In en, this message translates to:
  /// **'Download speed over the last few minutes, peak {peak} a second'**
  String speedChartLabel(String peak);

  /// No description provided for @agoTime.
  ///
  /// In en, this message translates to:
  /// **'{time} ago'**
  String agoTime(String time);

  /// No description provided for @now.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get now;

  /// No description provided for @lastDownload.
  ///
  /// In en, this message translates to:
  /// **'Last download'**
  String get lastDownload;

  /// No description provided for @speedChartHint.
  ///
  /// In en, this message translates to:
  /// **'The speed shows here while something downloads'**
  String get speedChartHint;

  /// No description provided for @nowLower.
  ///
  /// In en, this message translates to:
  /// **'now'**
  String get nowLower;

  /// No description provided for @atTheEnd.
  ///
  /// In en, this message translates to:
  /// **'at the end'**
  String get atTheEnd;

  /// No description provided for @minutesSecondsShort.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min {seconds} s'**
  String minutesSecondsShort(int minutes, int seconds);

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// Two lines of sample subtitle text, separated by a line break.
  ///
  /// In en, this message translates to:
  /// **'You said this would only take a minute.\nIt never takes a minute.'**
  String get subtitlePreviewText;

  /// No description provided for @apiToken.
  ///
  /// In en, this message translates to:
  /// **'API token'**
  String get apiToken;

  /// No description provided for @apiKey.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get apiKey;

  /// No description provided for @debridService.
  ///
  /// In en, this message translates to:
  /// **'Debrid service'**
  String get debridService;

  /// No description provided for @debridRejectedToken.
  ///
  /// In en, this message translates to:
  /// **'{service} didn’t accept that {token}'**
  String debridRejectedToken(String service, String token);

  /// No description provided for @debridBlocked.
  ///
  /// In en, this message translates to:
  /// **'{service} blocked this connection'**
  String debridBlocked(String service);

  /// No description provided for @debridNeedsPremium.
  ///
  /// In en, this message translates to:
  /// **'{service} needs a premium account for this'**
  String debridNeedsPremium(String service);

  /// No description provided for @couldntReach.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t reach {service}'**
  String couldntReach(String service);

  /// No description provided for @debridServiceNamed.
  ///
  /// In en, this message translates to:
  /// **'Debrid service: {service}'**
  String debridServiceNamed(String service);

  /// No description provided for @keyRejected.
  ///
  /// In en, this message translates to:
  /// **'Key rejected'**
  String get keyRejected;

  /// No description provided for @premiumRequired.
  ///
  /// In en, this message translates to:
  /// **'Premium required'**
  String get premiumRequired;

  /// No description provided for @connectionBlocked.
  ///
  /// In en, this message translates to:
  /// **'Connection blocked'**
  String get connectionBlocked;

  /// No description provided for @cantReach.
  ///
  /// In en, this message translates to:
  /// **'Can’t reach {service}'**
  String cantReach(String service);

  /// No description provided for @accountProblem.
  ///
  /// In en, this message translates to:
  /// **'Account problem'**
  String get accountProblem;

  /// No description provided for @connected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connected;

  /// No description provided for @premium.
  ///
  /// In en, this message translates to:
  /// **'Premium'**
  String get premium;

  /// No description provided for @endsToday.
  ///
  /// In en, this message translates to:
  /// **'ends today'**
  String get endsToday;

  /// No description provided for @daysLeft.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day left} other{{count} days left}}'**
  String daysLeft(int count);

  /// No description provided for @pasteTokenFirst.
  ///
  /// In en, this message translates to:
  /// **'Paste your {token} first'**
  String pasteTokenFirst(String token);

  /// No description provided for @keyringSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save the key to your system keyring'**
  String get keyringSaveFailed;

  /// No description provided for @keyringRemoveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t remove the key from your system keyring'**
  String get keyringRemoveFailed;

  /// No description provided for @renewPremium.
  ///
  /// In en, this message translates to:
  /// **'Renew premium'**
  String get renewPremium;

  /// No description provided for @update.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get update;

  /// No description provided for @checkAgain.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get checkAgain;

  /// No description provided for @service.
  ///
  /// In en, this message translates to:
  /// **'Service'**
  String get service;

  /// No description provided for @connect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// No description provided for @untilDate.
  ///
  /// In en, this message translates to:
  /// **'until {date}'**
  String untilDate(String date);

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @connectDebridService.
  ///
  /// In en, this message translates to:
  /// **'Connect a debrid service'**
  String get connectDebridService;

  /// No description provided for @toPlayInApp.
  ///
  /// In en, this message translates to:
  /// **'to play in Maku'**
  String get toPlayInApp;

  /// No description provided for @premiumEndsToday.
  ///
  /// In en, this message translates to:
  /// **'Premium ends today'**
  String get premiumEndsToday;

  /// No description provided for @premiumEndsIn.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Premium ends tomorrow} other{Premium ends in {count} days}}'**
  String premiumEndsIn(int count);

  /// No description provided for @manage.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get manage;

  /// No description provided for @getYourToken.
  ///
  /// In en, this message translates to:
  /// **'Get your {token}'**
  String getYourToken(String token);

  /// No description provided for @pasteToken.
  ///
  /// In en, this message translates to:
  /// **'Paste {token}'**
  String pasteToken(String token);

  /// No description provided for @blurbRealDebrid.
  ///
  /// In en, this message translates to:
  /// **'The most widely used, with the largest cache.'**
  String get blurbRealDebrid;

  /// No description provided for @blurbAllDebrid.
  ///
  /// In en, this message translates to:
  /// **'A large cache and many supported file hosts.'**
  String get blurbAllDebrid;

  /// No description provided for @blurbPremiumize.
  ///
  /// In en, this message translates to:
  /// **'Cloud storage and Usenet in one plan.'**
  String get blurbPremiumize;

  /// No description provided for @blurbTorBox.
  ///
  /// In en, this message translates to:
  /// **'A newer service with fast downloads and Usenet.'**
  String get blurbTorBox;

  /// No description provided for @blurbDebridLink.
  ///
  /// In en, this message translates to:
  /// **'A European service with a built-in seedbox.'**
  String get blurbDebridLink;

  /// No description provided for @welcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Maku'**
  String get welcomeTitle;

  /// No description provided for @onboardingRejectedToken.
  ///
  /// In en, this message translates to:
  /// **'{service} didn’t accept that {token}. Check you copied all of it.'**
  String onboardingRejectedToken(String service, String token);

  /// No description provided for @onboardingBlocked.
  ///
  /// In en, this message translates to:
  /// **'{service} blocked this connection. Try turning off your VPN.'**
  String onboardingBlocked(String service);

  /// No description provided for @onboardingNeedsPremium.
  ///
  /// In en, this message translates to:
  /// **'{service} needs a premium account for this.'**
  String onboardingNeedsPremium(String service);

  /// No description provided for @onboardingCouldntReach.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t reach {service}. Check your connection and try again.'**
  String onboardingCouldntReach(String service);

  /// No description provided for @getStarted.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get getStarted;

  /// No description provided for @continueAction.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueAction;

  /// No description provided for @startWatching.
  ///
  /// In en, this message translates to:
  /// **'Start watching'**
  String get startWatching;

  /// No description provided for @chooseYourService.
  ///
  /// In en, this message translates to:
  /// **'Choose your service'**
  String get chooseYourService;

  /// No description provided for @chooseServiceBody.
  ///
  /// In en, this message translates to:
  /// **'Maku doesn’t host any video. It finds sources through Torrentio, and a debrid service turns them into direct, high-speed streams. Pick the one you have an account with.'**
  String get chooseServiceBody;

  /// No description provided for @switchServicesLater.
  ///
  /// In en, this message translates to:
  /// **'You can switch services later in Settings.'**
  String get switchServicesLater;

  /// No description provided for @connectServiceBody.
  ///
  /// In en, this message translates to:
  /// **'Maku plays through your {service} account. Playback starts in seconds and nothing is torrented from your computer.'**
  String connectServiceBody(String service);

  /// No description provided for @signInStep.
  ///
  /// In en, this message translates to:
  /// **'Sign in to {service}. Playing needs a premium plan.'**
  String signInStep(String service);

  /// No description provided for @copyTokenStep.
  ///
  /// In en, this message translates to:
  /// **'Copy the {token} from your account.'**
  String copyTokenStep(String token);

  /// No description provided for @openTokenPage.
  ///
  /// In en, this message translates to:
  /// **'Open {token} page'**
  String openTokenPage(String token);

  /// No description provided for @pasteItHere.
  ///
  /// In en, this message translates to:
  /// **'Paste it here.'**
  String get pasteItHere;

  /// No description provided for @keptInKeyring.
  ///
  /// In en, this message translates to:
  /// **'Kept in your system keyring and only sent to {service} and Torrentio.'**
  String keptInKeyring(String service);

  /// No description provided for @welcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Movies and series in one calm place. Find something to watch, keep track of what you’ve seen, and play it right here.'**
  String get welcomeBody;

  /// No description provided for @featureDiscover.
  ///
  /// In en, this message translates to:
  /// **'What’s popular, top rated and new, by genre or year.'**
  String get featureDiscover;

  /// No description provided for @featureTrackTitle.
  ///
  /// In en, this message translates to:
  /// **'Keep track'**
  String get featureTrackTitle;

  /// No description provided for @featureTrack.
  ///
  /// In en, this message translates to:
  /// **'A watchlist, Continue watching, and a calendar of new episodes.'**
  String get featureTrack;

  /// No description provided for @featurePlayTitle.
  ///
  /// In en, this message translates to:
  /// **'Press Play'**
  String get featurePlayTitle;

  /// No description provided for @featurePlay.
  ///
  /// In en, this message translates to:
  /// **'Maku picks the best source for your screen and plays it in its own player.'**
  String get featurePlay;

  /// No description provided for @featureAddons.
  ///
  /// In en, this message translates to:
  /// **'Works with Stremio add-ons for more sources and subtitles.'**
  String get featureAddons;

  /// No description provided for @signedInTo.
  ///
  /// In en, this message translates to:
  /// **'Signed in to {service}.'**
  String signedInTo(String service);

  /// No description provided for @signedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in to {service} as {name}.'**
  String signedInAs(String service, String name);

  /// No description provided for @allSet.
  ///
  /// In en, this message translates to:
  /// **'You’re all set'**
  String get allSet;

  /// No description provided for @streamsWontPlay.
  ///
  /// In en, this message translates to:
  /// **'{problem}. Streams won’t play until this is fixed.'**
  String streamsWontPlay(String problem);

  /// No description provided for @premiumActive.
  ///
  /// In en, this message translates to:
  /// **'Premium is active.'**
  String get premiumActive;

  /// No description provided for @premiumUntil.
  ///
  /// In en, this message translates to:
  /// **'Premium until {date}.'**
  String premiumUntil(String date);

  /// No description provided for @tipSearch.
  ///
  /// In en, this message translates to:
  /// **'Search for any movie, series or person'**
  String get tipSearch;

  /// No description provided for @tipRightClick.
  ///
  /// In en, this message translates to:
  /// **'Any title, for more options'**
  String get tipRightClick;

  /// No description provided for @connectedAs.
  ///
  /// In en, this message translates to:
  /// **'Connected as {name}'**
  String connectedAs(String name);

  /// No description provided for @change.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get change;

  /// No description provided for @rightClick.
  ///
  /// In en, this message translates to:
  /// **'Right-click'**
  String get rightClick;

  /// No description provided for @stepOf.
  ///
  /// In en, this message translates to:
  /// **'Step {current} of {total}'**
  String stepOf(int current, int total);

  /// No description provided for @connectDebridToDownload.
  ///
  /// In en, this message translates to:
  /// **'Connect a debrid service to download'**
  String get connectDebridToDownload;

  /// No description provided for @downloadsSavedFrom.
  ///
  /// In en, this message translates to:
  /// **'Downloads are saved from {service} links.'**
  String downloadsSavedFrom(String service);

  /// No description provided for @preparingDownload.
  ///
  /// In en, this message translates to:
  /// **'Preparing download'**
  String get preparingDownload;

  /// No description provided for @waitsForWifi.
  ///
  /// In en, this message translates to:
  /// **'waits for Wi-Fi'**
  String get waitsForWifi;

  /// No description provided for @noCachedSource.
  ///
  /// In en, this message translates to:
  /// **'No cached {service} source was found. Pick one from Streams.'**
  String noCachedSource(String service);

  /// No description provided for @couldntDownload.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t download'**
  String get couldntDownload;

  /// No description provided for @checkConnectionTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again.'**
  String get checkConnectionTryAgain;

  /// No description provided for @waitingForWifiOrConnection.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Wi-Fi or a connection'**
  String get waitingForWifiOrConnection;

  /// No description provided for @queued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get queued;

  /// No description provided for @bytesOf.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total}'**
  String bytesOf(String done, String total);

  /// No description provided for @pauseDownload.
  ///
  /// In en, this message translates to:
  /// **'Pause download'**
  String get pauseDownload;

  /// No description provided for @resumeDownload.
  ///
  /// In en, this message translates to:
  /// **'Resume download'**
  String get resumeDownload;

  /// No description provided for @downloadEpisode.
  ///
  /// In en, this message translates to:
  /// **'Download Episode'**
  String get downloadEpisode;

  /// No description provided for @downloadForOffline.
  ///
  /// In en, this message translates to:
  /// **'Download for offline'**
  String get downloadForOffline;

  /// No description provided for @removeDownloadItem.
  ///
  /// In en, this message translates to:
  /// **'Remove download'**
  String get removeDownloadItem;

  /// No description provided for @languageMultiple.
  ///
  /// In en, this message translates to:
  /// **'Multiple languages'**
  String get languageMultiple;

  /// No description provided for @languageDualAudio.
  ///
  /// In en, this message translates to:
  /// **'Dual audio'**
  String get languageDualAudio;

  /// No description provided for @languageLatinSpanish.
  ///
  /// In en, this message translates to:
  /// **'Latin Spanish'**
  String get languageLatinSpanish;

  /// No description provided for @languageCantonese.
  ///
  /// In en, this message translates to:
  /// **'Cantonese'**
  String get languageCantonese;

  /// No description provided for @languageCzech.
  ///
  /// In en, this message translates to:
  /// **'Czech'**
  String get languageCzech;

  /// No description provided for @languageSlovak.
  ///
  /// In en, this message translates to:
  /// **'Slovak'**
  String get languageSlovak;

  /// No description provided for @languageDanish.
  ///
  /// In en, this message translates to:
  /// **'Danish'**
  String get languageDanish;

  /// No description provided for @languageSwedish.
  ///
  /// In en, this message translates to:
  /// **'Swedish'**
  String get languageSwedish;

  /// No description provided for @languageNorwegian.
  ///
  /// In en, this message translates to:
  /// **'Norwegian'**
  String get languageNorwegian;

  /// No description provided for @languageFinnish.
  ///
  /// In en, this message translates to:
  /// **'Finnish'**
  String get languageFinnish;

  /// No description provided for @languageThai.
  ///
  /// In en, this message translates to:
  /// **'Thai'**
  String get languageThai;

  /// No description provided for @languageGreek.
  ///
  /// In en, this message translates to:
  /// **'Greek'**
  String get languageGreek;

  /// No description provided for @languageHungarian.
  ///
  /// In en, this message translates to:
  /// **'Hungarian'**
  String get languageHungarian;

  /// No description provided for @languageRomanian.
  ///
  /// In en, this message translates to:
  /// **'Romanian'**
  String get languageRomanian;

  /// No description provided for @languageBulgarian.
  ///
  /// In en, this message translates to:
  /// **'Bulgarian'**
  String get languageBulgarian;

  /// No description provided for @languageCroatian.
  ///
  /// In en, this message translates to:
  /// **'Croatian'**
  String get languageCroatian;

  /// No description provided for @languageSerbian.
  ///
  /// In en, this message translates to:
  /// **'Serbian'**
  String get languageSerbian;

  /// No description provided for @languageHebrew.
  ///
  /// In en, this message translates to:
  /// **'Hebrew'**
  String get languageHebrew;

  /// No description provided for @languageVietnamese.
  ///
  /// In en, this message translates to:
  /// **'Vietnamese'**
  String get languageVietnamese;

  /// No description provided for @languageIndonesian.
  ///
  /// In en, this message translates to:
  /// **'Indonesian'**
  String get languageIndonesian;

  /// No description provided for @languageMalay.
  ///
  /// In en, this message translates to:
  /// **'Malay'**
  String get languageMalay;

  /// No description provided for @languageFilipino.
  ///
  /// In en, this message translates to:
  /// **'Filipino'**
  String get languageFilipino;

  /// No description provided for @languagePersian.
  ///
  /// In en, this message translates to:
  /// **'Persian'**
  String get languagePersian;

  /// No description provided for @languageUrdu.
  ///
  /// In en, this message translates to:
  /// **'Urdu'**
  String get languageUrdu;

  /// No description provided for @languageLithuanian.
  ///
  /// In en, this message translates to:
  /// **'Lithuanian'**
  String get languageLithuanian;

  /// No description provided for @languageLatvian.
  ///
  /// In en, this message translates to:
  /// **'Latvian'**
  String get languageLatvian;

  /// No description provided for @languageEstonian.
  ///
  /// In en, this message translates to:
  /// **'Estonian'**
  String get languageEstonian;

  /// No description provided for @matchesQualitySetting.
  ///
  /// In en, this message translates to:
  /// **'Matches your quality setting'**
  String get matchesQualitySetting;

  /// No description provided for @qualityFallback.
  ///
  /// In en, this message translates to:
  /// **'{quality} fallback for {target}'**
  String qualityFallback(String quality, String target);

  /// No description provided for @dataSaver.
  ///
  /// In en, this message translates to:
  /// **'Data saver'**
  String get dataSaver;

  /// No description provided for @sizeUnknown.
  ///
  /// In en, this message translates to:
  /// **'Size unknown'**
  String get sizeUnknown;

  /// No description provided for @directSource.
  ///
  /// In en, this message translates to:
  /// **'Direct source'**
  String get directSource;

  /// No description provided for @seedCountUnknown.
  ///
  /// In en, this message translates to:
  /// **'Seed count unknown'**
  String get seedCountUnknown;

  /// No description provided for @apiAnswered.
  ///
  /// In en, this message translates to:
  /// **'{service} answered {status}'**
  String apiAnswered(String service, String status);

  /// No description provided for @apiTookTooLong.
  ///
  /// In en, this message translates to:
  /// **'{service} took too long to answer'**
  String apiTookTooLong(String service);

  /// No description provided for @apiNoRecord.
  ///
  /// In en, this message translates to:
  /// **'{service} has no record of {id}'**
  String apiNoRecord(String service, String id);

  /// No description provided for @apiDebridManifest.
  ///
  /// In en, this message translates to:
  /// **'Connect {service} from Settings instead of installing a manifest with a token'**
  String apiDebridManifest(String service);

  /// No description provided for @apiNoManifestAt.
  ///
  /// In en, this message translates to:
  /// **'No add-on manifest at {host}'**
  String apiNoManifestAt(String host);

  /// No description provided for @apiNoManifestHere.
  ///
  /// In en, this message translates to:
  /// **'No add-on manifest at that address'**
  String get apiNoManifestHere;

  /// No description provided for @apiNotManifest.
  ///
  /// In en, this message translates to:
  /// **'That URL doesn’t serve a Stremio add-on manifest'**
  String get apiNotManifest;

  /// No description provided for @couldntReachAddon.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t reach that add-on'**
  String get couldntReachAddon;

  /// No description provided for @searchFailed.
  ///
  /// In en, this message translates to:
  /// **'Search didn’t work. Try again.'**
  String get searchFailed;

  /// No description provided for @watchSubscription.
  ///
  /// In en, this message translates to:
  /// **'Subscription'**
  String get watchSubscription;

  /// No description provided for @watchFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get watchFree;

  /// No description provided for @watchFreeWithAds.
  ///
  /// In en, this message translates to:
  /// **'Free with ads'**
  String get watchFreeWithAds;

  /// No description provided for @watchRentOrBuy.
  ///
  /// In en, this message translates to:
  /// **'Rent or buy'**
  String get watchRentOrBuy;

  /// No description provided for @watchRent.
  ///
  /// In en, this message translates to:
  /// **'Rent'**
  String get watchRent;

  /// No description provided for @watchBuy.
  ///
  /// In en, this message translates to:
  /// **'Buy'**
  String get watchBuy;

  /// No description provided for @watchSubAndDub.
  ///
  /// In en, this message translates to:
  /// **'Sub and dub'**
  String get watchSubAndDub;

  /// No description provided for @watchSubtitled.
  ///
  /// In en, this message translates to:
  /// **'Subtitled'**
  String get watchSubtitled;

  /// No description provided for @offlineFileRemoved.
  ///
  /// In en, this message translates to:
  /// **'The file was removed. Download it again.'**
  String get offlineFileRemoved;

  /// No description provided for @offlineCouldNotStart.
  ///
  /// In en, this message translates to:
  /// **'The download could not start.'**
  String get offlineCouldNotStart;

  /// No description provided for @offlineNoConnection.
  ///
  /// In en, this message translates to:
  /// **'No connection. Resume to try again.'**
  String get offlineNoConnection;

  /// No description provided for @offlineNoSpace.
  ///
  /// In en, this message translates to:
  /// **'Not enough free space.'**
  String get offlineNoSpace;

  /// No description provided for @offlineServerRefused.
  ///
  /// In en, this message translates to:
  /// **'The server refused the download (HTTP {code}).'**
  String offlineServerRefused(String code);

  /// No description provided for @offlineFailed.
  ///
  /// In en, this message translates to:
  /// **'The download failed. Resume to try again.'**
  String get offlineFailed;

  /// No description provided for @offlineFileMissing.
  ///
  /// In en, this message translates to:
  /// **'The finished file is missing. Download it again.'**
  String get offlineFileMissing;

  /// No description provided for @downloadedForOffline.
  ///
  /// In en, this message translates to:
  /// **'Downloaded for offline'**
  String get downloadedForOffline;

  /// No description provided for @noPlayerChosen.
  ///
  /// In en, this message translates to:
  /// **'No player chosen'**
  String get noPlayerChosen;

  /// No description provided for @couldntOpenThePlayer.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open the player'**
  String get couldntOpenThePlayer;

  /// No description provided for @couldntStartPlayer.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t start {player}'**
  String couldntStartPlayer(String player);

  /// No description provided for @couldntOpenPlayer.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open {player}'**
  String couldntOpenPlayer(String player);

  /// No description provided for @hashMatch.
  ///
  /// In en, this message translates to:
  /// **'Hash match'**
  String get hashMatch;

  /// No description provided for @filenameMatch.
  ///
  /// In en, this message translates to:
  /// **'Filename match'**
  String get filenameMatch;

  /// No description provided for @castUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t reach {device}. Check it is on and on the same network.'**
  String castUnreachable(String device);

  /// No description provided for @castLost.
  ///
  /// In en, this message translates to:
  /// **'Lost the connection to {device}.'**
  String castLost(String device);

  /// No description provided for @castNeedsPairing.
  ///
  /// In en, this message translates to:
  /// **'{device} needs pairing or a password, which Maku can’t do yet.'**
  String castNeedsPairing(String device);

  /// No description provided for @libraryNotMaku.
  ///
  /// In en, this message translates to:
  /// **'This file isn’t a Maku library.'**
  String get libraryNotMaku;

  /// No description provided for @libraryNewerVersion.
  ///
  /// In en, this message translates to:
  /// **'This library was exported by a newer version of Maku. Update Maku to import it.'**
  String get libraryNewerVersion;

  /// No description provided for @libraryTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This file is too large to be a Maku library.'**
  String get libraryTooLarge;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @seeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get seeAll;

  /// No description provided for @loadingEllipsis.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loadingEllipsis;

  /// No description provided for @noMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches'**
  String get noMatches;

  /// No description provided for @chooseEllipsis.
  ///
  /// In en, this message translates to:
  /// **'Choose…'**
  String get chooseEllipsis;

  /// No description provided for @dismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismiss;

  /// No description provided for @verified.
  ///
  /// In en, this message translates to:
  /// **'Verified'**
  String get verified;

  /// No description provided for @minimize.
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get minimize;

  /// No description provided for @maximize.
  ///
  /// In en, this message translates to:
  /// **'Maximize'**
  String get maximize;

  /// No description provided for @restore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restore;

  /// No description provided for @scrollLeft.
  ///
  /// In en, this message translates to:
  /// **'Scroll left'**
  String get scrollLeft;

  /// No description provided for @scrollRight.
  ///
  /// In en, this message translates to:
  /// **'Scroll right'**
  String get scrollRight;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loading;

  /// No description provided for @countUnread.
  ///
  /// In en, this message translates to:
  /// **'{label}, {count} unread'**
  String countUnread(String label, int count);

  /// No description provided for @ratedOutOf10.
  ///
  /// In en, this message translates to:
  /// **'Rated {rating} out of 10'**
  String ratedOutOf10(String rating);

  /// No description provided for @settingsGroupSync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get settingsGroupSync;

  /// No description provided for @settingSync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get settingSync;

  /// No description provided for @settingSyncCode.
  ///
  /// In en, this message translates to:
  /// **'Sync code'**
  String get settingSyncCode;

  /// No description provided for @settingSyncServer.
  ///
  /// In en, this message translates to:
  /// **'Sync server'**
  String get settingSyncServer;

  /// No description provided for @syncIntro.
  ///
  /// In en, this message translates to:
  /// **'Keep your watchlist, progress and history the same on every device. The library is encrypted on this device before it\'s sent, so the server can\'t read it.'**
  String get syncIntro;

  /// No description provided for @syncStart.
  ///
  /// In en, this message translates to:
  /// **'Start syncing'**
  String get syncStart;

  /// No description provided for @syncJoin.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get syncJoin;

  /// No description provided for @syncHaveCode.
  ///
  /// In en, this message translates to:
  /// **'Have a code from another device?'**
  String get syncHaveCode;

  /// No description provided for @syncCodeHint.
  ///
  /// In en, this message translates to:
  /// **'XXXXX-XXXXX-XXXXX-XXXXX'**
  String get syncCodeHint;

  /// No description provided for @syncServerHint.
  ///
  /// In en, this message translates to:
  /// **'https://sync.example.com'**
  String get syncServerHint;

  /// No description provided for @syncEnterCode.
  ///
  /// In en, this message translates to:
  /// **'Enter the sync code from your other device first'**
  String get syncEnterCode;

  /// No description provided for @syncCodeDescription.
  ///
  /// In en, this message translates to:
  /// **'Enter this code on your other devices. Anyone with it can see your library, so keep it private.'**
  String get syncCodeDescription;

  /// No description provided for @syncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncNow;

  /// No description provided for @syncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get syncing;

  /// No description provided for @syncedJustNow.
  ///
  /// In en, this message translates to:
  /// **'Synced just now'**
  String get syncedJustNow;

  /// No description provided for @syncedAgo.
  ///
  /// In en, this message translates to:
  /// **'Synced {time} ago'**
  String syncedAgo(String time);

  /// No description provided for @syncOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get syncOn;

  /// No description provided for @syncTurnOff.
  ///
  /// In en, this message translates to:
  /// **'Turn off'**
  String get syncTurnOff;

  /// No description provided for @syncTurnOffTitle.
  ///
  /// In en, this message translates to:
  /// **'Turn off sync on this device?'**
  String get syncTurnOffTitle;

  /// No description provided for @syncTurnOffDescription.
  ///
  /// In en, this message translates to:
  /// **'The library here stays as it is. Other devices keep syncing with each other.'**
  String get syncTurnOffDescription;

  /// No description provided for @syncEraseTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete the synced library?'**
  String get syncEraseTitle;

  /// No description provided for @syncEraseDescription.
  ///
  /// In en, this message translates to:
  /// **'Deletes the encrypted copy on the server and turns off sync here. Each device keeps its own library, but they stop syncing.'**
  String get syncEraseDescription;

  /// No description provided for @syncErase.
  ///
  /// In en, this message translates to:
  /// **'Delete from server'**
  String get syncErase;

  /// No description provided for @syncCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Sync code'**
  String get syncCodeLabel;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @hide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get hide;

  /// No description provided for @syncNoServer.
  ///
  /// In en, this message translates to:
  /// **'This build has no sync server. Enter the address of one.'**
  String get syncNoServer;

  /// No description provided for @syncOffline.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the sync server.'**
  String get syncOffline;

  /// No description provided for @syncServerError.
  ///
  /// In en, this message translates to:
  /// **'The sync server had a problem. Try again later.'**
  String get syncServerError;

  /// No description provided for @syncCodeNotFound.
  ///
  /// In en, this message translates to:
  /// **'No library uses this code. Check it and try again.'**
  String get syncCodeNotFound;

  /// No description provided for @syncTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The library is too large to sync.'**
  String get syncTooLarge;

  /// No description provided for @syncNewerVersion.
  ///
  /// In en, this message translates to:
  /// **'A newer version of Maku synced this library. Update Maku to keep syncing.'**
  String get syncNewerVersion;

  /// No description provided for @syncDamaged.
  ///
  /// In en, this message translates to:
  /// **'The synced library can\'t be read with this code.'**
  String get syncDamaged;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

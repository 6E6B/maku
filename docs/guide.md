# Maku guide

Maku plays debrid streams through Torrentio. It works with Real-Debrid, AllDebrid, Premiumize, TorBox and Debrid-Link, one at a time. Pick a service during first-run setup or in **Settings → General → Account**, then paste the API token or key from a premium account. Torrentio's `[XX+]` tag marks a cached stream (`RD`, `AD`, `PM`, `TB` or `DL`).

## Built-in sources

Maku works without setup beyond that token. Three sources are built in and can't be uninstalled:

- **Cinemeta** for titles, catalogs and search.
- **Torrentio** for streams. Its options (providers, quality filters and so on) are kept in `torrentioOptions` in `library.json`. The debrid token is stored in the system keyring, along with which service it belongs to, and added when Maku asks Torrentio.
- **OpenSubtitles v3** for subtitles, matched by file hash.

Other Stremio add-ons with streams or subtitles can be added in **Settings → Add-ons → Manage**. Maku lists them after the built-in sources. Libraries saved by older versions are migrated: the Cinemeta and Torrentio entries are dropped, Torrentio's options move to `torrentioOptions`, and a Real-Debrid token saved in a Torrentio URL moves to the keyring.

## Title and episode details

**About** shows extra title facts from Kitsu for anime and TMDB for movies and TV when available: where to watch (JustWatch data via TMDB, or Kitsu's official streams), the series cast by episode count or an anime's voice cast, creators, and box office. On wide windows the hero's credits column lists the IMDb rating, Rotten Tomatoes Tomatometer and Metascore under each site's official mark (logos in `assets/ratings`, from Wikimedia Commons); critics' scores come from Wikidata (no key needed). Narrow layouts keep IMDb in the meta line, and About links to every site. **More like this** uses TMDB recommendations, and a film's collection, falling back to the genre's top titles. The **Episode details** button opens the full synopsis, with runtime and credits where available. Direct TMDB requests require a TMDB API Read Access Token. To enable them in a local build, put the token under `TMDB_READ_TOKEN` in a JSON file outside the repository and pass `--dart-define-from-file=/path/to/your/file.json` to Flutter. Build definitions are embedded in the app. Keep your personal token out of distributed builds.

## Weekly shows and watch history

Home shows **New episodes** when the next unwatched episode of a series you caught up on has aired. In **Library → Series progress**, search for a series or filter by episodes left, caught up, or ended. **Library → History** lists dated watches, including rewatches. Older libraries keep their watched flags with unknown dates.

Choose **Remind me** from an upcoming episode’s menu for a desktop notification on its air date. Maku checks while it is running and catches up on launch. Choose **Not interested** from a title’s menu to hide it on Home and Discover. You can find the title in search and choose **Show in recommendations** to restore it.

When Torrentio starts an uncached debrid download, the player and notification bell show its progress. You can leave the player and open the ready source from the bell. Download monitoring lasts for the current app session.

In the player’s **Playback settings → Sleep timer** menu, choose 15, 30, 45 or 60 minutes to pause playback, or **Stop after this episode** to prevent autoplay for the current episode.

## Syncing between devices

**Settings → Library → Sync** keeps the library the same on every device: the watchlist, watched titles and episodes, progress, reminders, hidden titles, audio and subtitle choices, and the playback and display settings. Add-ons, the debrid token and device-only settings (downloads folder, window and casting choices) stay on each device.

Press **Start syncing** on one device to get a sync code, then enter it under **Have a code from another device?** on the others. The code is the account: there is no sign-up, and anyone with the code can read and change the library, so keep it private. Lose every device and the code, and the synced library is gone with them. **Show** reveals the code again on any synced device.

The library is encrypted on the device with a key derived from the code. The server stores only that encrypted copy under a hash of a second key, so it never sees the code or the library. Each change is stamped per item, and the latest change to an item wins, so editing on two devices at once loses neither change. Libraries already on a device when it joins give way to the synced one where they clash. Removals are remembered for a year.

Maku syncs about 15 seconds after a change, every five minutes while open, and when it comes to the front. **Turn off** stops syncing on this device and leaves its library as it is. **Delete from server** erases the synced copy for every device.

Builds have no server built in unless `SYNC_URL` is set at build time; otherwise enter its address under **Sync server**. The server is [maku-sync](https://github.com/6E6B/maku-sync), a Cloudflare Worker you can deploy on the free plan.

## Casting to a TV

Maku can play on a Chromecast or Google TV, a DLNA TV or renderer (most smart TVs, Kodi), or an AirPlay receiver on the same network. Press the cast button in the player's top bar, or in the title bar once a TV has been found, then pick a TV. What's playing moves there at the same spot. Everything you play after that goes to the TV until you choose **Stop casting**, which brings playback back to this device where the TV was. Closing the player stops the TV but stays connected. If the TV drops off the network, playback carries on here, paused.

While casting, the player controls the TV: play, pause, seek, the TV's volume (Up and Down keys too), next episode and switching sources if the TV can't play one. Online subtitles reach Chromecast and DLNA TVs. AirPlay can't take them. Speed, delays, frame stepping, screenshots and picture in picture are hidden because they act on the local video.

- **Chromecast** plays H.264 video in MP4 or MKV. HEVC and other codecs depend on the device. When a TV refuses a file, Maku tries the next source.
- **DLNA**: many TVs can't open HTTPS links. **Settings → Playback → Relay secure links for DLNA TVs** passes them through this device as plain HTTP.
- **AirPlay**: only receivers that allow anyone to play without a password or PIN work. On an Apple TV, set **Allow Access** to **Everyone** or **Anyone on the Same Network**.
- **Downloads** cast too. Maku serves the file, and any subtitles, to the TV from this device.

If no TVs show up on Linux with ufw, allow mDNS and SSDP in: `sudo ufw allow 5353/udp` and `sudo ufw allow 1900/udp`. On iOS, finding TVs needs a multicast entitlement from Apple, so casting isn't available there yet.

## Offline downloads

With a debrid service connected, choose **Download** on a movie's page, from a movie's or an episode's menu, or from a stream's menu to save that stream. Maku saves the cached file directly, so only debrid links (`[RD+]`, `[TB+]` and so on) can be downloaded. Torrents without a debrid service and HLS links can't. A download saved through one service is fetched through the connected one if you switch.

The **Downloads** tab (Ctrl 4) lists downloads with progress, speed, time left, pause, resume and remove. The notification bell shows downloads in progress and ones that just finished. Tap one to open Downloads. On phones, the system notification shows progress, and tapping it also opens Downloads. A finished download plays from the file, even with no connection. Maku keeps the saved title and episode list, so you can play the download offline without Cinemeta. Subtitles still need a connection.

Where files are saved and how downloads run:

- **Android:** downloads run in a foreground service with a notification and continue when you leave Maku.
- **iOS:** downloads run in a background URL session and continue when you leave Maku. Files are excluded from iCloud backup.
- **Desktop:** downloads run while Maku is open and start again with a fresh link on the next launch. A notification appears when a download finishes.

On phones, downloads wait for Wi-Fi by default. To change this, use **Settings → Library → Downloads**, which also shows storage used, opens the folder on desktop and deletes all downloads.

Files are saved in an `offline` folder in Maku's app support directory. `offline.json` keeps the list of downloads but not the debrid token. When a link expires or a download is interrupted, Maku gets a new link with your current token and starts over.

## Moving your library

**Settings → Library → Export…** saves the watchlist, watched titles and episodes, progress, extra add-ons and portable settings to `maku-library-YYYY-MM-DD.json`. The file never contains the debrid token or device-only settings such as volume and video rendering. **Import…** opens a file in one of two modes:

- **Merge** adds what's new and keeps everything already on this device.
- **Replace** saves `library.backup-YYYYMMDD-HHMMSS.json` next to `library.json` first, keeping the newest three. To undo a Replace, import that backup with Replace.

Both actions are also in the command palette (Ctrl K) under "Library".

## Translations

Maku's text lives in `lib/l10n/app_en.arb`. Flutter's `gen-l10n` generates `AppLocalizations` from it (configured in `l10n.yaml`, and run automatically by `flutter pub get`, `flutter run` and `flutter build`). The generated Dart files are not committed: run `flutter pub get` after cloning. The app follows the system language and uses English when that language isn't translated. English is the only language for now.

- Widgets read strings with `context.l10n.someKey`. Code outside widgets takes an `AppLocalizations l` parameter, or uses `AppState.strings`.
- Saved data and comparisons always use fixed values such as enums or English, never translated text. Errors carry a problem enum and expose `describe(l)`.
- Technical tags (4K, HEVC, DTS, CAM) and brand names are not translated.

To add a language, copy `app_en.arb` to `app_<code>.arb` (for example `app_de.arb`), translate the values and keep the keys and `{placeholders}`. Then add the language to `CFBundleLocalizations` in `ios/Runner/Info.plist` and `macos/Runner/Info.plist`. `AppLocalizations.supportedLocales` picks up the new file automatically.

## Release builds

Use Flutter 3.50.1 and run the commands from a scratch copy when an existing bundle is running.

- Linux needs GTK 3, libmpv, libepoxy, and libsecret development packages. Run `flutter build linux --release` and distribute the entire `build/linux/x64/release/bundle` directory. The export and import dialogs use the XDG desktop portal over D-Bus, so no extra build packages are needed. At runtime, `xdg-desktop-portal` and a backend (GTK, KDE, GNOME or wlr) must be installed, as they are on most desktops.
  - For Linux desktop integration, install the contents of the bundle’s `share/` directory under `~/.local/share/` or the system data directory. Set `Exec` in the installed `applications/io.github._6e6b.maku.desktop` to the absolute path of the bundle’s `maku` executable if it is outside `PATH`. Keep the desktop filename so Wayland can match the window to its icon.
- Android needs the Android SDK. Run `flutter build apk --release --target-platform android-arm64` for an APK at `build/app/outputs/flutter-apk/app-release.apk`. To sign with your own key, create `android/key.properties` (never committed) with `storeFile` (path to the keystore, relative to `android/app`), `storePassword`, `keyAlias` and `keyPassword`. Without it, release builds are signed with the debug key, which is fine for local sideloading but can't be used to publish updates that install over each other.
- macOS needs Xcode and CocoaPods. Run `flutter build macos --release` for `build/macos/Build/Products/Release/maku.app`, a universal app for macOS 12 and later. It plays in its own player (libmpv from media_kit), shows what's playing in Control Center and takes the media keys, keeps the display awake during playback, and can float a picture-in-picture window. Shortcuts use Command where other systems use Ctrl, and Settings is also in the app menu (Command ,). The macOS build of libmpv has a smaller ffmpeg, so the Boost dialogue and Passthrough settings aren't offered there.
  - The app is sandboxed. Its `com.apple.security.files.user-selected.read-write` entitlement lets it save and open the files picked in the export and import dialogs, and `com.apple.security.assets.pictures.read-write` lets it save screenshots to Pictures.
- Windows needs Visual Studio with Desktop development with C++ and a Windows SDK. Run `flutter build windows --release` and package the entire release directory with data and dependencies. For an x64 build, run `Compress-Archive -Path build/windows/x64/runner/Release/* -DestinationPath Maku-windows-x64.zip` in PowerShell.

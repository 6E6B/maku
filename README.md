<div align="center">

<h1><img src="docs/images/banner.webp" width="100%" alt="Maku"></h1>

**A minimal movie and series player for debrid services.**

[Getting started](#getting-started) · [Features](#features) · [Guide](docs/guide.md) · [Building](#building)

</div>

<table>
  <tr>
    <td><img src="docs/screenshots/home.webp" alt="Home"></td>
    <td><img src="docs/screenshots/discover.webp" alt="Discover"></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/details-series.webp" alt="Series details"></td>
    <td><img src="docs/screenshots/details-movie.webp" alt="Movie details"></td>
  </tr>
</table>

## Features

- Streams via Torrentio with Real-Debrid, AllDebrid, Premiumize, TorBox or Debrid-Link
- Browse, search and discover with Cinemeta, plus ratings and cast from TMDB, Kitsu and Wikidata
- Watchlist, progress, history and a calendar of upcoming episodes
- Subtitles from OpenSubtitles, and support for other Stremio add-ons
- Cast to Chromecast, DLNA and AirPlay
- Offline downloads
- Linux, Windows, macOS, Android and iOS

## Getting started

Build the app (see below), pick your debrid service on first launch and paste its API token. The token is stored in the system keyring.

## Building

Requires Flutter 3.50.1. On Linux, install the GTK 3, libmpv, libepoxy and libsecret development packages.

```sh
flutter run
flutter build linux --release   # or windows, macos, apk, ios
```

TMDB features need a read access token at build time: put it under `TMDB_READ_TOKEN` in a JSON file outside the repo and pass `--dart-define-from-file=<file>`. Library sync needs a server: deploy [maku-sync](https://github.com/6E6B/maku-sync) and put its URL under `SYNC_URL` in the same file, or enter it in the app.

See the [guide](docs/guide.md) for details on every feature and platform-specific release notes.

To rebuild the launcher icons from [the SVG](assets/icon.svg), install `rsvg-convert` and run `dart tool/icons.dart`.

## License

[GPL-3.0-or-later](LICENSE).

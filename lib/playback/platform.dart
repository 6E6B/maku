import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

typedef PlaybackAction = void Function(String action, [Duration? position]);

Future<Directory> picturesDirectory() async {
  final home = Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  if (Platform.isLinux && home != null) {
    final config = Platform.environment['XDG_CONFIG_HOME'] ?? '$home/.config';
    try {
      final dirs = await File('$config/user-dirs.dirs').readAsString();
      final path = RegExp(r'^XDG_PICTURES_DIR="([^"]+)"', multiLine: true).firstMatch(dirs)?.group(1);
      if (path != null) return Directory(path.replaceFirst(r'$HOME', home));
    } on FileSystemException {
      // Use Pictures under the home directory when no XDG override is present.
    }
  }
  if (Platform.isAndroid) {
    final paths = await getExternalStorageDirectories(type: StorageDirectory.pictures);
    if (paths != null && paths.isNotEmpty) return paths.first;
  }
  return home != null ? Directory('$home${Platform.pathSeparator}Pictures') : getApplicationDocumentsDirectory();
}

class PlaybackPlatform {
  PlaybackPlatform({required this.onAction});
  final PlaybackAction onAction;

  static const _channel = MethodChannel('maku/playback');
  bool get _native => !kIsWeb && (Platform.isAndroid || Platform.isWindows || Platform.isMacOS);
  DBusClient? _bus;
  _Mpris? _mpris;
  DBusRemoteObject? _screensaver;
  int? _inhibitCookie;
  Future<void> _queue = Future.value();
  bool _closed = false;

  /// The platform channel has one handler. When a new player replaces one that
  /// is still shutting down, the old one must not unhook the new one.
  static PlaybackPlatform? _owner;

  Future<void> enter() async {
    if (kIsWeb) return;
    if (_native) {
      _owner = this;
      _channel.setMethodCallHandler((call) async {
        final argument = call.arguments;
        onAction(call.method, argument is int ? Duration(milliseconds: argument) : null);
      });
      await _invoke('enter');
    } else if (Platform.isLinux && Platform.environment['DBUS_SESSION_BUS_ADDRESS'] != null) {
      final bus = DBusClient.session();
      _bus = bus;
      final mpris = _Mpris(onAction);
      _mpris = mpris;
      _queue = () async {
        try {
          await bus.registerObject(mpris);
          await bus.requestName('org.mpris.MediaPlayer2.maku');
        } catch (_) {
          _mpris = null;
        }
      }();
      await _queue;
    }
  }

  Future<void> update({
    required String title,
    String? episode,
    String? artwork,
    required Duration duration,
    required Duration position,
    required bool playing,
    required bool canNext,
    double? fps,
    double? aspect,
    bool remote = false,
  }) {
    if (_closed || (_native && _owner != this)) return Future.value();
    return _queue = _queue
        .then((_) async {
          if (_closed) return;
          if (_native) {
            await _invoke('update', {
              'title': title,
              'episode': ?episode,
              'artwork': ?artwork,
              'duration': duration.inMilliseconds,
              'position': position.inMilliseconds,
              'playing': playing,
              'canNext': canNext,
              'fps': ?fps,
              'aspect': ?aspect,
              'remote': remote,
            });
          } else {
            await _mpris?.update(title, episode, artwork, duration, position, playing, canNext);
            await _inhibit(playing && !remote);
          }
        })
        .catchError((Object _) {});
  }

  Future<void> _inhibit(bool playing) async {
    final bus = _bus;
    if (bus == null || playing == (_inhibitCookie != null)) return;
    if (playing) {
      for (final path in ['/org/freedesktop/ScreenSaver', '/ScreenSaver']) {
        final screensaver = DBusRemoteObject(bus, name: 'org.freedesktop.ScreenSaver', path: DBusObjectPath(path));
        try {
          final response = await screensaver.callMethod('org.freedesktop.ScreenSaver', 'Inhibit', [
            const DBusString('Maku'),
            const DBusString('Playing video'),
          ], replySignature: DBusSignature('u'));
          _inhibitCookie = response.returnValues.single.asUint32();
          _screensaver = screensaver;
          return;
        } catch (_) {
          // Desktops can publish either path or omit this service.
        }
      }
    } else {
      final cookie = _inhibitCookie!;
      _inhibitCookie = null;
      try {
        await _screensaver?.callMethod('org.freedesktop.ScreenSaver', 'UnInhibit', [DBusUint32(cookie)]);
      } catch (_) {
        // The desktop may have closed the connection already.
      }
    }
  }

  Future<void> setBrightness(double value) => _invoke('brightness', value);

  /// Android: shrinks the activity into the system's picture-in-picture window.
  Future<void> enterPip() => _invoke('pip');

  /// Android: the full player takes the screen in landscape without system
  /// bars; the miniplayer gives the app its own orientation and bars back.
  Future<void> setExpanded(bool expanded) {
    if (_closed || !_native || _owner != this) return Future.value();
    return _invoke('expanded', expanded);
  }

  Future<void> _invoke(String name, [Object? value]) async {
    if (!_native) return;
    try {
      await _channel.invokeMethod<void>(name, value);
    } on MissingPluginException {
      // Widget tests and unsupported runners have no native integration.
    } on PlatformException {
      // System integrations are optional on individual devices.
    }
  }

  Future<void> dispose() async {
    _closed = true;
    await _queue;
    if (_native && _owner == this) {
      _owner = null;
      await _invoke('leave');
      _channel.setMethodCallHandler(null);
    }
    await _inhibit(false);
    await _bus?.close();
  }
}

class _Mpris extends DBusObject {
  _Mpris(this.action) : super(DBusObjectPath('/org/mpris/MediaPlayer2'));
  static const _root = 'org.mpris.MediaPlayer2';
  static const _player = 'org.mpris.MediaPlayer2.Player';
  final PlaybackAction action;
  var _metadata = DBusDict.stringVariant({});
  var _trackId = DBusObjectPath('/org/mpris/MediaPlayer2/Track/0');
  final _running = Stopwatch();
  var _position = Duration.zero;
  var _duration = Duration.zero;
  var _playing = false;
  var _next = false;
  String? _title;
  String? _episode;
  int _serial = 0;

  int get _positionUs => (_position + _running.elapsed).inMicroseconds.clamp(0, _duration.inMicroseconds);

  Future<void> update(String title, String? episode, String? artwork, Duration duration, Duration position, bool playing, bool next) async {
    final changed = <String, DBusValue>{};
    final newTrack = _title != title || _episode != episode;
    if (newTrack || duration != _duration) {
      _title = title;
      _episode = episode;
      if (newTrack) _trackId = DBusObjectPath('/org/mpris/MediaPlayer2/Track/${++_serial}');
      _metadata = DBusDict.stringVariant({
        'mpris:trackid': _trackId,
        'mpris:length': DBusInt64(duration.inMicroseconds),
        'xesam:title': DBusString(title),
        if (episode != null) 'xesam:album': DBusString(episode),
        if (artwork != null) 'mpris:artUrl': DBusString(artwork),
      });
      _duration = duration;
      changed['Metadata'] = _metadata;
      changed['CanSeek'] = DBusBoolean(duration > Duration.zero);
      changed['CanPlay'] = DBusBoolean(duration > Duration.zero);
      changed['CanPause'] = DBusBoolean(duration > Duration.zero);
    }
    if (playing != _playing) changed['PlaybackStatus'] = DBusString(playing ? 'Playing' : 'Paused');
    if (next != _next) changed['CanGoNext'] = DBusBoolean(next);
    final seeked = !newTrack && (position.inMicroseconds - _positionUs).abs() > 1000000;
    _playing = playing;
    _next = next;
    _position = position;
    _running
      ..stop()
      ..reset();
    if (playing) _running.start();
    if (changed.isNotEmpty) await emitPropertiesChanged(_player, changedProperties: changed);
    if (seeked) await emitSignal(_player, 'Seeked', [DBusInt64(_positionUs)]);
  }

  Map<String, DBusValue> _properties(String interface) => switch (interface) {
    _root => {
      'Identity': const DBusString('Maku'),
      // The installed .desktop file's name, so desktops show the app's icon.
      'DesktopEntry': const DBusString('io.github._6e6b.maku'),
      'CanQuit': const DBusBoolean(false),
      'CanRaise': const DBusBoolean(false),
      'HasTrackList': const DBusBoolean(false),
      'SupportedUriSchemes': DBusArray.string([]),
      'SupportedMimeTypes': DBusArray.string([]),
    },
    _player => {
      'PlaybackStatus': DBusString(
        _playing
            ? 'Playing'
            : _duration > Duration.zero
            ? 'Paused'
            : 'Stopped',
      ),
      'Metadata': _metadata,
      'Position': DBusInt64(_positionUs),
      'CanGoNext': DBusBoolean(_next),
      'CanGoPrevious': const DBusBoolean(false),
      'CanControl': const DBusBoolean(true),
      'CanSeek': DBusBoolean(_duration > Duration.zero),
      'CanPlay': DBusBoolean(_duration > Duration.zero),
      'CanPause': DBusBoolean(_duration > Duration.zero),
      'Rate': const DBusDouble(1.0),
      'MinimumRate': const DBusDouble(1.0),
      'MaximumRate': const DBusDouble(1.0),
      'Volume': const DBusDouble(1.0),
      'LoopStatus': const DBusString('None'),
      'Shuffle': const DBusBoolean(false),
    },
    _ => const {},
  };

  @override
  List<DBusIntrospectInterface> introspect() {
    DBusIntrospectArgument argument(String name, String signature, DBusArgumentDirection direction) =>
        DBusIntrospectArgument(DBusSignature(signature), direction, name: name);
    List<DBusIntrospectProperty> props(String interface) => [
      for (final entry in _properties(interface).entries)
        DBusIntrospectProperty(entry.key, entry.value.signature, access: DBusPropertyAccess.read),
    ];
    return [
      DBusIntrospectInterface(_root, properties: props(_root)),
      DBusIntrospectInterface(
        _player,
        properties: props(_player),
        methods: [
          for (final method in ['Play', 'Pause', 'PlayPause', 'Stop', 'Next']) DBusIntrospectMethod(method),
          DBusIntrospectMethod('Seek', args: [argument('Offset', 'x', DBusArgumentDirection.in_)]),
          DBusIntrospectMethod(
            'SetPosition',
            args: [argument('TrackId', 'o', DBusArgumentDirection.in_), argument('Position', 'x', DBusArgumentDirection.in_)],
          ),
        ],
        signals: [
          DBusIntrospectSignal('Seeked', args: [argument('Position', 'x', DBusArgumentDirection.out)]),
        ],
      ),
    ];
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async => DBusGetAllPropertiesResponse(_properties(interface));

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final property = _properties(interface)[name];
    return property == null ? DBusMethodErrorResponse.unknownProperty() : DBusGetPropertyResponse(property);
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface != _player) return DBusMethodErrorResponse.unknownMethod();
    switch (call.name) {
      case 'Play':
        action('play');
      case 'Pause' || 'Stop':
        action('pause');
      case 'PlayPause':
        action('toggle');
      case 'Next':
        if (_next) action('next');
      case 'Seek':
        if (call.signature != DBusSignature('x')) return DBusMethodErrorResponse.invalidArgs();
        action('seekRelative', Duration(microseconds: call.values.single.asInt64()));
      case 'SetPosition':
        if (call.signature != DBusSignature('ox')) return DBusMethodErrorResponse.invalidArgs();
        if (call.values.first == _trackId) action('seek', Duration(microseconds: call.values.last.asInt64()));
      default:
        return DBusMethodErrorResponse.unknownMethod();
    }
    return DBusMethodSuccessResponse();
  }
}

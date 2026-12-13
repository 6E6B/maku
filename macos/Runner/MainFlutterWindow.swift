import Cocoa
import FlutterMacOS
import IOKit.pwr_mgt
import MediaPlayer
import UserNotifications

class MainFlutterWindow: NSWindow, UNUserNotificationCenterDelegate {
  private var windowChannel: WindowChannel?
  private var playback: PlaybackControls?

  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                              withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    completionHandler([.banner, .list])
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // The app draws its own title bar under a transparent system one: the
    // traffic lights stay, placed in the app's bar by WindowChannel.
    titlebarAppearsTransparent = true
    titleVisibility = .hidden
    styleMask.insert(.fullSizeContentView)
    backgroundColor = .black
    contentMinSize = NSSize(width: 420, height: 520)
    let restored = setFrameUsingName("MainWindow")
    setFrameAutosaveName("MainWindow")
    if !restored {
      setContentSize(NSSize(width: 1280, height: 800))
      center()
    }

    RegisterGeneratedPlugins(registry: flutterViewController)

    let messenger = flutterViewController.engine.binaryMessenger
    windowChannel = WindowChannel(window: self, messenger: messenger)
    playback = PlaybackControls(messenger: messenger)

    let center = UNUserNotificationCenter.current()
    center.delegate = self
    FlutterMethodChannel(name: "maku/notifications", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard call.method == "show", let text = call.arguments as? [String], text.count == 2 else {
          result(FlutterMethodNotImplemented)
          return
        }
        center.requestAuthorization(options: [.alert]) { granted, _ in
          guard granted else {
            DispatchQueue.main.async { result(false) }
            return
          }
          let content = UNMutableNotificationContent()
          content.title = text[0]
          content.body = text[1]
          let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
          center.add(request) { error in DispatchQueue.main.async { result(error == nil) } }
        }
      }
    super.awakeFromNib()
  }
}

// MARK: - Window

/// Answers on `maku/window` (see lib/shell/window.dart): reports the window's
/// state, moves it for the app's title bar, fills the screen, shrinks it into
/// a floating picture-in-picture video, and places the traffic lights.
final class WindowChannel: NSObject {
  /// The app's title bar height (kTopBarHeight), which the traffic lights centre in.
  private static let barHeight: CGFloat = 44
  /// The close button's left edge, and the step from one button to the next.
  private static let buttonsLeft: CGFloat = 16
  private static let buttonStep: CGFloat = 20
  /// Width of the floating window, and its gap to the screen's edges.
  private static let pipWidth: CGFloat = 480
  private static let pipMargin: CGFloat = 24

  private weak var window: NSWindow?
  private let channel: FlutterMethodChannel
  private var observers: [NSObjectProtocol] = []
  /// Full screen, or where the window is headed while it animates there: AppKit
  /// keeps the style mask until the animation ends, and a second toggle during
  /// it would turn it back.
  private var fullscreen = false

  /// The app hides the traffic lights while the player's controls are hidden.
  private var buttonsHidden = false
  /// While in picture in picture: how to go back.
  private var pip: (frame: NSRect, level: NSWindow.Level, behavior: NSWindow.CollectionBehavior, minSize: NSSize)?
  /// Picture in picture asked for while the window was leaving full screen.
  private var pendingPip: Double?

  init(window: NSWindow, messenger: FlutterBinaryMessenger) {
    self.window = window
    channel = FlutterMethodChannel(name: "maku/window", binaryMessenger: messenger)
    super.init()
    fullscreen = window.styleMask.contains(.fullScreen)
    channel.setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }

    watch(NSWindow.didBecomeKeyNotification) { $0.sendState() }
    watch(NSWindow.didResignKeyNotification) { $0.sendState() }
    watch(NSWindow.didResizeNotification) {
      $0.layoutButtons()
      $0.sendState()
    }
    // The app's layout follows full screen as it starts, so it doesn't jump at the end.
    watch(NSWindow.willEnterFullScreenNotification) {
      $0.fullscreen = true
      $0.sendState()
    }
    watch(NSWindow.willExitFullScreenNotification) {
      $0.fullscreen = false
      $0.sendState()
    }
    watch(NSWindow.didExitFullScreenNotification) {
      $0.layoutButtons()
      if let aspect = $0.pendingPip {
        $0.pendingPip = nil
        _ = $0.enterPip(aspect: aspect)
      }
    }
    // Back to the full window first, so that is the frame remembered for next time.
    watch(NSWindow.willCloseNotification) { $0.exitPip(animate: false) }
    layoutButtons()
    installSettingsItem()
  }

  deinit {
    for observer in observers {
      NotificationCenter.default.removeObserver(observer)
    }
  }

  private func watch(_ name: Notification.Name, _ action: @escaping (WindowChannel) -> Void) {
    observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
      if let self { action(self) }
    })
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    guard let window else {
      result(nil)
      return
    }
    switch call.method {
    case "state":
      result(state)
    case "minimize":
      window.miniaturize(nil)
      result(nil)
    case "toggleMaximize":
      doubleClick()
      result(nil)
    case "close":
      window.performClose(nil)
      result(nil)
    case "setFullscreen":
      if let on = call.arguments as? Bool, on != fullscreen, pip == nil {
        fullscreen = on
        window.toggleFullScreen(nil)
      }
      result(nil)
    case "startDrag":
      // Moves the window with the held button, as a title bar would.
      if let event = window.currentEvent ?? NSApp.currentEvent {
        window.performDrag(with: event)
      }
      result(nil)
    case "showMenu":
      result(nil)
    case "setButtonsHidden":
      buttonsHidden = call.arguments as? Bool ?? false
      showButtons()
      result(nil)
    case "enterPip":
      let aspect = (call.arguments as? [String: Any])?["aspect"] as? Double ?? 16.0 / 9.0
      result(enterPip(aspect: aspect))
    case "exitPip":
      exitPip()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private var state: [String: Any] {
    guard let window else { return [:] }
    return [
      "maximized": window.isZoomed,
      "fullscreen": fullscreen,
      "active": window.isKeyWindow,
      "radius": 0.0,
    ]
  }

  private func sendState() {
    channel.invokeMethod("state", arguments: state)
  }

  /// What a double click on a title bar does, as set in Desktop & Dock.
  private func doubleClick() {
    guard let window else { return }
    switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
    case "Minimize": window.miniaturize(nil)
    case "None": break
    default: window.zoom(nil)
    }
  }

  // MARK: Traffic lights

  private var buttons: [NSButton] {
    guard let window else { return [] }
    return [.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }
  }

  /// Centres the traffic lights in the app's 44 pt bar instead of the system's
  /// 28 pt one, by growing the title bar container and moving the buttons along.
  /// AppKit lays them out again on resize and on leaving full screen, so this
  /// runs after each.
  private func layoutButtons() {
    guard let window, !window.styleMask.contains(.fullScreen), let close = buttons.first,
          let container = close.superview?.superview else { return }
    let height = close.frame.height
    var frame = container.frame
    frame.size.height = height + ((Self.barHeight - height) / 2).rounded()
    frame.origin.y = window.frame.height - frame.size.height
    container.frame = frame
    for (index, button) in buttons.enumerated() {
      button.setFrameOrigin(NSPoint(x: Self.buttonsLeft + CGFloat(index) * Self.buttonStep, y: button.frame.origin.y))
    }
  }

  private func showButtons() {
    let hidden = buttonsHidden || pip != nil
    for button in buttons where button.isHidden != hidden {
      button.isHidden = hidden
    }
  }

  // MARK: Picture in picture

  /// Shrinks the window to a small video of the given width over height in the
  /// bottom-right corner of its screen, above other windows and on every Space.
  private func enterPip(aspect raw: Double) -> Bool {
    guard let window else { return false }
    let aspect = raw.isFinite && raw > 0 ? min(max(raw, 0.5), 2.4) : 16.0 / 9.0
    if window.styleMask.contains(.fullScreen) {
      // Full screen is its own Space: leave it first, then float.
      pendingPip = aspect
      if fullscreen {
        fullscreen = false
        window.toggleFullScreen(nil)
        sendState()
      }
      return true
    }
    if pip == nil {
      pip = (window.frame, window.level, window.collectionBehavior, window.contentMinSize)
    }
    showButtons()
    window.level = .floating
    window.collectionBehavior.insert([.canJoinAllSpaces, .fullScreenAuxiliary])
    window.contentMinSize = NSSize(width: 200, height: 112)
    window.contentAspectRatio = NSSize(width: aspect, height: 1)
    let area = (window.screen ?? NSScreen.main)?.visibleFrame ?? window.frame
    let width = aspect >= 1 ? Self.pipWidth : (Self.pipWidth * aspect).rounded()
    let height = (width / aspect).rounded()
    let frame = NSRect(x: area.maxX - width - Self.pipMargin, y: area.minY + Self.pipMargin, width: width, height: height)
    window.setFrame(frame, display: true, animate: true)
    return true
  }

  /// Puts the window back where and how it was before enterPip.
  private func exitPip(animate: Bool = true) {
    pendingPip = nil
    guard let window, let saved = pip else { return }
    pip = nil
    // Setting increments clears the aspect ratio: AppKit keeps one or the other.
    window.resizeIncrements = NSSize(width: 1, height: 1)
    window.contentMinSize = saved.minSize
    window.level = saved.level
    window.collectionBehavior = saved.behavior
    window.setFrame(saved.frame, display: true, animate: animate)
    showButtons()
    layoutButtons()
  }

  // MARK: Menu bar

  /// Wires the app menu's Settings item (Command ,) to the app's Settings.
  private func installSettingsItem() {
    guard let appMenu = NSApp.mainMenu?.items.first?.submenu,
          let item = appMenu.items.first(where: { $0.keyEquivalent == "," }) else { return }
    item.title = "Settings…"
    item.target = self
    item.action = #selector(openSettings)
  }

  @objc private func openSettings() {
    window?.makeKeyAndOrderFront(nil)
    channel.invokeMethod("openSettings", arguments: nil)
  }
}

// MARK: - Now Playing

/// Answers on `maku/playback` (see lib/playback/platform.dart): shows what's
/// playing in Control Center and the Now Playing widget, takes the media keys
/// and AirPods' controls, and keeps the display awake while a video plays here.
final class PlaybackControls {
  private let channel: FlutterMethodChannel
  private var active = false
  private var targets: [(MPRemoteCommand, Any)] = []
  private var assertion: IOPMAssertionID?
  private var title: String?
  private var episode: String?
  private var artworkUrl: String?
  private var artwork: MPMediaItemArtwork?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "maku/playback", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return }
      switch call.method {
      case "enter": self.enter()
      case "update": if let map = call.arguments as? [String: Any] { self.update(map) }
      case "leave": self.leave()
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      result(nil)
    }
  }

  private func enter() {
    if active { return }
    active = true
    let commands = MPRemoteCommandCenter.shared()
    let send = { [weak self] (method: String, argument: Any?) in
      self?.channel.invokeMethod(method, arguments: argument)
    }
    func on(_ command: MPRemoteCommand, _ handler: @escaping (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus) {
      command.isEnabled = true
      targets.append((command, command.addTarget(handler: handler)))
    }
    on(commands.playCommand) { _ in send("play", nil); return .success }
    on(commands.pauseCommand) { _ in send("pause", nil); return .success }
    on(commands.stopCommand) { _ in send("pause", nil); return .success }
    on(commands.togglePlayPauseCommand) { _ in send("toggle", nil); return .success }
    on(commands.nextTrackCommand) { _ in send("next", nil); return .success }
    on(commands.changePlaybackPositionCommand) { event in
      guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
      send("seek", Int(event.positionTime * 1000))
      return .success
    }
    commands.nextTrackCommand.isEnabled = false
  }

  private func update(_ map: [String: Any]) {
    let playing = map["playing"] as? Bool ?? false
    let remote = map["remote"] as? Bool ?? false
    keepAwake(playing && !remote)
    guard active else { return }

    let title = map["title"] as? String ?? ""
    let episode = map["episode"] as? String
    let artworkUrl = map["artwork"] as? String
    if title != self.title || episode != self.episode || artworkUrl != self.artworkUrl {
      self.title = title
      self.episode = episode
      self.artworkUrl = artworkUrl
      artwork = nil
      if let artworkUrl { loadArtwork(artworkUrl) }
    }
    MPRemoteCommandCenter.shared().nextTrackCommand.isEnabled = map["canNext"] as? Bool ?? false

    let center = MPNowPlayingInfoCenter.default()
    var info: [String: Any] = [
      MPMediaItemPropertyTitle: title,
      MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.video.rawValue,
      MPMediaItemPropertyPlaybackDuration: Double(map["duration"] as? Int ?? 0) / 1000,
      MPNowPlayingInfoPropertyElapsedPlaybackTime: Double(map["position"] as? Int ?? 0) / 1000,
      MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
    ]
    if let episode { info[MPMediaItemPropertyArtist] = episode }
    if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
    center.nowPlayingInfo = info
    center.playbackState = playing ? .playing : .paused
  }

  private func loadArtwork(_ url: String) {
    guard url.hasPrefix("https://"), let link = URL(string: url) else { return }
    URLSession.shared.dataTask(with: link) { [weak self] data, _, _ in
      guard let data, let image = NSImage(data: data) else { return }
      DispatchQueue.main.async {
        guard let self, self.active, self.artworkUrl == url else { return }
        let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        self.artwork = artwork
        let center = MPNowPlayingInfoCenter.default()
        if var info = center.nowPlayingInfo {
          info[MPMediaItemPropertyArtwork] = artwork
          center.nowPlayingInfo = info
        }
      }
    }.resume()
  }

  /// Holds off display sleep and the screen saver while a video plays here.
  private func keepAwake(_ on: Bool) {
    if on == (assertion != nil) { return }
    if on {
      var id = IOPMAssertionID(0)
      let reason = "Playing video" as CFString
      if IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                     IOPMAssertionLevel(kIOPMAssertionLevelOn), reason, &id) == kIOReturnSuccess {
        assertion = id
      }
    } else if let id = assertion {
      IOPMAssertionRelease(id)
      assertion = nil
    }
  }

  private func leave() {
    keepAwake(false)
    guard active else { return }
    active = false
    for (command, target) in targets {
      command.removeTarget(target)
    }
    targets = []
    let center = MPNowPlayingInfoCenter.default()
    center.nowPlayingInfo = nil
    center.playbackState = .stopped
    title = nil
    episode = nil
    artworkUrl = nil
    artwork = nil
  }
}

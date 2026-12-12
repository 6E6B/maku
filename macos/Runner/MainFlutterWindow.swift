import Cocoa
import FlutterMacOS
import UserNotifications

class MainFlutterWindow: NSWindow, UNUserNotificationCenterDelegate {
  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                              withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    completionHandler([.banner, .list])
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let center = UNUserNotificationCenter.current()
    center.delegate = self
    FlutterMethodChannel(name: "maku/notifications", binaryMessenger: flutterViewController.engine.binaryMessenger)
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

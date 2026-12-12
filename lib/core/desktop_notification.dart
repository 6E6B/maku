import 'dart:io';
import 'dart:convert';

import 'package:dbus/dbus.dart';
import 'package:flutter/services.dart';

Future<bool> desktopNotification(String title, String body) async {
  DBusClient? bus;
  try {
    if (Platform.isWindows || Platform.isMacOS) {
      return await const MethodChannel('maku/notifications').invokeMethod<bool>('show', [title, body]) ?? false;
    }
    if (!Platform.isLinux) return false;
    bus = DBusClient.session();
    await bus.callMethod(
      destination: 'org.freedesktop.Notifications',
      path: DBusObjectPath('/org/freedesktop/Notifications'),
      interface: 'org.freedesktop.Notifications',
      name: 'Notify',
      values: [
        DBusString('Maku'),
        const DBusUint32(0),
        const DBusString(''),
        DBusString(title),
        DBusString(const HtmlEscape(HtmlEscapeMode.element).convert(body)),
        DBusArray.string([]),
        DBusDict.stringVariant({}),
        const DBusInt32(-1),
      ],
    );
    return true;
  } catch (_) {
    return false;
  } finally {
    await bus?.close();
  }
}

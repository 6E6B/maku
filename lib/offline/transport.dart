/// The part of offline downloads that moves bytes. The app uses
/// [BackgroundTransport] (lib/offline/background_transport.dart); tests pass
/// a fake.
library;

/// Where a transfer stands, as the transport sees it.
enum TransferState { enqueued, running, waiting, paused, complete, failed, notFound, canceled }

/// One status change or progress tick. Fields the transport didn't report
/// are null.
class TransferUpdate {
  const TransferUpdate(this.taskId, {this.state, this.progress, this.total, this.speed, this.httpCode, this.error});

  final String taskId;
  final TransferState? state;

  /// 0 to 1.
  final double? progress;

  /// Bytes, when the server said.
  final int? total;

  /// Bytes a second.
  final double? speed;

  /// The HTTP status of a failed request.
  final int? httpCode;
  final String? error;
}

/// A file to fetch into [OfflineTransport.directory].
class TransferRequest {
  const TransferRequest({required this.taskId, required this.url, required this.fileName, required this.displayName});

  final String taskId;
  final String url;
  final String fileName;

  /// What a system notification shows.
  final String displayName;
}

abstract interface class OfflineTransport {
  /// Starts listening. Updates that arrived while the app was closed come
  /// through [onUpdate] too. [onTap] runs when a download notification is tapped.
  Future<void> init(void Function(TransferUpdate update) onUpdate, {void Function()? onTap});

  /// The absolute folder downloads land in. Worked out on every launch,
  /// because iOS moves the app's container between launches.
  Future<String> directory();

  /// Transfers the transport still knows about, and where each stands.
  Future<Map<String, TransferState>> known();

  Future<bool> start(TransferRequest request);
  Future<bool> pause(String taskId);

  /// False when the transfer can't pick up where it stopped.
  Future<bool> resume(String taskId);
  Future<void> cancel(String taskId);

  /// Hold transfers until the device is on Wi-Fi. Phones only.
  Future<void> wifiOnly(bool on);

  /// Asks to show download notifications, where the system needs a yes.
  Future<void> askToNotify();

  Future<void> dispose();
}

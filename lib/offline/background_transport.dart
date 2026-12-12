import 'dart:async';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';

import 'transport.dart';

/// Downloads through background_downloader: URLSession on iOS and macOS,
/// WorkManager (and user-initiated jobs on Android 14+) on Android, and a
/// background isolate on Windows and Linux. On phones transfers carry on with
/// the app in the background, and the system shows their progress.
class BackgroundTransport implements OfflineTransport {
  static const group = 'maku-offline';
  static const folder = 'offline';

  final _downloader = FileDownloader();
  StreamSubscription<TaskUpdate>? _updates;
  final _tasks = <String, DownloadTask>{};

  static bool get _phone => Platform.isAndroid || Platform.isIOS;

  @override
  Future<void> init(void Function(TransferUpdate update) onUpdate, {void Function()? onTap}) async {
    _updates = _downloader.updates.listen((update) {
      if (update.task.group != group) return;
      if (update.task case final DownloadTask task) _tasks[task.taskId] = task;
      switch (update) {
        case TaskStatusUpdate(:final task, :final status, :final exception, :final responseStatusCode):
          final code = switch (exception) {
            TaskHttpException(:final httpResponseCode) when httpResponseCode > 0 => httpResponseCode,
            _ => responseStatusCode,
          };
          onUpdate(TransferUpdate(task.taskId, state: _state(status), httpCode: code, error: exception?.description));
        case TaskProgressUpdate(:final task, :final progress, :final expectedFileSize, :final networkSpeed):
          if (progress < 0) return;
          onUpdate(
            TransferUpdate(
              task.taskId,
              progress: progress,
              total: expectedFileSize > 0 ? expectedFileSize : null,
              speed: networkSpeed > 0 ? networkSpeed * 1000 * 1000 : null,
            ),
          );
      }
    });
    await _downloader.configure(
      globalConfig: [
        (Config.holdingQueue, (2, null, null)),
        // Fail early rather than fill the disk: keep 500 MB free.
        (Config.checkAvailableSpace, 500),
      ],
      androidConfig: [
        // Video files are far too big for the cache folder, which Android may clear.
        (Config.useCacheDir, Config.never),
        // Removes the 9-minute limit on Android before 14, and is the
        // fallback when Android 14+ won't start a user-initiated job.
        (Config.runInForeground, Config.always),
      ],
      iOSConfig: [(Config.excludeFromCloudBackup, Config.always)],
    );
    if (_phone) {
      _downloader.configureNotification(
        running: const TaskNotification('{displayName}', '{progress} · {networkSpeed} · {timeRemaining} left'),
        complete: const TaskNotification('Downloaded', '{displayName}'),
        error: const TaskNotification('Download failed', '{displayName}'),
        paused: const TaskNotification('Download paused', '{displayName}'),
        progressBar: true,
      );
      if (onTap != null) _downloader.registerCallbacks(group: group, taskNotificationTapCallback: (_, _) => onTap());
    }
    await _downloader.start(
      autoCleanDatabase: true,
      // The manager restarts lost transfers itself, with a fresh link.
      doRescheduleKilledTasks: false,
    );
  }

  static TransferState _state(TaskStatus status) => switch (status) {
    TaskStatus.enqueued => TransferState.enqueued,
    TaskStatus.running => TransferState.running,
    TaskStatus.waitingToRetry => TransferState.waiting,
    TaskStatus.paused => TransferState.paused,
    TaskStatus.complete => TransferState.complete,
    TaskStatus.failed => TransferState.failed,
    TaskStatus.notFound => TransferState.notFound,
    TaskStatus.canceled => TransferState.canceled,
  };

  @override
  Future<String> directory() async => '${await Task.baseDirectoryPath(BaseDirectory.applicationSupport)}${Platform.pathSeparator}$folder';

  @override
  Future<Map<String, TransferState>> known() async {
    final states = <String, TransferState>{};
    for (final record in await _downloader.database.allRecords(group: group)) {
      if (record.task case final DownloadTask task) _tasks[task.taskId] = task;
      states[record.taskId] = _state(record.status);
    }
    for (final task in await _downloader.allTasks(group: group, includeTasksWaitingToRetry: true)) {
      if (task is DownloadTask) _tasks[task.taskId] = task;
      states.putIfAbsent(task.taskId, () => TransferState.enqueued);
      if (states[task.taskId] case TransferState.complete || TransferState.failed || TransferState.canceled) {
        states[task.taskId] = TransferState.enqueued;
      }
    }
    return states;
  }

  @override
  Future<bool> start(TransferRequest request) async {
    await Directory(await directory()).create(recursive: true);
    final task = DownloadTask(
      taskId: request.taskId,
      url: request.url,
      filename: request.fileName,
      directory: folder,
      baseDirectory: BaseDirectory.applicationSupport,
      group: group,
      displayName: request.displayName,
      updates: Updates.statusAndProgress,
      retries: 3,
      allowPause: true,
      transferHints: {TransferHint.userInitiated, TransferHint.largeFile},
    );
    _tasks[task.taskId] = task;
    return _downloader.enqueue(task);
  }

  Future<DownloadTask?> _task(String taskId) async {
    if (_tasks[taskId] case final task?) return task;
    final task = await _downloader.taskForId(taskId) ?? (await _downloader.database.recordForId(taskId))?.task;
    return task is DownloadTask ? _tasks[taskId] = task : null;
  }

  @override
  Future<bool> pause(String taskId) async {
    final task = await _task(taskId);
    return task != null && await _downloader.pause(task);
  }

  @override
  Future<bool> resume(String taskId) async {
    final task = await _task(taskId);
    return task != null && await _downloader.resume(task);
  }

  @override
  Future<void> cancel(String taskId) async {
    await _downloader.cancelTaskWithId(taskId);
    await _downloader.database.deleteRecordWithId(taskId);
    _tasks.remove(taskId);
  }

  @override
  Future<void> wifiOnly(bool on) async {
    if (!_phone) return;
    await _downloader.requireWiFi(on ? RequireWiFi.forAllTasks : RequireWiFi.forNoTasks);
  }

  @override
  Future<void> askToNotify() async {
    if (!_phone) return;
    final permissions = _downloader.permissions;
    if (await permissions.status(PermissionType.notifications) != PermissionStatus.granted) {
      await permissions.request(PermissionType.notifications);
    }
  }

  @override
  Future<void> dispose() async => _updates?.cancel();
}

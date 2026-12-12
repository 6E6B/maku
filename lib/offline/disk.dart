import 'dart:io';

/// The size of the disk that holds [path] and how much of it is free.
typedef DiskSpace = ({int total, int free});

/// Asks the system how full the disk holding [path] is. Uses `df` on Linux,
/// macOS and Android, and PowerShell on Windows. Null when it can't tell (iOS,
/// a sandbox without `df`).
Future<DiskSpace?> diskSpace(String path) async {
  try {
    if (Platform.isIOS) return null;
    if (Platform.isWindows) {
      final r = await Process.run('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r'$d = (Get-Item -LiteralPath $args[0]).PSDrive; "$($d.Used) $($d.Free)"',
        path,
      ]).timeout(const Duration(seconds: 5));
      final parts = '${r.stdout}'.trim().split(RegExp(r'\s+'));
      if (r.exitCode != 0 || parts.length != 2) return null;
      final used = int.tryParse(parts[0]);
      final free = int.tryParse(parts[1]);
      if (used == null || free == null) return null;
      return (total: used + free, free: free);
    }
    final r = await Process.run('df', ['-k', path]).timeout(const Duration(seconds: 5));
    if (r.exitCode != 0) return null;
    return parseDf('${r.stdout}');
  } catch (_) {
    return null;
  }
}

/// Reads `df -k` output: "Filesystem 1K-blocks Used Available Use% Mounted on".
/// A long device name can push the numbers onto a second line, so this reads
/// the numbers after the header wherever they fall.
DiskSpace? parseDf(String out) {
  final lines = out.trim().split('\n');
  if (lines.length < 2) return null;
  final fields = lines.skip(1).join(' ').trim().split(RegExp(r'\s+'));
  final numbers = [for (final f in fields) ?int.tryParse(f)];
  if (numbers.length < 3) return null;
  final total = numbers[0] * 1024;
  final free = numbers[2] * 1024;
  if (total <= 0) return null;
  return (total: total, free: free);
}

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Empty state with an optional icon, explanation, and action.
class EmptyState extends StatelessWidget {
  const EmptyState({required this.title, this.body = '', this.action, this.icon, super.key});
  final String title;
  final String body;
  final Widget? action;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          children: [
            if (icon != null) ...[Icon(icon, size: 24, color: Palette.fgMuted), const SizedBox(height: 12)],
            Text(
              title,
              textAlign: TextAlign.center,
              style: ui(Fs.xl, weight: FontWeight.w600, height: 1.25),
            ),
            if (body.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                body,
                textAlign: TextAlign.center,
                style: ui(Fs.body, color: Palette.fgMuted, height: 1.5),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    ),
  );
}

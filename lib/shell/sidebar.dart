import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../ui/ui.dart';
import 'shell.dart';
import 'window.dart';
import '../l10n/l10n.dart';

class Wordmark extends StatelessWidget {
  const Wordmark({this.dim = false, super.key});
  final bool dim;

  @override
  Widget build(BuildContext context) => Text(
    'Maku',
    style: ui(Fs.lg, weight: FontWeight.w600, color: dim ? Palette.fgMuted : Palette.fg).copyWith(letterSpacing: -0.2),
  );
}

const kSidebarWidth = 232.0;

/// The desktop sidebar, shadcn style: the wordmark in the title-bar strip, Search,
/// labelled groups of muted rows, and Settings pinned to the bottom. Empty space
/// moves the window.
class Sidebar extends StatelessWidget {
  const Sidebar({
    required this.current,
    required this.onSelect,
    required this.onSearch,
    required this.onSettings,
    this.settingsActive = false,
    super.key,
  });
  final AppTab current;
  final ValueChanged<AppTab> onSelect;
  final VoidCallback onSearch;
  final VoidCallback onSettings;

  /// Settings is open, or Add-ons (which belongs to it) is showing.
  final bool settingsActive;

  @override
  Widget build(BuildContext context) => Container(
    width: kSidebarWidth,
    decoration: const BoxDecoration(
      color: Palette.sidebar,
      border: Border(right: BorderSide(color: Palette.line)),
    ),
    child: Stack(
      children: [
        const Positioned.fill(child: WindowDragArea()),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: kTopBarHeight + MediaQuery.paddingOf(context).top,
              child: ValueListenableBuilder<WindowState>(
                valueListenable: AppWindow.state,
                // On macOS the wordmark follows the traffic lights.
                builder: (context, win, _) => Padding(
                  padding: EdgeInsets.only(left: math.max(16, AppWindow.leading(win)), top: MediaQuery.paddingOf(context).top),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: IgnorePointer(child: Wordmark(dim: !win.active)),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  NavItem(icon: TaigaIcons.search, label: context.l10n.search, shortcut: 'Ctrl K', onTap: onSearch),
                  for (final (title, tabs) in [(context.l10n.browse, AppTab.primary)]) ...[
                    const SizedBox(height: 12),
                    _GroupLabel(title),
                    for (final tab in tabs) ...[
                      if (tab != tabs.first) const SizedBox(height: 2),
                      _item(context, tab, 'Ctrl ${AppTab.primary.indexOf(tab) + 1}'),
                    ],
                  ],
                ],
              ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: NavItem(
                icon: TaigaIcons.settings,
                label: context.l10n.settings,
                active: settingsActive,
                shortcut: 'Ctrl ,',
                onTap: onSettings,
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _item(BuildContext context, AppTab tab, String shortcut) =>
      NavItem(icon: tab.icon, label: tab.label(context.l10n), active: tab == current, shortcut: shortcut, onTap: () => onSelect(tab));
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    height: 28,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    alignment: Alignment.centerLeft,
    child: Text(
      text,
      style: ui(Fs.meta, weight: FontWeight.w500, color: Palette.fgFaint),
    ),
  );
}

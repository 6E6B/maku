import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/ui.dart';
import '../l10n/l10n.dart';

/// Which row search or a deep link landed on. Rows with that [id] flash once
/// per [token] and scroll into view.
class SettingsFlash extends InheritedWidget {
  const SettingsFlash({required this.id, required this.token, required super.child, super.key});
  final String? id;
  final int token;

  static int? tokenFor(BuildContext context, String? id) {
    if (id == null) return null;
    final scope = context.dependOnInheritedWidgetOfExactType<SettingsFlash>();
    return scope?.id == id ? scope!.token : null;
  }

  @override
  bool updateShouldNotify(SettingsFlash old) => old.id != id || old.token != token;
}

/// Rows share an inset with the heading so hover and focus can extend past
/// the text without shifting either column.
class FormGroup extends StatelessWidget {
  const FormGroup({required this.children, this.title, this.trailing, super.key});
  final String? title;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (title != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(FormRow.pad, 0, FormRow.pad, 6),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(title!, style: ui(Fs.lg, weight: FontWeight.w600, height: 1.3)),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      for (final (i, row) in children.indexed) ...[
        if (i > 0)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: FormRow.pad),
            child: SizedBox(height: 1, child: ColoredBox(color: Palette.line)),
          ),
        row,
      ],
    ],
  );
}

/// One line of a [FormGroup]: a label, optional leading art, and a control,
/// value or chevron on the right. With [onTap] the whole row is the button.
///
/// [stacked] puts the control under the label at full width (sliders, wide
/// segmented controls on phones).
class FormRow extends StatefulWidget {
  const FormRow({
    required this.label,
    this.id,
    this.leading,
    this.description,
    this.trailing,
    this.value,
    this.onTap,
    this.chevron = false,
    this.stacked = false,
    this.labelColor = Palette.fg,
    this.semanticLabel,
    this.body,
    super.key,
  });

  /// Custom content, still reachable by [id].
  const FormRow.custom({required Widget child, this.id, super.key})
    : body = child,
      label = '',
      leading = null,
      description = null,
      trailing = null,
      value = null,
      onTap = null,
      chevron = false,
      stacked = false,
      labelColor = Palette.fg,
      semanticLabel = null;

  /// Space for the hover fill and keyboard focus ring.
  static const pad = 8.0;

  /// Padding around a standard single-line control.
  static const padY = 10.0;
  static const control = Ctl.md;
  static const height = control + padY * 2;
  static const gap = 10.0;

  /// The narrowest a label gets beside a wide control.
  static const minLabel = 120.0;

  /// Matches an entry in the settings index, for search and deep links.
  final String? id;
  final String label;
  final Widget? leading;
  final String? description;
  final Widget? trailing;

  /// Muted text on the right, before [trailing] or the chevron.
  final String? value;
  final VoidCallback? onTap;
  final bool chevron;
  final bool stacked;
  final Color labelColor;
  final String? semanticLabel;
  final Widget? body;

  @override
  State<FormRow> createState() => _FormRowState();
}

class _FormRowState extends State<FormRow> {
  int? _seen;
  bool _lit = false;

  /// The flash is fading out, slowly.
  bool _fading = false;
  Timer? _fade;
  Timer? _faded;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final token = SettingsFlash.tokenFor(context, widget.id);
    if (token != null && token != _seen) {
      _seen = token;
      _lit = true;
      _fading = false;
      _fade?.cancel();
      _faded?.cancel();
      _fade = Timer(const Duration(milliseconds: 1400), () {
        if (!mounted) return;
        setState(() {
          _lit = false;
          _fading = true;
        });
        _faded = Timer(const Duration(milliseconds: 700), () {
          if (mounted) setState(() => _fading = false);
        });
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Scrollable.ensureVisible(context, alignment: 0.35, duration: context.motionSlow, curve: Motion.ease);
      });
    }
  }

  @override
  void dispose() {
    _fade?.cancel();
    _faded?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final label = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(w.label, style: ui(Fs.body, color: w.labelColor, height: 1.4)),
        if (w.description case final description?) ...[
          const SizedBox(height: 3),
          Text(description, style: ui(Fs.meta, color: Palette.fgMuted, height: 1.4)),
        ],
      ],
    );
    final value = w.value == null
        ? null
        : ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: Text(
              w.value!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ui(Fs.body, color: Palette.fgMuted, features: tabular),
            ),
          );
    final end = [
      ?value,
      if (value != null && (w.trailing != null || w.chevron)) const SizedBox(width: 8),
      // Flexible so a control that can narrow, such as [Segmented], is told the room it has.
      if (w.trailing case final trailing?) Flexible(child: trailing),
      if (w.chevron) ...[
        if (w.trailing != null) const SizedBox(width: 6),
        const Icon(TaigaIcons.chevronRight, size: 13, color: Palette.fgFaint),
      ],
    ];
    Widget body(Color? overlay) {
      final start = [
        if (w.leading != null) ...[w.leading!, const SizedBox(width: FormRow.gap)],
        Expanded(child: label),
      ];
      final row = w.body != null
          ? w.body!
          : w.stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ...start,
                    if (value != null) ...[const SizedBox(width: 12), Flexible(child: value)],
                  ],
                ),
                const SizedBox(height: 10),
                ?w.trailing,
              ],
            )
          : LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  ...start,
                  const SizedBox(width: 16),
                  // The label gives way: controls keep their natural width, up to
                  // what leaves the label [FormRow.minLabel].
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: (box.maxWidth - 16 - FormRow.minLabel).clamp(0, double.infinity)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: end),
                  ),
                ],
              ),
            );
      // Hover and press follow the pointer at once; only the search flash
      // lingers as it fades out.
      final d = context.reduceMotion ? Duration.zero : (_fading ? const Duration(milliseconds: 700) : Motion.fast);
      return AnimatedContainer(
        duration: d,
        curve: Motion.ease,
        constraints: const BoxConstraints(minHeight: FormRow.height),
        padding: const EdgeInsets.symmetric(horizontal: FormRow.pad, vertical: FormRow.padY),
        alignment: Alignment.centerLeft,
        decoration: Skin(color: _lit ? Palette.accentSoft : (overlay ?? const Color(0x00000000)), radius: Radii.md),
        child: row,
      );
    }

    if (w.onTap == null) return Semantics(container: true, child: body(null));
    return Pressable(
      onTap: w.onTap,
      semanticLabel: w.semanticLabel ?? w.label,
      focusRing: FocusRing.inside,
      stateBuilder: (context, s) => body(s.pressed ? Palette.active : (s.hovered ? Palette.hover : null)),
    );
  }
}

/// A switch row.
class FormToggle extends StatelessWidget {
  const FormToggle({required this.label, required this.value, required this.onChanged, this.id, this.accessory, super.key});
  final String? id;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// Shown before the switch, such as the shortcut that flips it.
  final Widget? accessory;

  @override
  Widget build(BuildContext context) => FormRow(
    id: id,
    label: label,
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (accessory != null) ...[accessory!, const SizedBox(width: 12)],
        Toggle(value: value, onChanged: onChanged, label: label),
      ],
    ),
  );
}

/// Secondary glyphs share a baseline and never look like separate buttons.
class FormIcon extends StatelessWidget {
  const FormIcon(this.icon, {super.key});
  final IconData icon;

  @override
  Widget build(BuildContext context) => Icon(icon, size: 18, color: Palette.fgMuted);
}

/// Apple's stepper: the value, then a joined − / + pair. Holding a half
/// repeats. [onReset] adds a way back to zero once the value moves.
class FormStepper extends StatelessWidget {
  const FormStepper({
    required this.value,
    required this.onChanged,
    required this.label,
    this.step = 50,
    this.min = -2000,
    this.max = 2000,
    this.format,
    super.key,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final String label;
  final int step;
  final int min;
  final int max;
  final String Function(int value)? format;

  void _nudge(int by) {
    final next = (value + by).clamp(min, max);
    if (next != value) onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final text = format?.call(value) ?? '$value';
    return Semantics(
      label: label,
      value: text,
      increasedValue: format?.call((value + step).clamp(min, max)),
      decreasedValue: format?.call((value - step).clamp(min, max)),
      onIncrease: () => _nudge(step),
      onDecrease: () => _nudge(-step),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedOpacity(
            opacity: value == 0 ? 0 : 1,
            duration: context.motion,
            child: IgnorePointer(
              ignoring: value == 0,
              child: IconBtn(TaigaIcons.undo2, hint: context.l10n.reset, size: Ctl.sm, iconSize: 13, onTap: () => onChanged(0)),
            ),
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 64),
            child: Text(
              text,
              textAlign: TextAlign.right,
              style: ui(Fs.body, color: value == 0 ? Palette.fgMuted : Palette.fg, features: tabular),
            ),
          ),
          const SizedBox(width: 10),
          ExcludeSemantics(
            child: Container(
              height: Ctl.md,
              decoration: const Skin(color: Palette.control, shadows: Shadows.control, radius: Radii.md),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _StepHalf(icon: TaigaIcons.minus, enabled: value > min, onStep: () => _nudge(-step), hint: context.l10n.less),
                  const SizedBox(width: 1, height: 14, child: ColoredBox(color: Palette.lineStrong)),
                  _StepHalf(icon: TaigaIcons.plus, enabled: value < max, onStep: () => _nudge(step), hint: context.l10n.more),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One half of [FormStepper]. Steps on press, then repeats while held.
class _StepHalf extends StatefulWidget {
  const _StepHalf({required this.icon, required this.enabled, required this.onStep, required this.hint});
  final IconData icon;
  final bool enabled;
  final VoidCallback onStep;
  final String hint;

  @override
  State<_StepHalf> createState() => _StepHalfState();
}

class _StepHalfState extends State<_StepHalf> {
  Timer? _repeat;
  bool _down = false;
  bool _hover = false;

  void _start() {
    if (!widget.enabled) return;
    setState(() => _down = true);
    widget.onStep();
    _repeat = Timer(const Duration(milliseconds: 420), () {
      _repeat = Timer.periodic(const Duration(milliseconds: 70), (_) => widget.onStep());
    });
  }

  void _stop() {
    _repeat?.cancel();
    _repeat = null;
    if (_down) setState(() => _down = false);
  }

  @override
  void didUpdateWidget(_StepHalf old) {
    super.didUpdateWidget(old);
    if (!widget.enabled) _stop();
  }

  @override
  void dispose() {
    _repeat?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: Listener(
      onPointerDown: (_) => _start(),
      onPointerUp: (_) => _stop(),
      onPointerCancel: (_) => _stop(),
      child: Focus(
        canRequestFocus: widget.enabled,
        onKeyEvent: (_, e) {
          if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
          if (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.space) {
            widget.onStep();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: AnimatedContainer(
          duration: context.motion,
          width: 30,
          height: Ctl.md,
          decoration: BoxDecoration(
            color: _down ? Palette.active : (_hover && widget.enabled ? Palette.hover : const Color(0x00000000)),
            borderRadius: BorderRadius.circular(Radii.md),
          ),
          child: Icon(widget.icon, size: 13, color: widget.enabled ? Palette.fg : Palette.fgFaint),
        ),
      ),
    ),
  );
}

/// What subtitles will look like in the player, drawn the way mpv lays them
/// out: 55px type on a 720-line frame times the size setting, a 3px outline
/// or an opaque box, and the bottom edge at [position]% of the height less
/// the 22px margin.
class SubtitlePreview extends StatelessWidget {
  const SubtitlePreview({required this.scale, required this.position, required this.box, this.backdrop, super.key});
  final double scale;
  final int position;
  final bool box;

  /// A still from the library to set the line on, when there is one.
  final String? backdrop;

  @override
  Widget build(BuildContext context) {
    final fallback = const ColoredBox(color: Color(0xFF0C0C0E));
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: const Skin(shadows: Shadows.media, radius: Radii.lg),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.lg),
          child: LayoutBuilder(
            builder: (context, c) {
              final h = c.maxHeight;
              final unit = h / 720;
              final bottom = h - h * position / 100 + 22 * unit;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (backdrop == null)
                    fallback
                  else
                    Image.network(
                      backdrop!,
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => fallback,
                      frameBuilder: (context, child, frame, sync) =>
                          sync ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: context.motionSlow, child: child),
                    ),
                  // Video is rarely as bright as key art.
                  const ColoredBox(color: Color(0x47000000)),
                  AnimatedPositioned(
                    duration: context.motionSlow,
                    curve: Motion.ease,
                    left: 24 * unit,
                    right: 24 * unit,
                    bottom: bottom,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: 55 * unit * scale),
                      duration: context.motionSlow,
                      curve: Motion.ease,
                      builder: (context, size, _) => _Caption(size: size, box: box, unit: unit * scale),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption({required this.size, required this.box, required this.unit});
  final double size;
  final bool box;
  final double unit;

  @override
  Widget build(BuildContext context) {
    TextStyle style(Color color) => ui(size, weight: FontWeight.w500, color: color, height: 1.18).copyWith(letterSpacing: 0);
    final lines = context.l10n.subtitlePreviewText;
    final fill = Text(lines, textAlign: TextAlign.center, style: style(const Color(0xFFFFFFFF)));
    if (box) {
      // mpv's opaque box hugs each line.
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final line in lines.split('\n'))
            Container(
              color: const Color(0xFF000000),
              padding: EdgeInsets.symmetric(horizontal: 3 * unit, vertical: 0.5 * unit),
              child: Text(line, textAlign: TextAlign.center, style: style(const Color(0xFFFFFFFF))),
            ),
        ],
      );
    }
    return Stack(
      alignment: Alignment.center,
      children: [
        Text(
          lines,
          textAlign: TextAlign.center,
          style: style(const Color(0xFF000000)).copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = (6 * unit).clamp(1.5, 12)
              ..strokeJoin = StrokeJoin.round
              ..color = const Color(0xFF000000),
            color: null,
          ),
        ),
        fill,
      ],
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'skin.dart';
import 'tokens.dart';

/// A point on a [ValueSlider]'s track. With a [label] it also gets a clickable
/// label under the track.
@immutable
class SliderMark {
  const SliderMark(this.value, [this.label]);
  final double value;
  final String? label;
}

/// A number in a range: volume, playback speed, subtitle size. (Named so it doesn't
/// clash with Material's Slider.)
///
/// Bonsai's behaviour: clicking the track glides the thumb there over 120ms;
/// dragging (past 3px) follows the pointer exactly. Hovering the track gives the
/// thumb a 4px accent halo; pressing grows it to 6px and scales the thumb to 1.15.
/// Arrows step, Shift+arrows and Page Up/Down jump a tenth of the range, Home/End go
/// to the ends. Double-click the thumb or value, or press Delete, to go back to
/// [resetValue].
class ValueSlider extends StatefulWidget {
  const ValueSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    this.step = 1,
    this.ticks = false,
    this.marks,
    this.resetValue,
    this.onChanged,
    this.onChangeEnd,
    this.format,
    this.enabled = true,
    this.showLabel = true,
    super.key,
  });

  /// Shown above the track and used as the accessible name.
  final String label;

  /// False drops the label and value line, for a slider whose row names it.
  final bool showLabel;
  final double value;
  final double min;
  final double max;
  final double step;

  /// A tick on every step (thinned to at most 25).
  final bool ticks;

  /// Ticks at these values; those with labels show them under the track.
  final List<SliderMark>? marks;
  final double? resetValue;

  /// While dragging.
  final ValueChanged<double>? onChanged;

  /// When the drag or key press ends. Persist here.
  final ValueChanged<double>? onChangeEnd;
  final String Function(double value)? format;
  final bool enabled;

  @override
  State<ValueSlider> createState() => _ValueSliderState();
}

class _ValueSliderState extends State<ValueSlider> {
  static const _slop = 3.0;
  static const _inset = 6.0; // the track's side margin: half the thumb

  final _focus = FocusNode();
  double? _live; // value while the pointer is down
  double? _pressAt;
  bool _dragging = false;
  bool _hover = false;
  bool _keyboard = false;
  double _width = 1;

  double get _value => (_live ?? widget.value).clamp(widget.min, widget.max);
  double _frac(double v) => widget.max > widget.min ? (v - widget.min) / (widget.max - widget.min) : 0;

  double _snap(double v) {
    final steps = ((v - widget.min) / widget.step).round();
    return (widget.min + steps * widget.step).clamp(widget.min, widget.max);
  }

  String _text(double v) => widget.format?.call(v) ?? (widget.step % 1 == 0 ? v.round().toString() : v.toStringAsFixed(1));

  void _setLive(double v) {
    if (v == _value) return;
    setState(() => _live = v);
    widget.onChanged?.call(v);
  }

  /// A one-shot change (key, mark label, reset): change and commit together.
  void _set(double v) {
    v = _snap(v);
    if (!widget.enabled || v == widget.value) return;
    widget.onChanged?.call(v);
    widget.onChangeEnd?.call(v);
  }

  double _fromX(double x) => _snap(widget.min + ((x - _inset) / (_width - 2 * _inset)).clamp(0.0, 1.0) * (widget.max - widget.min));

  void _down(PointerDownEvent e) {
    if (!widget.enabled) return;
    _focus.requestFocus();
    setState(() {
      _keyboard = false;
      _pressAt = e.localPosition.dx;
    });
    _setLive(_fromX(e.localPosition.dx));
  }

  void _move(PointerMoveEvent e) {
    final at = _pressAt;
    if (at == null) return;
    if (!_dragging && (e.localPosition.dx - at).abs() > _slop) setState(() => _dragging = true);
    _setLive(_fromX(e.localPosition.dx));
  }

  void _up([PointerEvent? _]) {
    if (_pressAt == null) return;
    final v = _live;
    setState(() {
      _pressAt = null;
      _dragging = false;
      _live = null;
    });
    if (v != null && v != widget.value) widget.onChangeEnd?.call(v);
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || !widget.enabled) return KeyEventResult.ignored;
    final big = math.max(widget.step, (widget.max - widget.min) / 10);
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final k = e.logicalKey;
    double? to;
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.arrowUp) to = widget.value + (shift ? big : widget.step);
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowDown) to = widget.value - (shift ? big : widget.step);
    if (k == LogicalKeyboardKey.pageUp) to = widget.value + big;
    if (k == LogicalKeyboardKey.pageDown) to = widget.value - big;
    if (k == LogicalKeyboardKey.home) to = widget.min;
    if (k == LogicalKeyboardKey.end) to = widget.max;
    if ((k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) && widget.resetValue != null) to = widget.resetValue;
    if (to == null) return KeyEventResult.ignored;
    if (!_keyboard) setState(() => _keyboard = true);
    _set(to);
    return KeyEventResult.handled;
  }

  void _reset() {
    if (widget.resetValue != null) _set(widget.resetValue!);
  }

  List<SliderMark> get _marks {
    final out = <SliderMark>[];
    if (widget.marks != null) {
      final seen = <double>{};
      for (final m in widget.marks!) {
        if (m.value >= widget.min && m.value <= widget.max && seen.add(m.value)) out.add(m);
      }
      out.sort((a, b) => a.value.compareTo(b.value));
    } else if (widget.ticks && widget.step > 0) {
      final steps = ((widget.max - widget.min) / widget.step + 1e-9).floor();
      final stride = (steps / 24).ceil().clamp(1, steps == 0 ? 1 : steps);
      for (var i = 0; i <= steps; i += stride) {
        out.add(SliderMark(widget.min + i * widget.step));
      }
    }
    return out;
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _value;
    final f = _frac(v);
    final marks = _marks;
    final labeled = marks.where((m) => m.label != null).toList();
    // Glide unless the pointer is dragging.
    final glide = _dragging ? Duration.zero : context.motion;
    final pressed = widget.enabled && _pressAt != null;
    final halo = !widget.enabled ? 0.0 : (pressed ? 6.0 : (_hover ? 4.0 : 0.0));

    final track = LayoutBuilder(
      builder: (context, c) {
        _width = c.maxWidth;
        final span = c.maxWidth - 2 * _inset;
        return MouseRegion(
          cursor: !widget.enabled ? SystemMouseCursors.basic : (_dragging ? SystemMouseCursors.grabbing : SystemMouseCursors.click),
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: GestureDetector(
              onDoubleTap: widget.resetValue == null ? null : _reset,
              child: SizedBox(
                height: 20,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Track: 4px well.
                    Positioned(
                      left: _inset,
                      right: _inset,
                      top: 8,
                      height: 4,
                      child: const DecoratedBox(
                        decoration: Skin(color: Palette.control, shadows: Shadows.well, radius: 2),
                      ),
                    ),
                    AnimatedPositioned(
                      duration: glide,
                      curve: Motion.ease,
                      left: _inset,
                      top: 8,
                      height: 4,
                      width: span * f,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(color: Palette.accent, borderRadius: BorderRadius.all(Radius.circular(2))),
                      ),
                    ),
                    for (final m in marks)
                      Positioned(
                        left: _inset + span * _frac(m.value) - 1,
                        top: 9,
                        child: AnimatedContainer(
                          duration: context.motion,
                          curve: Motion.ease,
                          width: 2,
                          height: 2,
                          decoration: BoxDecoration(
                            color: m.value <= v ? Palette.onAccent.withValues(alpha: 0.6) : Palette.fgFaint,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    AnimatedPositioned(
                      duration: glide,
                      curve: Motion.ease,
                      left: span * f,
                      top: 4,
                      child: AnimatedScale(
                        duration: context.motion,
                        curve: Motion.ease,
                        scale: pressed ? 1.15 : 1,
                        child: AnimatedContainer(
                          duration: context.motion,
                          curve: Motion.ease,
                          width: 12,
                          height: 12,
                          decoration: Skin(
                            color: Palette.knob,
                            sheen: Sheens.knob,
                            shadows: [
                              ...Shadows.knobEdged,
                              Sh(spread: halo, color: Palette.accentSoft),
                            ],
                            circle: true,
                            outline: _keyboard && _focus.hasFocus ? Palette.focus : null,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    final body = Focus(
      focusNode: _focus,
      canRequestFocus: widget.enabled,
      onKeyEvent: _key,
      onFocusChange: (_) => setState(() {}),
      child: Semantics(
        slider: true,
        label: widget.label,
        value: _text(v),
        increasedValue: _text(_snap(v + widget.step)),
        decreasedValue: _text(_snap(v - widget.step)),
        onIncrease: () => _set(v + widget.step),
        onDecrease: () => _set(v - widget.step),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showLabel)
              Row(
                children: [
                  Expanded(child: Text(widget.label, style: ui(Fs.meta))),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onDoubleTap: widget.resetValue == null ? null : _reset,
                    child: Text(
                      _text(v),
                      style: ui(Fs.meta, color: Palette.fgMuted, features: tabular),
                    ),
                  ),
                ],
              ),
            // 6px gap less the hit band's 8px overhang plus the track's 4px margin.
            if (widget.showLabel) const SizedBox(height: 2),
            track,
            if (labeled.isNotEmpty) ...[
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _inset),
                child: SizedBox(
                  height: 15,
                  child: Stack(
                    children: [
                      for (final m in labeled)
                        Align(
                          alignment: FractionalOffset(_frac(m.value), 0),
                          child: _MarkLabel(mark: m, active: m.value == v, enabled: widget.enabled, onTap: () => _set(m.value)),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return widget.enabled ? body : Opacity(opacity: 0.5, child: body);
  }
}

class _MarkLabel extends StatefulWidget {
  const _MarkLabel({required this.mark, required this.active, required this.enabled, required this.onTap});
  final SliderMark mark;
  final bool active;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_MarkLabel> createState() => _MarkLabelState();
}

class _MarkLabelState extends State<_MarkLabel> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: GestureDetector(
      onTapDown: widget.enabled ? (_) => widget.onTap() : null,
      child: AnimatedDefaultTextStyle(
        duration: context.motion,
        curve: Motion.ease,
        style: ui(Fs.small, color: widget.active || (_hover && widget.enabled) ? Palette.fg : Palette.fgFaint, features: tabular),
        child: Text(widget.mark.label!),
      ),
    ),
  );
}

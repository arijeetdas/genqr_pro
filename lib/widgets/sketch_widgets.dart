import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_brand.dart';
import '../engine/image_sampler.dart';
import '../engine/platform/url_opener.dart';
import '../models/qr_design_config.dart';
import '../theme/sketch_theme.dart';

// ===========================================================================
// Paper & containers
// ===========================================================================

/// Full-bleed procedural drafting paper behind [child].
class SketchPaperBackground extends StatelessWidget {
  const SketchPaperBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: SketchPaperPainter(),
              isComplex: true,
              willChange: false,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Ink-bordered box with a zero-blur offset shadow.
BoxDecoration sketchBox({
  Color color = SketchColors.card,
  Offset shadow = SketchMetrics.shadow,
  double border = SketchMetrics.border,
  Color borderColor = SketchColors.ink,
  double radius = SketchMetrics.radius,
}) {
  return BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: borderColor, width: border),
    boxShadow: shadow == Offset.zero
        ? null
        : [BoxShadow(color: borderColor, offset: shadow, blurRadius: 0, spreadRadius: 0)],
  );
}

class _DoubleRulePainter extends CustomPainter {
  const _DoubleRulePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x2E1E1E1E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = SketchMetrics.thinRule;
    final r = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(4.5),
      const Radius.circular(2),
    );
    canvas.drawRRect(r, p);
    // Drafting corner ticks.
    final t = Paint()
      ..color = const Color(0x661E1E1E)
      ..strokeWidth = 1.1;
    const k = 7.0;
    canvas.drawLine(const Offset(4.5, 4.5), const Offset(4.5 + k, 4.5), t);
    canvas.drawLine(const Offset(4.5, 4.5), const Offset(4.5, 4.5 + k), t);
    final br = Offset(size.width - 4.5, size.height - 4.5);
    canvas.drawLine(br, br - const Offset(k, 0), t);
    canvas.drawLine(br, br - const Offset(0, k), t);
  }

  @override
  bool shouldRepaint(_DoubleRulePainter oldDelegate) => false;
}

/// A sketch card: ink border, hard offset shadow and a faint double rule.
class SketchCard extends StatelessWidget {
  const SketchCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = SketchColors.card,
    this.title,
    this.trailing,
    this.doubleRule = true,
    this.shadow = SketchMetrics.shadow,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final String? title;
  final Widget? trailing;
  final bool doubleRule;
  final Offset shadow;

  @override
  Widget build(BuildContext context) {
    Widget content = child;
    if (title != null) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: SketchSectionLabel(title!)),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      );
    }
    return Container(
      margin: EdgeInsets.only(right: shadow.dx, bottom: shadow.dy),
      decoration: sketchBox(color: color, shadow: shadow),
      child: CustomPaint(
        foregroundPainter: doubleRule ? const _DoubleRulePainter() : null,
        child: Padding(padding: padding, child: content),
      ),
    );
  }
}

/// Section heading with a highlighter-pen swipe behind it.
class SketchSectionLabel extends StatelessWidget {
  const SketchSectionLabel(this.text, {super.key, this.highlight = SketchColors.yellow});

  final String text;
  final Color highlight;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleSmall!.copyWith(fontSize: 13);
    return Align(
      alignment: Alignment.centerLeft,
      child: CustomPaint(
        painter: _HighlighterPainter(highlight),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          child: Text(text.toUpperCase(), style: style),
        ),
      ),
    );
  }
}

class _HighlighterPainter extends CustomPainter {
  const _HighlighterPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height * 0.52)
      ..lineTo(size.width, size.height * 0.42)
      ..lineTo(size.width - 2, size.height * 0.98)
      ..lineTo(2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.85));
  }

  @override
  bool shouldRepaint(_HighlighterPainter old) => old.color != color;
}

// ===========================================================================
// Buttons
// ===========================================================================

/// Pressable ink button: sinks into its shadow when pressed.
class SketchButton extends StatefulWidget {
  const SketchButton({
    super.key,
    required this.label,
    this.icon,
    this.leading,
    this.onPressed,
    this.color = SketchColors.yellow,
    this.foregroundColor,
    this.expand = false,
    this.compact = false,
    this.busy = false,
    this.tooltip,
  });

  final String label;
  final IconData? icon;
  final Widget? leading;
  final VoidCallback? onPressed;
  final Color color;
  final Color? foregroundColor;
  final bool expand;
  final bool compact;
  final bool busy;
  final String? tooltip;

  @override
  State<SketchButton> createState() => _SketchButtonState();
}

class _SketchButtonState extends State<SketchButton> {
  bool _down = false;

  bool get _enabled => widget.onPressed != null && !widget.busy;

  @override
  Widget build(BuildContext context) {
    final shadow = _down || !_enabled ? Offset.zero : const Offset(3, 3);
    final shift = _down ? const Offset(3, 3) : Offset.zero;
    final fg = _enabled ? (widget.foregroundColor ?? SketchColors.ink) : SketchColors.inkSoft;
    final textStyle = Theme.of(context).textTheme.labelLarge!.copyWith(
      fontSize: widget.compact ? 12.5 : 14,
      color: fg,
    );
    final hasLead = widget.busy || widget.leading != null || widget.icon != null;
    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.busy)
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        else if (widget.leading != null)
          widget.leading!
        else if (widget.icon != null)
          Icon(widget.icon, size: widget.compact ? 16 : 18, color: fg),
        if (hasLead && widget.label.isNotEmpty)
          const SizedBox(width: 8),
        if (widget.label.isNotEmpty)
          Flexible(child: Text(widget.label, style: textStyle, overflow: TextOverflow.ellipsis)),
      ],
    );

    Widget button = Semantics(
      button: true,
      enabled: _enabled,
      label: widget.label.isEmpty ? widget.tooltip : widget.label,
      child: MouseRegion(
        cursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _enabled ? (_) => setState(() => _down = true) : null,
          onTapCancel: _enabled ? () => setState(() => _down = false) : null,
          onTapUp: _enabled ? (_) => setState(() => _down = false) : null,
          onTap: _enabled ? widget.onPressed : null,
          child: Padding(
            padding: const EdgeInsets.only(right: 3, bottom: 3),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 70),
              transform: Matrix4.translationValues(shift.dx, shift.dy, 0),
              padding: EdgeInsets.symmetric(
                horizontal: widget.compact ? 10 : 16,
                vertical: widget.compact ? 7 : 11,
              ),
              decoration: sketchBox(
                color: _enabled ? widget.color : SketchColors.paperDeep,
                shadow: shadow,
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
    if (widget.tooltip != null) button = Tooltip(message: widget.tooltip!, child: button);
    return button;
  }
}

// ===========================================================================
// Pro badges
// ===========================================================================

/// Hand-drawn padlock badge.
class SketchPadlockBadge extends StatelessWidget {
  const SketchPadlockBadge({super.key, this.size = 16});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${AppBrand.proName} feature (locked)',
      child: CustomPaint(size: Size(size, size * 1.15), painter: const _PadlockPainter()),
    );
  }
}

class _PadlockPainter extends CustomPainter {
  const _PadlockPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final ink = Paint()
      ..color = SketchColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, w * 0.1)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // Shackle (slightly uneven like a pen stroke).
    final shackle = Path()
      ..moveTo(w * 0.26, h * 0.48)
      ..lineTo(w * 0.27, h * 0.30)
      ..cubicTo(w * 0.28, h * 0.02, w * 0.74, h * 0.0, w * 0.73, h * 0.30)
      ..lineTo(w * 0.74, h * 0.46);
    canvas.drawPath(shackle, ink);
    // Body: coral fill, double ink outline offset for a hand-inked look.
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.08, h * 0.44, w * 0.84, h * 0.52),
      Radius.circular(w * 0.12),
    );
    canvas.drawRRect(body, Paint()..color = SketchColors.coral);
    canvas.drawRRect(body, ink);
    canvas.drawRRect(
      body.shift(Offset(w * 0.05, -h * 0.03)),
      Paint()
        ..color = SketchColors.ink.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, w * 0.05),
    );
    // Keyhole.
    final c = Offset(w * 0.5, h * 0.66);
    canvas.drawCircle(c, w * 0.08, Paint()..color = SketchColors.ink);
    canvas.drawLine(c, c + Offset(0, h * 0.14), ink..strokeWidth = math.max(1.0, w * 0.08));
  }

  @override
  bool shouldRepaint(_PadlockPainter oldDelegate) => false;
}

/// A rotated rubber-stamp "PRO" mark.
class ProStamp extends StatelessWidget {
  const ProStamp({super.key, this.label = 'PRO', this.color = SketchColors.coral});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -0.08,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          border: Border.all(color: color, width: 2),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(
          label,
          style: SketchFonts.monoStyle.copyWith(
            color: color,
            fontWeight: FontWeight.w900,
            fontSize: 11,
            letterSpacing: 1.5,
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// Inputs
// ===========================================================================

/// Ruler-style slider with an ink thumb.
class SketchSlider extends StatelessWidget {
  const SketchSlider({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.format,
    this.locked = false,
    this.onLockedTap,
    this.trackColors,
    this.enabled = true,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double> onChanged;
  final String Function(double v)? format;
  final bool locked;
  final VoidCallback? onLockedTap;
  final List<Color>? trackColors;
  final bool enabled;

  static const double _pad = 11;

  double _snap(double v) {
    v = v.clamp(min, max);
    final d = divisions;
    if (d == null || d <= 0) return v;
    final step = (max - min) / d;
    return min + ((v - min) / step).round() * step;
  }

  void _handle(Offset local, double width) {
    final t = ((local.dx - _pad) / (width - _pad * 2)).clamp(0.0, 1.0);
    final v = _snap(min + t * (max - min));
    if (v != value) onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final active = enabled && !locked;
    final text = format?.call(value) ?? value.toStringAsFixed(2);
    final step = (max - min) / (divisions ?? 20);
    final labelStyle = Theme.of(context).textTheme.labelMedium!.copyWith(
      color: active ? SketchColors.ink : SketchColors.inkSoft,
    );

    final track = LayoutBuilder(
      builder: (context, c) {
        final width = c.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: active ? (d) => _handle(d.localPosition, width) : null,
          onHorizontalDragStart: active ? (d) => _handle(d.localPosition, width) : null,
          onHorizontalDragUpdate: active ? (d) => _handle(d.localPosition, width) : null,
          onTap: locked ? onLockedTap : null,
          child: SizedBox(
            height: 36,
            width: width,
            child: CustomPaint(
              painter: _SliderPainter(
                t: max == min ? 0 : ((value - min) / (max - min)).clamp(0.0, 1.0),
                enabled: active,
                trackColors: trackColors,
              ),
            ),
          ),
        );
      },
    );

    return Semantics(
      slider: true,
      label: label,
      value: text,
      enabled: active,
      increasedValue: format?.call(_snap(value + step)),
      decreasedValue: format?.call(_snap(value - step)),
      onIncrease: active ? () => onChanged(_snap(value + step)) : null,
      onDecrease: active ? () => onChanged(_snap(value - step)) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(label, style: labelStyle)),
                if (locked) ...[
                  const SketchPadlockBadge(size: 13),
                  const SizedBox(width: 6),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: active ? Colors.white : SketchColors.paperDeep,
                    border: Border.all(color: SketchColors.ink, width: 1),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(text, style: SketchFonts.monoStyle.copyWith(fontSize: 11.5)),
                ),
              ],
            ),
            track,
          ],
        ),
      ),
    );
  }
}

class _SliderPainter extends CustomPainter {
  const _SliderPainter({required this.t, required this.enabled, this.trackColors});

  final double t;
  final bool enabled;
  final List<Color>? trackColors;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = SketchSlider._pad;
    final cy = size.height * 0.42;
    final track = Rect.fromLTRB(pad, cy - 5, size.width - pad, cy + 5);
    final rr = RRect.fromRectAndRadius(track, const Radius.circular(2));
    final ink = Paint()
      ..color = enabled ? SketchColors.ink : SketchColors.inkSoft
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final colors = trackColors;
    if (colors != null && colors.length > 1) {
      canvas.drawRRect(
        rr,
        Paint()..shader = LinearGradient(colors: colors).createShader(track),
      );
    } else {
      canvas.drawRRect(rr, Paint()..color = Colors.white);
      final filled = Rect.fromLTRB(track.left, track.top, track.left + track.width * t, track.bottom);
      canvas.drawRect(
        filled,
        Paint()..color = enabled ? SketchColors.yellow : SketchColors.paperDeep,
      );
    }
    canvas.drawRRect(rr, ink);

    // Ruler ticks.
    final tick = Paint()
      ..color = SketchColors.ink.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    for (var i = 0; i <= 10; i++) {
      final x = track.left + track.width * i / 10;
      final len = i % 5 == 0 ? 7.0 : 4.0;
      canvas.drawLine(Offset(x, track.bottom + 3), Offset(x, track.bottom + 3 + len), tick);
    }

    // Thumb with hard shadow.
    final x = track.left + track.width * t;
    final thumb = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(x, cy), width: 16, height: 24),
      const Radius.circular(3),
    );
    if (enabled) canvas.drawRRect(thumb.shift(const Offset(2, 2)), Paint()..color = SketchColors.ink);
    canvas.drawRRect(thumb, Paint()..color = enabled ? Colors.white : SketchColors.paperDeep);
    canvas.drawRRect(thumb, ink..strokeWidth = 1.75);
    final grip = Paint()
      ..color = SketchColors.ink
      ..strokeWidth = 1.2;
    for (final dx in [-3.0, 0.0, 3.0]) {
      canvas.drawLine(Offset(x + dx, cy - 5), Offset(x + dx, cy + 5), grip);
    }
  }

  @override
  bool shouldRepaint(_SliderPainter old) =>
      old.t != t || old.enabled != enabled || old.trackColors != trackColors;
}

/// Labelled switch drawn as an inked box with a sliding square knob.
class SketchToggle extends StatelessWidget {
  const SketchToggle({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.locked = false,
    this.onLockedTap,
  });

  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool locked;
  final VoidCallback? onLockedTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final on = value && !locked;
    return Semantics(
      toggled: on,
      label: label,
      enabled: !locked,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: locked ? onLockedTap : () => onChanged(!value),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: theme.labelMedium!.copyWith(
                          color: locked ? SketchColors.inkSoft : SketchColors.ink,
                        ),
                      ),
                      if (subtitle != null)
                        Text(subtitle!, style: theme.bodySmall!.copyWith(color: SketchColors.inkSoft)),
                    ],
                  ),
                ),
                if (locked) ...[const SketchPadlockBadge(size: 14), const SizedBox(width: 8)],
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 46,
                  height: 26,
                  padding: const EdgeInsets.all(3),
                  decoration: sketchBox(
                    color: on ? SketchColors.cyan : Colors.white,
                    shadow: const Offset(2, 2),
                    radius: 3,
                  ),
                  child: AnimatedAlign(
                    duration: const Duration(milliseconds: 140),
                    curve: Curves.easeOutBack,
                    alignment: on ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      width: 17,
                      height: 17,
                      decoration: BoxDecoration(
                        color: on ? SketchColors.ink : SketchColors.paperDeep,
                        border: Border.all(color: SketchColors.ink, width: 1.5),
                        borderRadius: BorderRadius.circular(2),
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
  }
}

/// Wrap of selectable sketch chips; locked options show a padlock and call
/// [onLockedTap] instead of selecting.
class SketchChoiceChips<T> extends StatelessWidget {
  const SketchChoiceChips({
    super.key,
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
    this.isLocked,
    this.onLockedTap,
    this.onLockedOption,
    this.enabled = true,
    this.leadingOf,
  });

  final List<T> options;
  final T? selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onSelected;
  final bool Function(T)? isLocked;
  final VoidCallback? onLockedTap;
  final ValueChanged<T>? onLockedOption;
  final bool enabled;
  final Widget? Function(T)? leadingOf;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          _SketchChip(
            label: labelOf(o),
            selected: o == selected,
            locked: isLocked?.call(o) ?? false,
            enabled: enabled,
            leading: leadingOf?.call(o),
            onTap: () {
              if (isLocked?.call(o) ?? false) {
                if (onLockedOption != null) {
                  onLockedOption!(o);
                } else {
                  onLockedTap?.call();
                }
              } else if (enabled) {
                onSelected(o);
              }
            },
          ),
      ],
    );
  }
}

class _SketchChip extends StatelessWidget {
  const _SketchChip({
    required this.label,
    required this.selected,
    required this.locked,
    required this.enabled,
    required this.onTap,
    this.leading,
  });

  final String label;
  final bool selected;
  final bool locked;
  final bool enabled;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium!.copyWith(
      color: locked || !enabled ? SketchColors.inkSoft : SketchColors.ink,
      fontSize: 12.5,
    );
    return Semantics(
      button: true,
      selected: selected,
      label: locked ? '$label (${AppBrand.proName})' : label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.only(right: 2, bottom: 2),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: sketchBox(
                color: selected
                    ? SketchColors.yellow
                    : (locked ? SketchColors.paperDeep : Colors.white),
                shadow: selected ? const Offset(2, 2) : Offset.zero,
                border: selected ? 2 : 1.4,
                borderColor: locked ? SketchColors.inkSoft : SketchColors.ink,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 6)],
                  Text(label, style: style),
                  if (locked) ...[const SizedBox(width: 6), const SketchPadlockBadge(size: 12)],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sketch-styled text field.
class SketchTextField extends StatelessWidget {
  const SketchTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.onChanged,
    this.keyboardType,
    this.maxLines = 1,
    this.obscure = false,
    this.icon,
    this.textInputAction,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool obscure;
  final IconData? icon;
  final TextInputAction? textInputAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, right: 3),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(SketchMetrics.radius),
          boxShadow: const [BoxShadow(color: SketchColors.ink, offset: Offset(3, 3))],
        ),
        child: TextField(
          controller: controller,
          onChanged: onChanged,
          keyboardType: keyboardType,
          maxLines: obscure ? 1 : maxLines,
          minLines: 1,
          obscureText: obscure,
          textInputAction: textInputAction,
          style: const TextStyle(color: SketchColors.ink, fontSize: 15),
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            prefixIcon: icon == null ? null : Icon(icon, size: 18, color: SketchColors.ink),
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// Colours
// ===========================================================================

const List<Color> kSketchPalette = [
  Color(0xFF1E1E1E),
  Color(0xFF14365A),
  Color(0xFF0B6E4F),
  Color(0xFF6E1A36),
  Color(0xFFB0302A),
  Color(0xFF5B2A86),
  Color(0xFF8A5A00),
  Color(0xFF4ECDC4),
  Color(0xFFFF6B6B),
  Color(0xFFFFE66D),
  Color(0xFFFAF7F0),
  Color(0xFFFFFFFF),
];

String colorToHex(Color c) =>
    (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

Color? colorFromHex(String input) {
  final h = input.replaceAll('#', '').trim();
  if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(h)) return null;
  return Color(0xFF000000 | int.parse(h, radix: 16));
}

/// Row of preset swatches plus a "custom" swatch opening an HSV picker.
class SketchColorSwatches extends StatelessWidget {
  const SketchColorSwatches({
    super.key,
    required this.value,
    required this.onChanged,
    this.palette = kSketchPalette,
    this.size = 30,
  });

  final Color value;
  final ValueChanged<Color> onChanged;
  final List<Color> palette;
  final double size;

  @override
  Widget build(BuildContext context) {
    final isCustom = !palette.any((c) => c.toARGB32() == value.toARGB32());
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final c in palette)
          _Swatch(
            color: c,
            size: size,
            selected: c.toARGB32() == value.toARGB32(),
            onTap: () => onChanged(c),
          ),
        _Swatch(
          color: isCustom ? value : Colors.white,
          size: size,
          selected: isCustom,
          custom: true,
          onTap: () async {
            final picked = await showSketchColorPicker(context, value);
            if (picked != null) onChanged(picked);
          },
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.size,
    required this.selected,
    required this.onTap,
    this.custom = false,
  });

  final Color color;
  final double size;
  final bool selected;
  final bool custom;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final lum = color.computeLuminance();
    return Semantics(
      button: true,
      selected: selected,
      label: custom ? 'Custom colour' : '#${colorToHex(color)}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: size,
            height: size,
            decoration: sketchBox(
              color: color,
              radius: 3,
              border: selected ? 2.5 : 1.4,
              shadow: selected ? const Offset(2, 2) : Offset.zero,
            ),
            child: custom && !selected
                ? CustomPaint(painter: _RainbowPainter())
                : selected
                    ? Icon(Icons.check, size: size * 0.55, color: lum > 0.5 ? SketchColors.ink : Colors.white)
                    : null,
          ),
        ),
      ),
    );
  }
}

class _RainbowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
      r.deflate(3),
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0xFFFF6B6B),
            Color(0xFFFFE66D),
            Color(0xFF4ECDC4),
            Color(0xFF5B2A86),
            Color(0xFFFF6B6B),
          ],
        ).createShader(r),
    );
    final p = Paint()
      ..color = SketchColors.ink
      ..strokeWidth = 2;
    final c = r.center;
    canvas.drawLine(c - const Offset(5, 0), c + const Offset(5, 0), p);
    canvas.drawLine(c - const Offset(0, 5), c + const Offset(0, 5), p);
  }

  @override
  bool shouldRepaint(_RainbowPainter oldDelegate) => false;
}

/// Opens a sketch-card HSV colour picker with hex entry.
Future<Color?> showSketchColorPicker(BuildContext context, Color initial) {
  return showSketchDialog<Color>(
    context,
    (context) => _ColorPickerCard(initial: initial),
  );
}

class _ColorPickerCard extends StatefulWidget {
  const _ColorPickerCard({required this.initial});
  final Color initial;

  @override
  State<_ColorPickerCard> createState() => _ColorPickerCardState();
}

class _ColorPickerCardState extends State<_ColorPickerCard> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);
  late final TextEditingController _hex = TextEditingController(text: colorToHex(widget.initial));

  void _set(HSVColor v) {
    setState(() => _hsv = v);
    _hex.text = colorToHex(v.toColor());
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = _hsv.toColor();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: SketchSectionLabel('Mix a colour')),
            Container(width: 44, height: 30, decoration: sketchBox(color: color, radius: 3)),
          ],
        ),
        const SizedBox(height: 12),
        SketchSlider(
          label: 'Hue',
          value: _hsv.hue,
          max: 360,
          format: (v) => '${v.round()}°',
          trackColors: [
            for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor(),
          ],
          onChanged: (v) => _set(_hsv.withHue(v)),
        ),
        SketchSlider(
          label: 'Saturation',
          value: _hsv.saturation,
          format: (v) => '${(v * 100).round()}%',
          trackColors: [_hsv.withSaturation(0).toColor(), _hsv.withSaturation(1).toColor()],
          onChanged: (v) => _set(_hsv.withSaturation(v)),
        ),
        SketchSlider(
          label: 'Value',
          value: _hsv.value,
          format: (v) => '${(v * 100).round()}%',
          trackColors: [Colors.black, _hsv.withValue(1).toColor()],
          onChanged: (v) => _set(_hsv.withValue(v)),
        ),
        const SizedBox(height: 8),
        SketchTextField(
          controller: _hex,
          label: 'Hex',
          hint: '1E1E1E',
          icon: Icons.tag,
          onChanged: (t) {
            final c = colorFromHex(t);
            if (c != null) setState(() => _hsv = HSVColor.fromColor(c));
          },
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            SketchButton(
              label: 'Cancel',
              color: Colors.white,
              compact: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 10),
            SketchButton(
              label: 'Use colour',
              icon: Icons.check,
              compact: true,
              onPressed: () => Navigator.of(context).pop(color),
            ),
          ],
        ),
      ],
    );
  }
}

// ===========================================================================
// Navigation
// ===========================================================================

class SketchTab {
  const SketchTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Horizontally scrollable index-card tabs.
class SketchTabBar extends StatelessWidget {
  const SketchTabBar({
    super.key,
    required this.tabs,
    required this.index,
    required this.onChanged,
  });

  final List<SketchTab> tabs;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        // Equal-width icon-over-label tabs when the full row would not fit.
        final compact = box.maxWidth < tabs.length * 112 + 24;
        return SizedBox(
          height: compact ? 56 : 46,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 1,
                child: Container(height: SketchMetrics.border, color: SketchColors.ink),
              ),
              if (compact)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < tabs.length; i++) ...[
                        if (i > 0) const SizedBox(width: 4),
                        Expanded(child: _tab(context, i, compact: true)),
                      ],
                    ],
                  ),
                )
              else
                ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: tabs.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, i) => _tab(context, i, compact: false),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _tab(BuildContext context, int i, {required bool compact}) {
    final selected = i == index;
    final tab = tabs[i];
    final style = Theme.of(context).textTheme.labelMedium!;
    final Widget label = compact
        ? Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(tab.icon, size: 18, color: SketchColors.ink),
              const SizedBox(height: 2),
              Text(
                tab.label,
                style: style.copyWith(fontSize: 10.5),
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
              ),
            ],
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(tab.icon, size: 16, color: SketchColors.ink),
              const SizedBox(width: 6),
              Text(tab.label, style: style),
            ],
          );
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(i),
          child: AnimatedPadding(
            duration: const Duration(milliseconds: 140),
            padding: EdgeInsets.only(top: selected ? 2 : 8),
            child: CustomPaint(
              painter: _TabPainter(selected: selected),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: compact ? 2 : 12),
                child: Center(child: label),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Index-card tab: open at the bottom when selected so it merges with the
/// sheet below.
class _TabPainter extends CustomPainter {
  const _TabPainter({required this.selected});
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    const r = 5.0;
    final h = size.height + (selected ? 2 : 0);
    final outline = Path()
      ..moveTo(0, h)
      ..lineTo(0, r)
      ..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))
      ..lineTo(size.width - r, 0)
      ..arcToPoint(Offset(size.width, r), radius: const Radius.circular(r))
      ..lineTo(size.width, h);
    canvas.drawPath(
      Path.from(outline)..close(),
      Paint()..color = selected ? SketchColors.yellow : SketchColors.card,
    );
    if (!selected) outline.close();
    canvas.drawPath(
      outline,
      Paint()
        ..color = SketchColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = SketchMetrics.border,
    );
  }

  @override
  bool shouldRepaint(_TabPainter old) => old.selected != selected;
}

// ===========================================================================
// Dialogs, toasts and the Pro upsell
// ===========================================================================

/// Shows [builder] inside a sketch card dialog.
Future<T?> showSketchDialog<T>(
  BuildContext context,
  WidgetBuilder builder, {
  bool barrierDismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: const Color(0x591E1E1E),
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: SketchCard(
            color: SketchColors.paper,
            padding: const EdgeInsets.all(20),
            child: Builder(builder: builder),
          ),
        ),
      ),
    ),
  );
}

/// A floating sketch-card toast.
void showSketchToast(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        padding: EdgeInsets.zero,
        content: SketchCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          color: error ? const Color(0xFFFFE3E3) : SketchColors.card,
          doubleRule: false,
          child: Row(
            children: [
              Icon(
                error ? Icons.error_outline : Icons.check_circle_outline,
                color: error ? SketchColors.coral : SketchColors.ink,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: SketchFonts.monoStyle.copyWith(color: SketchColors.ink, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
}

/// Explains a locked feature and invites the user to the mobile app.
Future<void> showProUpgradeDialog(BuildContext context, {ProFeature? feature}) {
  return showSketchDialog<void>(context, (context) {
    final theme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const SketchPadlockBadge(size: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                feature == null ? 'Unlock the full studio' : feature.label,
                style: theme.titleLarge,
              ),
            ),
            const ProStamp(),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          feature == null
              ? '${AppBrand.proName} is the full artistic QR studio for Android and iOS.'
              : '${feature.description} Available in ${AppBrand.proName} for Android and iOS.',
          style: theme.bodyMedium,
        ),
        const SizedBox(height: 10),
        const SketchSectionLabel('In GenQR Pro', highlight: SketchColors.cyan),
        const SizedBox(height: 6),
        for (final f in ProFeature.values)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  f == feature ? Icons.arrow_right_alt : Icons.check,
                  size: 16,
                  color: f == feature ? SketchColors.coral : SketchColors.ink,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    f.label,
                    style: theme.bodySmall!.copyWith(
                      fontWeight: f == feature ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _PlatformBadge(
              icon: Icons.android,
              label: 'Android',
              onTap: () => _openReleases(context),
            ),
            _PlatformBadge(
              icon: Icons.apple,
              label: 'iOS',
              onTap: () => _openReleases(context),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'GenQR Pro is completely free of cost and is currently available for the above platforms.',
          style: theme.bodyMedium!.copyWith(
            fontWeight: FontWeight.w800,
            color: SketchColors.ink,
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: SketchButton(
            label: 'Got it',
            compact: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ],
    );
  });
}

Future<void> _openReleases(BuildContext context) =>
    _launchExternalUrl(context, AppBrand.releasesUrl, fallbackPrefix: 'Releases link copied');

Future<void> _launchExternalUrl(
  BuildContext context,
  String url, {
  String fallbackPrefix = 'Link copied',
}) async {
  final hook = AppBrand.debugOnOpenUrl;
  if (hook != null) {
    hook(url);
    return;
  }
  final opened = await openExternalUrl(url);
  if (!opened && context.mounted) {
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) showSketchToast(context, '$fallbackPrefix: $url');
  }
}

/// Shows the app About dialog: open-source mission, capabilities, and a
/// black sketched GitHub button linking to `git-genqr.arijeet.in`.
Future<void> showAboutGenQrDialog(BuildContext context) {
  return showSketchDialog<void>(context, (ctx) {
    final theme = Theme.of(ctx).textTheme;
    const accomplishments = [
      '100% free & open source — no subscriptions, ads, watermarks, or tracking links.',
      'Offline-first architecture: photos, UPI handles, and Wi-Fi keys never leave your device.',
      'Smart Scan Check & 1-click Optimise using built-in ZXing verification.',
      'Photo-Weave + Subject masking, 5 export frames, 4K PNG, and pure-geometry SVG.',
      'NPCI UPI payment standee & Wi-Fi SSID label generation plus Bulk QR batches & History.',
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const GenQrLogoMark(size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${AppBrand.proName} · Open Source', style: theme.titleLarge),
                  Text(
                    'Offline artistic QR studio by Arijeet Das',
                    style: theme.bodySmall!.copyWith(color: SketchColors.inkSoft),
                  ),
                ],
              ),
            ),
            const ProStamp(label: 'FOSS'),
          ],
        ),
        const SizedBox(height: 12),
        const SketchSectionLabel('Highlights & Built-in Craft', highlight: SketchColors.yellow),
        const SizedBox(height: 8),
        for (final line in accomplishments)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.check, size: 15, color: SketchColors.ink),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(line, style: theme.bodySmall)),
              ],
            ),
          ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SketchButton(
              label: 'GitHub',
              leading: const _GitHubMark(size: 16, color: Colors.white),
              color: SketchColors.ink,
              foregroundColor: Colors.white,
              compact: true,
              onPressed: () => _launchExternalUrl(
                ctx,
                AppBrand.githubSiteUrl,
                fallbackPrefix: 'GitHub link copied',
              ),
            ),
            SketchButton(
              label: 'Close',
              color: Colors.white,
              compact: true,
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ],
    );
  });
}

class _GitHubMark extends StatelessWidget {
  const _GitHubMark({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: _GitHubMarkPainter(color)),
  );
}

class _GitHubMarkPainter extends CustomPainter {
  const _GitHubMarkPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final p = Path()
      ..moveTo(12 * s, 1.5 * s)
      ..cubicTo(6.1 * s, 1.5 * s, 1.5 * s, 6.2 * s, 1.5 * s, 12.1 * s)
      ..cubicTo(1.5 * s, 16.8 * s, 4.5 * s, 20.8 * s, 8.7 * s, 22.2 * s)
      ..cubicTo(9.2 * s, 22.3 * s, 9.4 * s, 22.0 * s, 9.4 * s, 21.7 * s)
      ..lineTo(9.4 * s, 19.9 * s)
      ..cubicTo(6.5 * s, 20.5 * s, 5.9 * s, 18.6 * s, 5.9 * s, 18.6 * s)
      ..cubicTo(5.4 * s, 17.4 * s, 4.7 * s, 17.1 * s, 4.7 * s, 17.1 * s)
      ..cubicTo(3.8 * s, 16.5 * s, 4.8 * s, 16.5 * s, 4.8 * s, 16.5 * s)
      ..cubicTo(5.8 * s, 16.6 * s, 6.4 * s, 17.6 * s, 6.4 * s, 17.6 * s)
      ..cubicTo(7.3 * s, 19.2 * s, 8.8 * s, 18.7 * s, 9.4 * s, 18.4 * s)
      ..cubicTo(9.5 * s, 17.7 * s, 9.8 * s, 17.2 * s, 10.1 * s, 17.0 * s)
      ..cubicTo(7.8 * s, 16.7 * s, 5.3 * s, 15.8 * s, 5.3 * s, 11.7 * s)
      ..cubicTo(5.3 * s, 10.5 * s, 5.7 * s, 9.6 * s, 6.4 * s, 8.9 * s)
      ..cubicTo(6.3 * s, 8.6 * s, 5.9 * s, 7.5 * s, 6.5 * s, 6.0 * s)
      ..cubicTo(6.5 * s, 6.0 * s, 7.4 * s, 5.7 * s, 9.4 * s, 7.1 * s)
      ..cubicTo(10.3 * s, 6.8 * s, 11.1 * s, 6.7 * s, 12.0 * s, 6.7 * s)
      ..cubicTo(12.9 * s, 6.7 * s, 13.7 * s, 6.8 * s, 14.6 * s, 7.1 * s)
      ..cubicTo(16.6 * s, 5.7 * s, 17.5 * s, 6.0 * s, 17.5 * s, 6.0 * s)
      ..cubicTo(18.1 * s, 7.5 * s, 17.7 * s, 8.6 * s, 17.6 * s, 8.9 * s)
      ..cubicTo(18.3 * s, 9.6 * s, 18.7 * s, 10.5 * s, 18.7 * s, 11.7 * s)
      ..cubicTo(18.7 * s, 15.8 * s, 16.2 * s, 16.7 * s, 13.9 * s, 17.0 * s)
      ..cubicTo(14.3 * s, 17.3 * s, 14.6 * s, 18.0 * s, 14.6 * s, 19.0 * s)
      ..lineTo(14.6 * s, 21.7 * s)
      ..cubicTo(14.6 * s, 22.0 * s, 14.8 * s, 22.3 * s, 15.3 * s, 22.2 * s)
      ..cubicTo(19.5 * s, 20.8 * s, 22.5 * s, 16.8 * s, 22.5 * s, 12.1 * s)
      ..cubicTo(22.5 * s, 6.2 * s, 17.9 * s, 1.5 * s, 12 * s, 1.5 * s)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_GitHubMarkPainter old) => old.color != color;
}

class _PlatformBadge extends StatelessWidget {
  const _PlatformBadge({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      link: true,
      label: '${AppBrand.proName} $label releases',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: sketchBox(
              color: SketchColors.ink,
              shadow: const Offset(2, 2),
              borderColor: SketchColors.ink,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: SketchColors.paper),
                const SizedBox(width: 8),
                Text(
                  '${AppBrand.proName} · $label',
                  style: SketchFonts.monoStyle.copyWith(
                    color: SketchColors.paper,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.open_in_new, size: 13, color: SketchColors.yellow),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dismissible web banner inviting users to the mobile Pro app.
class ProUpgradeBanner extends StatelessWidget {
  const ProUpgradeBanner({super.key, required this.onDismiss, required this.onLearnMore});

  final VoidCallback onDismiss;
  final VoidCallback onLearnMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return SketchCard(
      color: const Color(0xFFFFF7CC),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: SketchPadlockBadge(size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Weave photos into your QR', style: theme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  'Get ${AppBrand.proName} on Android & iOS for photo-weave art, '
                  'gradients, advanced shapes, 4K & SVG exports.',
                  style: theme.bodySmall,
                ),
                const SizedBox(height: 10),
                SketchButton(
                  label: 'See Pro features',
                  icon: Icons.auto_awesome,
                  compact: true,
                  onPressed: onLearnMore,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Dismiss',
            onPressed: onDismiss,
            icon: const Icon(Icons.close, size: 18, color: SketchColors.ink),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// Brand mark & scan-safety meter
// ===========================================================================

/// Website uses the exact favicon image asset; App paints the B(C) double-plaque mark.
class GenQrLogoMark extends StatelessWidget {
  const GenQrLogoMark({super.key, this.size = 36, this.isPro});
  final double size;
  final bool? isPro;

  @override
  Widget build(BuildContext context) {
    final proMode = isPro ?? AppBrand.isPro;
    if (!proMode) {
      return Image.asset(
        'assets/web_header_logo.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: const CustomPaint(painter: _LogoPainter(isPro: true)),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter({required this.isPro});
  final bool isPro;

  static const _kInk = Color(0xFF191B20);
  static const _kTealInk = Color(0xFF139A91);
  static const _kYellowDeep = Color(0xFFF7CE3E);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 108.0;
    canvas.save();
    canvas.scale(s, s);

    // Matches web/favicon.png exactly (no extra outer frame):
    // Cyan offset backing plaque + Sunlit Yellow front QR plaque.
    const plaque = Rect.fromLTWH(8, 8, 84, 84);
    final offsetRect = plaque.shift(const Offset(8, 8));
    canvas.drawRRect(
      RRect.fromRectAndRadius(offsetRect, const Radius.circular(20)),
      Paint()..color = SketchColors.cyan,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(offsetRect, const Radius.circular(20)),
      Paint()
        ..color = _kInk
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.6,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(plaque, const Radius.circular(20)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [SketchColors.yellow, _kYellowDeep],
        ).createShader(plaque),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(plaque, const Radius.circular(20)),
      Paint()
        ..color = _kInk
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.2,
    );

    const box = Rect.fromLTWH(20, 20, 60, 60);
    const u = 6.0;
    const eyeSize = 4.25 * u;
    const stroke = 0.78 * u;

    Path leaf(Rect r, {required bool inner}) {
      final rad = r.width * (inner ? 0.16 : 0.24);
      return Path()
        ..addRRect(
          RRect.fromRectAndCorners(
            r,
            topLeft: Radius.circular(rad * 1.45),
            topRight: Radius.circular(rad * 0.35),
            bottomRight: Radius.circular(rad * 1.45),
            bottomLeft: Radius.circular(rad * 0.35),
          ),
        );
    }

    final inkPaint = Paint()..color = _kInk;
    for (final (pos, pupilColor) in [
      (Offset(box.left, box.top), _kInk),
      (Offset(box.right - eyeSize, box.top), SketchColors.coral),
      (Offset(box.left, box.bottom - eyeSize), _kInk),
    ]) {
      final outer = Rect.fromLTWH(pos.dx, pos.dy, eyeSize, eyeSize);
      final inner = outer.deflate(stroke);
      canvas.drawPath(
        Path.combine(
          PathOperation.difference,
          leaf(outer, inner: false),
          leaf(inner, inner: true),
        ),
        inkPaint,
      );
      final pRect = outer.deflate(1.42 * u);
      canvas.drawPath(leaf(pRect, inner: false), Paint()..color = pupilColor);
    }

    final br = Rect.fromLTWH(box.right - eyeSize, box.bottom - eyeSize, eyeSize, eyeSize);
    if (isPro) {
      // App mark: crisp 3x3 non-overlapping module grid.
      const cell = 1.12 * u;
      const gap = 0.44 * u;
      double cx(int col) => br.left + 0.06 * u + col * (cell + gap);
      double cy(int row) => br.top + 0.06 * u + row * (cell + gap);
      void dot(int col, int row, Color colPaint) =>
          canvas.drawOval(Rect.fromLTWH(cx(col), cy(row), cell, cell), Paint()..color = colPaint);

      dot(0, 0, _kInk);
      dot(1, 0, _kInk);
      dot(2, 0, _kTealInk);
      dot(0, 1, _kInk);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx(1), cy(1) + 0.08 * u, cell * 2 + gap, cell - 0.16 * u),
          const Radius.circular(cell * 0.45),
        ),
        inkPaint,
      );
      dot(0, 2, _kInk);
      dot(1, 2, _kTealInk);
      dot(2, 2, _kInk);
    } else {
      // Web mark: Design C's 3 timing dots + bottom-right QR alignment target (exact favicon match).
      const dotR = 0.52 * u;
      for (final d in [
        Offset(br.left + 0.62 * u, br.top + 0.62 * u),
        Offset(br.left + 3.55 * u, br.top + 0.62 * u),
        Offset(br.left + 0.62 * u, br.top + 3.55 * u),
      ]) {
        canvas.drawCircle(d, dotR, inkPaint);
      }
      final alignRect = Rect.fromLTWH(br.left + 1.52 * u, br.top + 1.52 * u, 2.65 * u, 2.65 * u);
      final alignInner = alignRect.deflate(0.62 * u);
      canvas.drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRRect(RRect.fromRectAndRadius(alignRect, const Radius.circular(0.62 * u))),
          Path()..addRRect(RRect.fromRectAndRadius(alignInner, const Radius.circular(0.28 * u))),
        ),
        inkPaint,
      );
      canvas.drawCircle(alignRect.center, 0.44 * u, Paint()..color = _kTealInk);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) => oldDelegate.isPro != isPro;
}

/// Live scannability meter: WCAG contrast on a ruler with warnings.
class ScannabilityMeter extends StatelessWidget {
  const ScannabilityMeter({super.key, required this.report, this.compact = false});

  final ScanSafetyReport report;
  final bool compact;

  Color get _color => switch (report.level) {
    SafetyLevel.safe => SketchColors.cyan,
    SafetyLevel.caution => SketchColors.yellow,
    SafetyLevel.danger => SketchColors.coral,
  };

  String get _verdict => switch (report.level) {
    SafetyLevel.safe => 'Scan-safe',
    SafetyLevel.caution => 'Check scan',
    SafetyLevel.danger => 'Risky',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    // log-scale position of the ratio in 1..21
    final t = (math.log(report.ratio) / math.log(21)).clamp(0.0, 1.0);
    return Semantics(
      label: 'Scannability: $_verdict, contrast ${report.ratio.toStringAsFixed(1)} to 1',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text('SCAN', style: theme.labelSmall),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 22,
                  child: CustomPaint(painter: _MeterPainter(t: t, color: _color)),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: sketchBox(color: _color, shadow: const Offset(2, 2), radius: 3, border: 1.4),
                child: Text(
                  '${report.ratio.toStringAsFixed(1)}:1 · $_verdict',
                  style: SketchFonts.monoStyle.copyWith(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (!compact && report.warnings.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final w in report.warnings)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Icon(Icons.warning_amber_rounded, size: 14, color: _color == SketchColors.yellow ? const Color(0xFF8A6D00) : _color),
                    ),
                    const SizedBox(width: 6),
                    Expanded(child: Text(w, style: theme.bodySmall)),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _MeterPainter extends CustomPainter {
  const _MeterPainter({required this.t, required this.color});
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final bar = Rect.fromLTWH(0, size.height * 0.25, size.width, size.height * 0.42);
    // Zones: <3 danger, 3..4.5 caution, >4.5 safe (log scale).
    double pos(double ratio) => math.log(ratio) / math.log(21) * size.width;
    final z1 = pos(3), z2 = pos(4.5);
    canvas.drawRect(Rect.fromLTRB(bar.left, bar.top, z1, bar.bottom), Paint()..color = const Color(0x55FF6B6B));
    canvas.drawRect(Rect.fromLTRB(z1, bar.top, z2, bar.bottom), Paint()..color = const Color(0x66FFE66D));
    canvas.drawRect(Rect.fromLTRB(z2, bar.top, bar.right, bar.bottom), Paint()..color = const Color(0x554ECDC4));
    canvas.drawRect(
      bar,
      Paint()
        ..color = SketchColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    final tick = Paint()
      ..color = SketchColors.ink
      ..strokeWidth = 1;
    for (final r in [3.0, 4.5, 7.0, 12.0]) {
      final x = pos(r);
      canvas.drawLine(Offset(x, bar.top), Offset(x, bar.bottom), tick);
    }
    // Needle.
    final x = t * size.width;
    final needle = Path()
      ..moveTo(x, bar.bottom + 1)
      ..lineTo(x - 5, size.height)
      ..lineTo(x + 5, size.height)
      ..close();
    canvas.drawPath(needle, Paint()..color = color);
    canvas.drawPath(
      needle,
      Paint()
        ..color = SketchColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.drawLine(Offset(x, 0), Offset(x, bar.bottom), Paint()..color = SketchColors.ink..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_MeterPainter old) => old.t != t || old.color != color;
}

/// Checkerboard shown behind transparent previews.
class CheckerboardPainter extends CustomPainter {
  const CheckerboardPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const s = 10.0;
    final a = Paint()..color = const Color(0xFFEDE7DA);
    final b = Paint()..color = const Color(0xFFFFFFFF);
    canvas.drawRect(Offset.zero & size, b);
    for (var y = 0.0; y < size.height; y += s) {
      for (var x = 0.0; x < size.width; x += s) {
        if (((x / s).floor() + (y / s).floor()).isEven) {
          canvas.drawRect(Rect.fromLTWH(x, y, s, s), a);
        }
      }
    }
  }

  @override
  bool shouldRepaint(CheckerboardPainter oldDelegate) => false;
}

/// Opens a non-dismissible Sketch dialog letting the user crop [imageBytes]
/// before confirming with **Use** (`null` if **Cancel** is tapped).
Future<Uint8List?> showSketchCropDialog(
  BuildContext context,
  Uint8List imageBytes, {
  String title = 'Crop outline image',
  double? initialAspectRatio,
}) {
  return showSketchDialog<Uint8List>(
    context,
    barrierDismissible: false,
    (ctx) => _SketchCropDialog(
      imageBytes: imageBytes,
      title: title,
      initialAspectRatio: initialAspectRatio,
    ),
  );
}

enum _CropDragTarget { none, move, tl, tr, br, bl }

enum _CropAspectPreset {
  free('Free', null),
  square('1:1', 1.0),
  card43('4:3', 4 / 3),
  banner31('3:1', 3.0);

  const _CropAspectPreset(this.label, this.ratio);
  final String label;
  final double? ratio;
}

class _SketchCropDialog extends StatefulWidget {
  const _SketchCropDialog({
    required this.imageBytes,
    required this.title,
    this.initialAspectRatio,
  });

  final Uint8List imageBytes;
  final String title;
  final double? initialAspectRatio;

  @override
  State<_SketchCropDialog> createState() => _SketchCropDialogState();
}

class _SketchCropDialogState extends State<_SketchCropDialog> {
  QrSourceImage? _decoded;
  String? _error;
  bool _cropping = false;
  Rect _crop = const Rect.fromLTWH(0, 0, 1, 1);
  _CropAspectPreset _preset = _CropAspectPreset.free;
  _CropDragTarget _dragTarget = _CropDragTarget.none;
  Offset? _lastNorm;

  static const double _minSpan = 0.14;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  Future<void> _decode() async {
    try {
      final img = await QrSourceImage.decode(widget.imageBytes, maxDimension: 1600);
      if (!mounted) {
        img.dispose();
        return;
      }
      setState(() {
        _decoded = img;
        if (widget.initialAspectRatio != null) {
          _applyAspect(widget.initialAspectRatio!);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load image ($e)');
    }
  }

  void _applyAspect(double targetImgAspect) {
    final img = _decoded;
    if (img == null) return;
    final srcAspect = img.width / math.max(1, img.height);
    double wNorm;
    double hNorm;
    if (srcAspect >= targetImgAspect) {
      hNorm = 0.88;
      wNorm = (hNorm * targetImgAspect / srcAspect).clamp(_minSpan, 1.0);
    } else {
      wNorm = 0.88;
      hNorm = (wNorm * srcAspect / targetImgAspect).clamp(_minSpan, 1.0);
    }
    _crop = Rect.fromCenter(center: const Offset(0.5, 0.5), width: wNorm, height: hNorm);
  }

  void _selectPreset(_CropAspectPreset preset) {
    setState(() {
      _preset = preset;
      if (preset.ratio == null) {
        _crop = const Rect.fromLTWH(0, 0, 1, 1);
      } else {
        _applyAspect(preset.ratio!);
      }
    });
  }

  void _onPanStart(DragStartDetails d, Size viewSize) {
    final p = Offset(
      (d.localPosition.dx / viewSize.width).clamp(0.0, 1.0),
      (d.localPosition.dy / viewSize.height).clamp(0.0, 1.0),
    );
    _lastNorm = p;
    final tolX = 24 / math.max(1, viewSize.width);
    final tolY = 24 / math.max(1, viewSize.height);
    bool near(Offset a, Offset b) => (a.dx - b.dx).abs() <= tolX && (a.dy - b.dy).abs() <= tolY;

    if (near(p, _crop.topLeft)) {
      _dragTarget = _CropDragTarget.tl;
    } else if (near(p, _crop.topRight)) {
      _dragTarget = _CropDragTarget.tr;
    } else if (near(p, _crop.bottomRight)) {
      _dragTarget = _CropDragTarget.br;
    } else if (near(p, _crop.bottomLeft)) {
      _dragTarget = _CropDragTarget.bl;
    } else if (_crop.contains(p)) {
      _dragTarget = _CropDragTarget.move;
    } else {
      _dragTarget = _CropDragTarget.none;
    }
  }

  void _onPanUpdate(DragUpdateDetails d, Size viewSize) {
    final p = Offset(
      (d.localPosition.dx / viewSize.width).clamp(0.0, 1.0),
      (d.localPosition.dy / viewSize.height).clamp(0.0, 1.0),
    );
    final prev = _lastNorm ?? p;
    final dx = p.dx - prev.dx;
    final dy = p.dy - prev.dy;
    _lastNorm = p;

    setState(() {
      var l = _crop.left;
      var t = _crop.top;
      var r = _crop.right;
      var b = _crop.bottom;
      switch (_dragTarget) {
        case _CropDragTarget.move:
          final w = _crop.width;
          final h = _crop.height;
          l = (l + dx).clamp(0.0, 1.0 - w);
          t = (t + dy).clamp(0.0, 1.0 - h);
          r = l + w;
          b = t + h;
        case _CropDragTarget.tl:
          l = p.dx.clamp(0.0, r - _minSpan);
          t = p.dy.clamp(0.0, b - _minSpan);
          _preset = _CropAspectPreset.free;
        case _CropDragTarget.tr:
          r = p.dx.clamp(l + _minSpan, 1.0);
          t = p.dy.clamp(0.0, b - _minSpan);
          _preset = _CropAspectPreset.free;
        case _CropDragTarget.br:
          r = p.dx.clamp(l + _minSpan, 1.0);
          b = p.dy.clamp(t + _minSpan, 1.0);
          _preset = _CropAspectPreset.free;
        case _CropDragTarget.bl:
          l = p.dx.clamp(0.0, r - _minSpan);
          b = p.dy.clamp(t + _minSpan, 1.0);
          _preset = _CropAspectPreset.free;
        case _CropDragTarget.none:
          break;
      }
      _crop = Rect.fromLTRB(l, t, r, b);
    });
  }

  Future<void> _confirmCrop() async {
    final img = _decoded;
    if (img == null || _cropping) return;
    setState(() => _cropping = true);
    try {
      final croppedBytes = await img.cropToPngBytes(_crop);
      if (mounted) Navigator.of(context).pop(croppedBytes);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cropping = false;
        _error = 'Crop failed ($e)';
      });
    }
  }

  @override
  void dispose() {
    _decoded?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final img = _decoded;
    final cropW = img == null ? 0 : math.max(1, (_crop.width * img.width).round());
    final cropH = img == null ? 0 : math.max(1, (_crop.height * img.height).round());

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.crop, size: 22, color: SketchColors.ink),
            const SizedBox(width: 10),
            Expanded(child: Text(widget.title, style: theme.titleLarge)),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Drag the corners to crop or drag inside to reposition, then tap Use.',
          style: theme.bodySmall!.copyWith(color: SketchColors.inkSoft),
        ),
        const SizedBox(height: 12),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(_error!, style: theme.bodyMedium!.copyWith(color: SketchColors.coral)),
          )
        else if (img == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380, maxHeight: 270),
              child: AspectRatio(
                aspectRatio: img.width / math.max(1, img.height),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final viewSize = box.biggest;
                    return Container(
                      key: const ValueKey('sketch_crop_canvas'),
                      decoration: sketchBox(color: Colors.white, shadow: const Offset(3, 3), radius: 4),
                      clipBehavior: Clip.antiAlias,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (d) => _onPanStart(d, viewSize),
                        onPanUpdate: (d) => _onPanUpdate(d, viewSize),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            const CustomPaint(painter: CheckerboardPainter()),
                            RawImage(image: img.image, fit: BoxFit.fill),
                            CustomPaint(painter: _SketchCropOverlayPainter(crop: _crop)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SketchChoiceChips<_CropAspectPreset>(
                  options: _CropAspectPreset.values,
                  selected: _preset,
                  labelOf: (p) => p.label,
                  onSelected: _selectPreset,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                '$cropW × $cropH px',
                style: SketchFonts.monoStyle.copyWith(fontSize: 11.5, color: SketchColors.inkSoft),
              ),
              const Spacer(),
              SketchButton(
                label: 'Reset',
                icon: Icons.restart_alt,
                compact: true,
                color: Colors.white,
                onPressed: _cropping ? null : () => _selectPreset(_CropAspectPreset.free),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            SketchButton(
              label: 'Cancel',
              color: Colors.white,
              compact: true,
              onPressed: _cropping ? null : () => Navigator.of(context).pop(null),
            ),
            const SizedBox(width: 10),
            SketchButton(
              label: 'Use',
              icon: Icons.check,
              color: SketchColors.yellow,
              compact: true,
              busy: _cropping,
              onPressed: img == null || _cropping ? null : _confirmCrop,
            ),
          ],
        ),
      ],
    );
  }
}

class _SketchCropOverlayPainter extends CustomPainter {
  const _SketchCropOverlayPainter({required this.crop});
  final Rect crop;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(
      crop.left * size.width,
      crop.top * size.height,
      crop.width * size.width,
      crop.height * size.height,
    );

    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(r);
    canvas.drawPath(mask, Paint()..color = const Color(0x78000000));

    // Rule-of-thirds guides
    final guide = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..strokeWidth = 1.0;
    for (var i = 1; i <= 2; i++) {
      final gx = r.left + r.width * (i / 3);
      final gy = r.top + r.height * (i / 3);
      canvas.drawLine(Offset(gx, r.top), Offset(gx, r.bottom), guide);
      canvas.drawLine(Offset(r.left, gy), Offset(r.right, gy), guide);
    }

    // Crisp sketch border + yellow highlight + 4 corner handles
    canvas.drawRect(
      r,
      Paint()
        ..color = SketchColors.yellow
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    canvas.drawRect(
      r.inflate(1.2),
      Paint()
        ..color = SketchColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    const handleSize = 11.0;
    for (final c in [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft]) {
      final box = Rect.fromCenter(center: c, width: handleSize, height: handleSize);
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(2)),
        Paint()..color = SketchColors.yellow,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(2)),
        Paint()
          ..color = SketchColors.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }
  }

  @override
  bool shouldRepaint(_SketchCropOverlayPainter old) => old.crop != crop;
}

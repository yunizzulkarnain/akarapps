import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Extra look settings a theme can switch on (see app_theme.dart). Widgets
/// below read it, so each theme decides: Slate uses sunk cards, pill tabs
/// and rings; Wood keeps the plain Material look.
@immutable
class AppLook extends ThemeExtension<AppLook> {
  final bool sunken; // cards pressed into the page, with an inner shadow
  final bool pillTabs; // tabs in a sunk track, the chosen one a filled pill
  final bool rings; // progress shown as a ring, not a bar
  final Color sunkFill;
  final Color sunkEdge;
  final Color pillFill; // chosen tab
  final Color pillText;
  final Color income; // money in
  final Color expense; // money out

  const AppLook({
    this.sunken = false,
    this.pillTabs = false,
    this.rings = false,
    this.sunkFill = const Color(0xFF22262F),
    this.sunkEdge = const Color(0xFF1A1D24),
    this.pillFill = const Color(0xFF6C5CE0),
    this.pillText = Colors.white,
    this.income = const Color(0xFF4A90E2), // blue, like most money apps
    this.expense = const Color(0xFFE5534B), // red
  });

  static AppLook of(BuildContext context) =>
      Theme.of(context).extension<AppLook>() ?? const AppLook();

  @override
  AppLook copyWith({bool? sunken, bool? pillTabs, bool? rings}) => AppLook(
    sunken: sunken ?? this.sunken,
    pillTabs: pillTabs ?? this.pillTabs,
    rings: rings ?? this.rings,
    sunkFill: sunkFill,
    sunkEdge: sunkEdge,
    pillFill: pillFill,
    pillText: pillText,
    income: income,
    expense: expense,
  );

  @override
  AppLook lerp(AppLook? other, double t) => t < 0.5 ? this : (other ?? this);
}

/// Draws a soft shadow along the inside top edge and a faint light line at
/// the bottom, so a box looks set into the page.
class InsetShadowPainter extends CustomPainter {
  final double radius;
  const InsetShadowPainter({this.radius = 20});

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(math.min(radius, size.shortestSide / 2)),
    );
    canvas.save();
    canvas.clipRRect(box);
    final ring = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & size).inflate(24))
      ..addRRect(box.shift(const Offset(0, 3)));
    canvas.drawPath(
      ring,
      Paint()
        ..color = const Color(0x80000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.restore();
    final r = box.blRadiusX;
    canvas.drawLine(
      Offset(r, size.height - 0.5),
      Offset(size.width - r, size.height - 0.5),
      Paint()..color = const Color(0x0DFFFFFF),
    );
  }

  @override
  bool shouldRepaint(InsetShadowPainter old) => old.radius != radius;
}

/// A card. Sunk into the page when the theme asks for it, else a normal
/// Material [Card].
class SunkCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? margin;
  final Clip clipBehavior;
  final double radius;
  const SunkCard({
    super.key,
    required this.child,
    this.margin,
    this.clipBehavior = Clip.none,
    this.radius = 20,
  });

  @override
  Widget build(BuildContext context) {
    final look = AppLook.of(context);
    if (!look.sunken) {
      return Card(margin: margin, clipBehavior: clipBehavior, child: child);
    }
    return Container(
      margin: margin ?? const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: look.sunkFill,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: look.sunkEdge),
      ),
      child: CustomPaint(
        foregroundPainter: InsetShadowPainter(radius: radius),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    );
  }
}

/// Choose one of a few options. Same arguments as [SegmentedButton]; with
/// pill tabs on, it is a sunk track with the chosen option as a filled pill.
class PillTabs<T> extends StatelessWidget {
  final List<ButtonSegment<T>> segments;
  final Set<T> selected;
  final void Function(Set<T>)? onSelectionChanged;
  final bool emptySelectionAllowed;
  final bool showSelectedIcon;
  const PillTabs({
    super.key,
    required this.segments,
    required this.selected,
    this.onSelectionChanged,
    this.emptySelectionAllowed = false,
    this.showSelectedIcon = true,
  });

  @override
  Widget build(BuildContext context) {
    final look = AppLook.of(context);
    if (!look.pillTabs) {
      return SegmentedButton<T>(
        segments: segments,
        selected: selected,
        onSelectionChanged: onSelectionChanged,
        emptySelectionAllowed: emptySelectionAllowed,
        showSelectedIcon: showSelectedIcon,
      );
    }
    final theme = Theme.of(context);
    final enabled = onSelectionChanged != null;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: look.sunkEdge),
        ),
        foregroundDecoration: const BoxDecoration(),
        child: CustomPaint(
          foregroundPainter: const InsetShadowPainter(radius: 999),
          child: Row(
            children: [
              for (final s in segments)
                Expanded(
                  child: _pill(context, s, selected.contains(s.value), enabled),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(
    BuildContext context,
    ButtonSegment<T> s,
    bool on,
    bool enabled,
  ) {
    final look = AppLook.of(context);
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: !enabled
            ? null
            : () {
                if (on && emptySelectionAllowed) {
                  onSelectionChanged!(<T>{});
                } else if (!on) {
                  onSelectionChanged!({s.value});
                }
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 40),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: on ? look.pillFill : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: DefaultTextStyle.merge(
            style: theme.textTheme.labelLarge?.copyWith(
              color: on ? look.pillText : theme.colorScheme.onSurface,
              fontWeight: on ? FontWeight.w600 : FontWeight.w500,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            child: IconTheme.merge(
              data: IconThemeData(
                color: on ? look.pillText : theme.colorScheme.onSurface,
                size: 18,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (s.icon != null) ...[s.icon!, const SizedBox(width: 6)],
                  if (s.label != null) Flexible(child: s.label!),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Progress: a ring with a number in the middle when the theme asks for
/// rings, else a thin bar.
class ProgressRing extends StatelessWidget {
  final double value; // 0..1
  final String center;
  final String? caption;
  final double size;
  const ProgressRing({
    super.key,
    required this.value,
    required this.center,
    this.caption,
    this.size = 64,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!AppLook.of(context).rings) {
      return LinearProgressIndicator(value: value);
    }
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: value.clamp(0.0, 1.0),
              strokeWidth: size / 10,
              strokeCap: StrokeCap.round,
              color: theme.colorScheme.tertiary,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (caption != null)
                Text(
                  caption!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

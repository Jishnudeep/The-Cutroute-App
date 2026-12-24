import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../core/models/muscle_group.dart';
import '../../core/theme/orange_theme.dart';
import '../workouts/workout_models.dart';
import 'recovery_logic.dart';

/// Base viewBox dimensions from `.impeccable/mocks/progress/recovery.html`.
const double kBodyMapViewWidth = 318.0;
const double kBodyMapViewHeight = 330.0;
const double _halfScale = 1.32;
const double _frontCenterX = 78.0;
const double _backCenterX = 240.0;

/// Non-tappable silhouette shapes (head, hand, foot) copied verbatim from
/// `.impeccable/mocks/progress/recovery.html`.
const List<String> _silhouettePaths = [
  'M0 3C8 3 11 9 10 17C9 24 5 29 0 29z',
  'M41 135L45 135C48 141 47 148 43 149C40 146 39 141 41 135z',
  'M12 239L19 239L24 248L11 248z',
];

class _MusclePathDef {
  final MuscleGroup group;
  final String svgPath;

  const _MusclePathDef(this.group, this.svgPath);
}

/// Front muscles (one half, mirrored in painting/hit-testing), verbatim from
/// `.impeccable/mocks/progress/recovery.html`.
const List<_MusclePathDef> _frontMuscleDefs = [
  _MusclePathDef(MuscleGroup.traps, 'M6 31L17 39L6 40z'),
  _MusclePathDef(
    MuscleGroup.shoulders,
    'M20 41C30 39 35 47 34 60C28 58 24 54 21 48z',
  ),
  _MusclePathDef(
    MuscleGroup.chest,
    'M1 43L18 42C21 50 24 56 25 60C20 69 8 70 1 66z',
  ),
  _MusclePathDef(MuscleGroup.abs, 'M1 70L11 72C12 86 11 100 8 113L1 118z'),
  _MusclePathDef(
    MuscleGroup.obliques,
    'M13 72L24 65C22 80 20 92 22 106L10 113C13 100 14 86 13 72z',
  ),
  _MusclePathDef(
    MuscleGroup.biceps,
    'M27 60C32 61 34 64 35 70C37 80 36 88 34 92C30 90 27 84 26 74z',
  ),
  _MusclePathDef(
    MuscleGroup.forearms,
    'M34 95C38 92 40 96 42 104C44 116 45 126 44 133L40 133C36 122 33 108 34 95z',
  ),
  _MusclePathDef(
    MuscleGroup.quads,
    'M3 124L23 111C30 128 28 150 22 172C18 176 12 176 10 172C6 158 3 142 3 124z',
  ),
  _MusclePathDef(
    MuscleGroup.calves,
    'M10 188C15 185 20 186 23 190C25 204 21 222 18 236L13 236C11 220 8 204 10 188z',
  ),
];

/// Back muscles (one half, mirrored in painting/hit-testing), verbatim from
/// `.impeccable/mocks/progress/recovery.html`.
const List<_MusclePathDef> _backMuscleDefs = [
  _MusclePathDef(MuscleGroup.traps, 'M1 30L6 31L19 40C12 48 7 62 1 78z'),
  _MusclePathDef(
    MuscleGroup.rearDelts,
    'M20 41C30 39 35 47 34 60C28 58 24 54 21 48z',
  ),
  _MusclePathDef(
    MuscleGroup.back,
    'M18 44C20 50 22 54 25 58L6 72C9 60 13 50 18 44z',
  ),
  _MusclePathDef(
    MuscleGroup.lats,
    'M5 75L25 61C25 74 22 86 18 96L8 90C6 85 5 80 5 75z',
  ),
  _MusclePathDef(MuscleGroup.lowerBack, 'M1 83L6 92L17 99L18 107L1 114z'),
  _MusclePathDef(
    MuscleGroup.triceps,
    'M27 60C32 61 34 64 35 70C37 80 36 88 34 92C30 90 27 84 26 74z',
  ),
  _MusclePathDef(
    MuscleGroup.forearms,
    'M34 95C38 92 40 96 42 104C44 116 45 126 44 133L40 133C36 122 33 108 34 95z',
  ),
  _MusclePathDef(
    MuscleGroup.glutes,
    'M1 117L19 110C27 116 28 128 25 138C18 144 6 143 1 137z',
  ),
  _MusclePathDef(
    MuscleGroup.hamstrings,
    'M4 144C12 148 20 146 26 141C27 152 25 164 22 174C18 176 13 176 10 172C7 162 5 153 4 144z',
  ),
  _MusclePathDef(
    MuscleGroup.calves,
    'M9 184C15 180 22 182 24 188C27 202 22 216 18 234L14 234C9 216 6 200 9 184z',
  ),
];

final RegExp _svgTokenRegex = RegExp(
  r'[MLCzZ]|-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?',
);

/// Minimal parser for the absolute SVG path commands (M, L, C, z) used in
/// `recovery.html`.
Path _parseSvgPath(String d) {
  final tokens = _svgTokenRegex.allMatches(d).map((m) => m.group(0)!).toList();
  final path = Path();
  var i = 0;
  var cmd = '';

  double nextDouble() => double.parse(tokens[i++]);

  while (i < tokens.length) {
    final t = tokens[i];
    if (t == 'M' || t == 'L' || t == 'C' || t == 'z' || t == 'Z') {
      cmd = t;
      i++;
      if (cmd == 'z' || cmd == 'Z') {
        path.close();
      }
      continue;
    }
    switch (cmd) {
      case 'M':
        final x = nextDouble();
        final y = nextDouble();
        path.moveTo(x, y);
        cmd = 'L';
      case 'L':
        final x = nextDouble();
        final y = nextDouble();
        path.lineTo(x, y);
      case 'C':
        final x1 = nextDouble();
        final y1 = nextDouble();
        final x2 = nextDouble();
        final y2 = nextDouble();
        final x = nextDouble();
        final y = nextDouble();
        path.cubicTo(x1, y1, x2, y2, x, y);
      default:
        i++;
    }
  }
  return path;
}

class _RenderedShape {
  final MuscleGroup group;
  final bool isFront;
  final bool isRightHalf;
  final Path viewBoxPath; // in 318x330 viewBox coordinates
  final Rect viewBoxBounds;

  _RenderedShape({
    required this.group,
    required this.isFront,
    required this.isRightHalf,
    required this.viewBoxPath,
  }) : viewBoxBounds = viewBoxPath.getBounds();
}

List<Path> _buildSilhouetteViewPaths() {
  final out = <Path>[];
  for (final centerX in const [_frontCenterX, _backCenterX]) {
    for (final mirror in const [1.0, -1.0]) {
      final matrix = Matrix4.identity()
        ..translateByDouble(centerX, 0.0, 0.0, 1.0)
        ..scaleByDouble(mirror * _halfScale, _halfScale, 1.0, 1.0);
      for (final d in _silhouettePaths) {
        out.add(_parseSvgPath(d).transform(matrix.storage));
      }
    }
  }
  return out;
}

List<_RenderedShape> _buildMuscleViewShapes() {
  final out = <_RenderedShape>[];
  for (final half in const [
    (true, _frontCenterX, _frontMuscleDefs),
    (false, _backCenterX, _backMuscleDefs),
  ]) {
    final isFront = half.$1;
    final centerX = half.$2;
    final defs = half.$3;
    for (final mirror in const [1.0, -1.0]) {
      final matrix = Matrix4.identity()
        ..translateByDouble(centerX, 0.0, 0.0, 1.0)
        ..scaleByDouble(mirror * _halfScale, _halfScale, 1.0, 1.0);
      for (final def in defs) {
        final transformed = _parseSvgPath(
          def.svgPath,
        ).transform(matrix.storage);
        out.add(
          _RenderedShape(
            group: def.group,
            isFront: isFront,
            isRightHalf: mirror > 0,
            viewBoxPath: transformed,
          ),
        );
      }
    }
  }
  return out;
}

final List<Path> _silhouetteViewPaths = _buildSilhouetteViewPaths();
final List<_RenderedShape> _muscleViewShapes = _buildMuscleViewShapes();

Color colorForRecoveryTier(RecoveryTier tier) {
  switch (tier) {
    case RecoveryTier.ready:
      return OrangeColors.recoveryReady;
    case RecoveryTier.almost:
      return OrangeColors.recoveryAlmost;
    case RecoveryTier.resting:
      return OrangeColors.recoveryResting;
    case RecoveryTier.noEstimate:
      return OrangeColors.recoveryNone;
  }
}

/// Returns the canvas-space center of the first (right-half) shape matching
/// [group] on the requested side, scaled to [width]. Useful for tests.
Offset bodyMapCenterFor(
  MuscleGroup group, {
  required double width,
  bool? front,
}) {
  final scale = width / kBodyMapViewWidth;
  final shape = _muscleViewShapes.firstWhere(
    (s) => s.group == group && (front == null || s.isFront == front),
  );
  final c = shape.viewBoxBounds.center;
  return Offset(c.dx * scale, c.dy * scale);
}

/// Hit-tests [localOffset] (in widget pixels at [width]) against the muscle
/// paths, adding slack for smaller muscles such as front Traps.
MuscleGroup? hitTestBodyMap(Offset localOffset, double width) {
  final scale = width / kBodyMapViewWidth;
  if (scale <= 0) return null;
  final pt = Offset(localOffset.dx / scale, localOffset.dy / scale);

  // 1. Direct path hit first.
  for (final shape in _muscleViewShapes) {
    if (shape.viewBoxPath.contains(pt)) return shape.group;
  }

  // 2. Slack around small regions (distance to bounding box, max 12 SVG units).
  const maxSlack = 12.0;
  MuscleGroup? best;
  var bestDist = maxSlack;
  for (final shape in _muscleViewShapes) {
    final b = shape.viewBoxBounds;
    final dx = pt.dx < b.left
        ? b.left - pt.dx
        : (pt.dx > b.right ? pt.dx - b.right : 0.0);
    final dy = pt.dy < b.top
        ? b.top - pt.dy
        : (pt.dy > b.bottom ? pt.dy - b.bottom : 0.0);
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist < bestDist) {
      bestDist = dist;
      best = shape.group;
    }
  }
  return best;
}

class RecoveryBodyMap extends StatelessWidget {
  final List<MuscleRecovery> states;
  final MuscleGroup? selected;
  final ValueChanged<MuscleGroup> onSelect;

  const RecoveryBodyMap({
    super.key,
    required this.states,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final byGroup = {for (final s in states) s.muscleGroup: s};

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.clamp(120.0, 520.0);
        final height = width * (kBodyMapViewHeight / kBodyMapViewWidth);

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) {
                final hit = hitTestBodyMap(details.localPosition, width);
                if (hit != null) {
                  onSelect(hit);
                }
              },
              child: SizedBox(
                width: width,
                height: height,
                child: CustomPaint(
                  key: const Key('recovery-body-map'),
                  size: Size(width, height),
                  painter: _BodyMapPainter(
                    byGroup: byGroup,
                    selected: selected,
                    onSelect: onSelect,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Front',
                    textAlign: TextAlign.center,
                    style: OrangeTypography.chartAxis,
                  ),
                ),
                Expanded(
                  child: Text(
                    'Back',
                    textAlign: TextAlign.center,
                    style: OrangeTypography.chartAxis,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _BodyMapPainter extends CustomPainter {
  final Map<MuscleGroup, MuscleRecovery> byGroup;
  final MuscleGroup? selected;
  final ValueChanged<MuscleGroup> onSelect;

  _BodyMapPainter({
    required this.byGroup,
    required this.selected,
    required this.onSelect,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / kBodyMapViewWidth;
    canvas.save();
    canvas.scale(scale, scale);

    final silhouettePaint = Paint()
      ..color = OrangeColors.recoveryNone
      ..style = PaintingStyle.fill;
    for (final p in _silhouetteViewPaths) {
      canvas.drawPath(p, silhouettePaint);
    }

    final borderPaint = Paint()
      ..color = OrangeColors.card
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..strokeJoin = StrokeJoin.round;

    final selectedBorderPaint = Paint()
      ..color = OrangeColors.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round;

    for (final shape in _muscleViewShapes) {
      final state = byGroup[shape.group];
      final tier = state == null
          ? RecoveryTier.noEstimate
          : recoveryTierFor(state);
      final fillPaint = Paint()
        ..color = colorForRecoveryTier(tier)
        ..style = PaintingStyle.fill;
      canvas.drawPath(shape.viewBoxPath, fillPaint);
      if (shape.group != selected) {
        canvas.drawPath(shape.viewBoxPath, borderPaint);
      }
    }

    // Draw selected cream outlines on top so neighbour seams never cover them.
    if (selected != null) {
      for (final shape in _muscleViewShapes) {
        if (shape.group == selected) {
          canvas.drawPath(shape.viewBoxPath, selectedBorderPaint);
        }
      }
    }

    canvas.restore();
  }

  List<Rect> _semanticViewRects(_RenderedShape shape) {
    final b = shape.viewBoxBounds;
    // Back traps and back meet along a diagonal seam; trim/split their boxes
    // so neither covers the other's center while keeping each muscle's own
    // center inside its screen reader region.
    if (!shape.isFront && shape.group == MuscleGroup.traps) {
      final splitY = 44.0 * _halfScale;
      final innerWidth = 9.5 * _halfScale;
      final upper = Rect.fromLTRB(b.left, b.top, b.right, splitY);
      final lower = shape.isRightHalf
          ? Rect.fromLTRB(b.left, splitY, b.left + innerWidth, b.bottom)
          : Rect.fromLTRB(b.right - innerWidth, splitY, b.right, b.bottom);
      return [upper, lower];
    }
    if (!shape.isFront && shape.group == MuscleGroup.back) {
      final innerX = 12.0 * _halfScale;
      return [
        shape.isRightHalf
            ? Rect.fromLTRB(_backCenterX + innerX, b.top, b.right, b.bottom)
            : Rect.fromLTRB(b.left, b.top, _backCenterX - innerX, b.bottom),
      ];
    }
    return [b];
  }

  @override
  List<CustomPainterSemantics> Function(Size)? get semanticsBuilder {
    return (Size size) {
      final scale = size.width / kBodyMapViewWidth;
      return [
        for (final shape in _muscleViewShapes)
          for (final viewRect in _semanticViewRects(shape))
            () {
              final g = shape.group;
              final state = byGroup[g];
              final estimated = state != null && hasRecoveryEstimate(state);
              final label = estimated
                  ? '${g.label}, ${state.recoveryPct.round()} percent recovered'
                  : '${g.label}, no estimate yet';
              final rect = Rect.fromLTRB(
                viewRect.left * scale,
                viewRect.top * scale,
                viewRect.right * scale,
                viewRect.bottom * scale,
              );
              return CustomPainterSemantics(
                rect: rect,
                properties: SemanticsProperties(
                  button: true,
                  selected: selected == g,
                  label: label,
                  textDirection: TextDirection.ltr,
                  onTap: () => onSelect(g),
                ),
              );
            }(),
      ];
    };
  }

  @override
  bool shouldRepaint(covariant _BodyMapPainter oldDelegate) {
    return oldDelegate.selected != selected || oldDelegate.byGroup != byGroup;
  }
}

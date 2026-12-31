import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/models/fan_models.dart';
import '../theme/app_theme.dart';


/// 可交互风扇曲线编辑器：拖动控制点、双击添加、右键删除，显示工作点与投影参考线。
class CurveEditor extends StatefulWidget {
  const CurveEditor({
    super.key,
    required this.curve,
    required this.temperatureC,
    required this.outputPercent,
    required this.isRpmUnit,
    required this.maxRpm,
    required this.minRpm,
    required this.showWorkPoint,
    required this.showProjection,
    required this.showWorkLabel,
    required this.onCurveChanged,
  });

  final FanCurve curve;
  final double? temperatureC;
  final double outputPercent;
  final bool isRpmUnit;
  final double maxRpm;
  final double minRpm;
  final bool showWorkPoint;
  final bool showProjection;
  final bool showWorkLabel;
  final ValueChanged<FanCurve> onCurveChanged;

  @override
  State<CurveEditor> createState() => _CurveEditorState();
}

class _CurveEditorState extends State<CurveEditor> {
  int? _dragIndex;

  static const double _leftPad = 32;
  static const double _rightPad = 8;
  static const double _topPad = 8;
  static const double _bottomPad = 18;
  static const double _minTemp = 0;
  static const double _maxTemp = 100;

  Rect _plotRect(Size size) => Rect.fromLTRB(
        _leftPad,
        _topPad,
        math.max(_leftPad + 10, size.width - _rightPad),
        math.max(_topPad + 10, size.height - _bottomPad),
      );

  Offset _pointToOffset(ControlPoint point, Rect plot) => Offset(
        plot.left + (point.temperatureC - _minTemp) / (_maxTemp - _minTemp) * plot.width,
        plot.bottom - point.outputPercent.clamp(0.0, 100.0) / 100.0 * plot.height,
      );

  ControlPoint _offsetToPoint(Offset offset, Rect plot) => ControlPoint(
        (_minTemp + (offset.dx - plot.left) / plot.width * (_maxTemp - _minTemp)).clamp(_minTemp, _maxTemp).toDouble(),
        ((plot.bottom - offset.dy) / plot.height * 100).clamp(0.0, 100.0).toDouble(),
      );

  int? _hitPoint(Offset local, Rect plot) {
    for (var i = 0; i < widget.curve.points.length; i++) {
      final p = _pointToOffset(widget.curve.points[i], plot);
      if ((p - local).distance <= 11) return i;
    }
    return null;
  }

  void _onPanStart(DragStartDetails details, Rect plot) {
    setState(() {
      _dragIndex = _hitPoint(details.localPosition, plot);
    });
  }

  void _onPanUpdate(DragUpdateDetails details, Rect plot) {
    final index = _dragIndex;
    if (index == null) return;
    final points = widget.curve.points;
    final raw = _offsetToPoint(details.localPosition, plot);
    final minTemp = index == 0 ? _minTemp : points[index - 1].temperatureC + 1.0;
    final maxTemp = index == points.length - 1 ? _maxTemp : points[index + 1].temperatureC - 1.0;
    final temp = raw.temperatureC.clamp(minTemp, math.max(minTemp, maxTemp)).toDouble();
    final next = widget.curve.withPoint(index, ControlPoint(temp, raw.outputPercent));
    widget.onCurveChanged(next);
  }

  void _onPanEnd() {
    if (_dragIndex != null) setState(() => _dragIndex = null);
  }

  void _onDoubleTap(TapDownDetails details, Rect plot) {
    if (widget.curve.points.length >= FanCurve.maxPoints) return;
    final raw = _offsetToPoint(details.localPosition, plot);
    for (final point in widget.curve.points) {
      if ((point.temperatureC - raw.temperatureC).abs() < 2.0) return;
    }
    final created = FanCurve.tryCreate([...widget.curve.points, raw]);
    if (created != null) widget.onCurveChanged(created);
  }

  void _onSecondaryTap(TapDownDetails details, Rect plot) {
    if (widget.curve.points.length <= FanCurve.minPoints) return;
    final index = _hitPoint(details.localPosition, plot);
    if (index == null) return;
    try {
      widget.onCurveChanged(widget.curve.removePoint(index));
    } on StateError {
      // 保留最少控制点，忽略删除。
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = Theme.of(context).extension<AppTokens>();
    if (tokens == null) return const SizedBox.shrink();

    return LayoutBuilder(builder: (context, constraints) {
      final size = Size(constraints.maxWidth, constraints.maxHeight);
      final plot = _plotRect(size);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (d) => _onPanStart(d, plot),
        onPanUpdate: (d) => _onPanUpdate(d, plot),
        onPanEnd: (_) => _onPanEnd(),
        onPanCancel: _onPanEnd,
        onDoubleTapDown: (d) => _onDoubleTap(d, plot),
        onSecondaryTapDown: (d) => _onSecondaryTap(d, plot),
        child: MouseRegion(
          // 悬浮与拖动统一为十字光标，避免拖动瞬间切换成手型/箭头。
          cursor: SystemMouseCursors.precise,
          child: CustomPaint(
            size: size,
            painter: _CurvePainter(
              curve: widget.curve,
              temperatureC: widget.temperatureC,
              outputPercent: widget.outputPercent,
              isRpmUnit: widget.isRpmUnit,
              maxRpm: widget.maxRpm,
              minRpm: widget.minRpm,
              showWorkPoint: widget.showWorkPoint,
              showProjection: widget.showProjection,
              showWorkLabel: widget.showWorkLabel,
              dragIndex: _dragIndex,
              plot: plot,
              lineColor: scheme.primary,
              gridColor: scheme.outlineVariant.withValues(alpha: 0.35),
              axisColor: scheme.outlineVariant.withValues(alpha: 0.55),
              textColor: scheme.onSurfaceVariant,
              wellColor: tokens.curveWellBackground,
              tooltipBackground: scheme.primary,
              tooltipForeground: scheme.onPrimary,
            ),
          ),
        ),
      );
    });
  }
}

class _CurvePainter extends CustomPainter {
  _CurvePainter({
    required this.curve,
    required this.temperatureC,
    required this.outputPercent,
    required this.isRpmUnit,
    required this.maxRpm,
    required this.minRpm,
    required this.showWorkPoint,
    required this.showProjection,
    required this.showWorkLabel,
    required this.dragIndex,
    required this.plot,
    required this.lineColor,
    required this.gridColor,
    required this.axisColor,
    required this.textColor,
    required this.wellColor,
    required this.tooltipBackground,
    required this.tooltipForeground,
  });

  final FanCurve curve;
  final double? temperatureC;
  final double outputPercent;
  final bool isRpmUnit;
  final double maxRpm;
  final double minRpm;
  final bool showWorkPoint;
  final bool showProjection;
  final bool showWorkLabel;
  final int? dragIndex;
  final Rect plot;
  final Color lineColor;
  final Color gridColor;
  final Color axisColor;
  final Color textColor;
  final Color wellColor;
  final Color tooltipBackground;
  final Color tooltipForeground;

  Offset _toOffset(double temperature, double percent) => Offset(
        plot.left + (temperature / 100.0) * plot.width,
        plot.bottom - (percent.clamp(0.0, 100.0) / 100.0) * plot.height,
      );

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final x = plot.left + plot.width * i / 4;
      canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom), gridPaint);
      final y = plot.top + plot.height * i / 4;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
    }

    _paintText(canvas, '0', Offset(plot.left, plot.bottom + 4), center: true);
    _paintText(canvas, '25', Offset(plot.left + plot.width * 0.25, plot.bottom + 4), center: true);
    _paintText(canvas, '50', Offset(plot.left + plot.width * 0.50, plot.bottom + 4), center: true);
    _paintText(canvas, '75', Offset(plot.left + plot.width * 0.75, plot.bottom + 4), center: true);
    _paintText(canvas, '100', Offset(plot.right + 4, plot.bottom + 4), alignRight: true);

    for (var i = 0; i <= 4; i++) {
      final percent = 100.0 - i * 25;
      final label = isRpmUnit && maxRpm > 0
          ? _formatCompact(minRpm + percent / 100.0 * (maxRpm - minRpm))
          : '${percent.round()}%';
      final y = plot.top + plot.height * i / 4;
      _paintText(canvas, label, Offset(plot.left - 5, y - 6), alignRight: true);
    }

    // 曲线填充
    final points = curve.points;
    final curvePath = Path();
    final fillPath = Path();
    final firstOffset = _toOffset(points.first.temperatureC, points.first.outputPercent);
    curvePath.moveTo(plot.left, firstOffset.dy);
    fillPath.moveTo(plot.left, plot.bottom);
    fillPath.lineTo(plot.left, firstOffset.dy);
    curvePath.lineTo(firstOffset.dx, firstOffset.dy);
    fillPath.lineTo(firstOffset.dx, firstOffset.dy);
    for (var i = 1; i < points.length; i++) {
      final offset = _toOffset(points[i].temperatureC, points[i].outputPercent);
      curvePath.lineTo(offset.dx, offset.dy);
      fillPath.lineTo(offset.dx, offset.dy);
    }
    final lastOffset = _toOffset(points.last.temperatureC, points.last.outputPercent);
    curvePath.lineTo(plot.right, lastOffset.dy);
    fillPath.lineTo(plot.right, lastOffset.dy);
    fillPath.lineTo(plot.right, plot.bottom);
    fillPath.close();

    canvas.save();
    canvas.clipRect(plot);
    canvas.drawPath(fillPath, Paint()..color = lineColor.withValues(alpha: 0.10));
    canvas.drawPath(
      curvePath,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final temp = temperatureC;
    final workOffset = temp != null
        ? _toOffset(temp.clamp(0.0, 100.0).toDouble(), outputPercent.clamp(0.0, 100.0).toDouble())
        : null;

    if (temp != null && showWorkPoint) {
      if (showProjection) {
        _drawDashedLine(canvas, workOffset!, Offset(plot.left, workOffset.dy));
        _drawDashedLine(canvas, workOffset, Offset(workOffset.dx, plot.bottom));
      }
    }
    canvas.restore();

    // 控制点
    for (var i = 0; i < points.length; i++) {
      final offset = _toOffset(points[i].temperatureC, points[i].outputPercent);
      final dragging = dragIndex == i;
      canvas.drawCircle(
        offset,
        4.5,
        Paint()..color = dragging ? lineColor : wellColor,
      );
      canvas.drawCircle(
        offset,
        4.5,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
      if (dragging) canvas.drawCircle(offset, 1.8, Paint()..color = wellColor);
    }

    // 工作点
    if (temp != null && showWorkPoint) {
      canvas.drawCircle(workOffset!, 6, Paint()..color = wellColor);
      canvas.drawCircle(workOffset, 4, Paint()..color = lineColor);
      if (showWorkLabel) {
        final label = isRpmUnit && maxRpm > 0
            ? '${temp.toStringAsFixed(1)}°C · ${_formatCompact(minRpm + outputPercent / 100.0 * (maxRpm - minRpm))} RPM'
            : '${temp.toStringAsFixed(1)}°C · ${outputPercent.round()}%';
        _drawLabel(canvas, label, workOffset);
      }
    }
  }

  void _drawDashedLine(Canvas canvas, Offset from, Offset to) {
    final paint = Paint()
      ..color = lineColor.withValues(alpha: 0.55)
      ..strokeWidth = 1;
    const dash = 4.0;
    const gap = 3.0;
    final total = (to - from).distance;
    if (total <= 0) return;
    final dir = (to - from) / total;
    var distance = 0.0;
    while (distance < total) {
      final end = math.min(distance + dash, total);
      canvas.drawLine(from + dir * distance, from + dir * end, paint);
      distance += dash + gap;
    }
  }

  void _drawLabel(Canvas canvas, String text, Offset anchor) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: kFanFontFamily,
          color: tooltipForeground,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter.width + 12;
    const height = 20.0;
    var left = anchor.dx + 8;
    if (left + width > plot.right) left = anchor.dx - 8 - width;
    if (left < plot.left) left = plot.left;
    var top = anchor.dy - height - 8;
    if (top < plot.top) top = anchor.dy + 8;
    if (top + height > plot.bottom) top = plot.bottom - height;
    final rect = RRect.fromRectAndRadius(Rect.fromLTWH(left, top, width, height), const Radius.circular(10));
    canvas.drawRRect(rect, Paint()..color = tooltipBackground);
    painter.paint(canvas, Offset(left + 6, top + (height - painter.height) / 2));
  }

  void _paintText(Canvas canvas, String text, Offset offset, {bool alignRight = false, bool center = false}) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontFamily: kFanFontFamily, color: textColor, fontSize: 10, fontWeight: FontWeight.w500),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    var dx = offset.dx;
    if (alignRight) dx -= painter.width;
    if (center) dx -= painter.width / 2;
    painter.paint(canvas, Offset(dx, offset.dy - 5));
  }

  static String _formatCompact(double value) {
    final rounded = value.round();
    if (rounded >= 1000) return '${(rounded / 1000).toStringAsFixed(1)}k';
    return rounded.toString();
  }

  @override
  bool shouldRepaint(covariant _CurvePainter oldDelegate) {
    return oldDelegate.curve != curve ||
        oldDelegate.temperatureC != temperatureC ||
        oldDelegate.outputPercent != outputPercent ||
        oldDelegate.isRpmUnit != isRpmUnit ||
        oldDelegate.maxRpm != maxRpm ||
        oldDelegate.minRpm != minRpm ||
        oldDelegate.showWorkPoint != showWorkPoint ||
        oldDelegate.showProjection != showProjection ||
        oldDelegate.showWorkLabel != showWorkLabel ||
        oldDelegate.dragIndex != dragIndex ||
        oldDelegate.plot != plot ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.wellColor != wellColor ||
        oldDelegate.tooltipBackground != tooltipBackground ||
        oldDelegate.tooltipForeground != tooltipForeground;
  }
}

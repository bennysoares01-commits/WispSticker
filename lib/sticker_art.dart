import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'catalog.dart';

/// Desenha uma figurinha original: fundo gradiente arredondado,
/// simbolo do tema e a frase em destaque.
void drawSticker(Canvas canvas, Size size, StickerPack pack, int index) {
  final s = size.width;
  final rect = Offset.zero & size;
  final rrect = RRect.fromRectAndRadius(rect.deflate(s * 0.02), Radius.circular(s * 0.16));
  final grad = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: pack.colors,
  );
  canvas.drawRRect(rrect, Paint()..shader = grad.createShader(rect));
  // brilho
  canvas.drawCircle(Offset(s * 0.82, s * 0.16), s * 0.22,
      Paint()..color = Colors.white.withOpacity(0.18));
  canvas.drawCircle(Offset(s * 0.12, s * 0.88), s * 0.18,
      Paint()..color = Colors.black.withOpacity(0.14));
  _motif(canvas, s, pack.motif);
  final phrase = pack.phrases.isEmpty ? pack.name : pack.phrases[index % pack.phrases.length];
  final tp = TextPainter(
    text: TextSpan(
      text: phrase,
      style: TextStyle(
        color: Colors.white,
        fontSize: s * 0.105,
        fontWeight: FontWeight.w900,
        height: 1.05,
        shadows: const [Shadow(color: Colors.black54, blurRadius: 6, offset: Offset(2, 3))],
      ),
    ),
    textAlign: TextAlign.center,
    textDirection: TextDirection.ltr,
    maxLines: 3,
  )..layout(maxWidth: s * 0.86);
  tp.paint(canvas, Offset((s - tp.width) / 2, s * 0.70));
  final tag = TextPainter(
    text: TextSpan(
      text: 'WispSticker',
      style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: s * 0.045, fontWeight: FontWeight.w700),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tag.paint(canvas, Offset((s - tag.width) / 2, s * 0.93));
}

void _motif(Canvas canvas, double s, String motif) {
  final c = Offset(s * 0.5, s * 0.36);
  final white = Paint()..color = Colors.white.withOpacity(0.95);
  final line = Paint()
    ..color = Colors.white.withOpacity(0.95)
    ..style = PaintingStyle.stroke
    ..strokeWidth = s * 0.035
    ..strokeCap = StrokeCap.round;
  switch (motif) {
    case 'spiral':
      final p = Path();
      for (double t = 0; t < math.pi * 6; t += 0.15) {
        final r = s * 0.012 * t;
        final pt = Offset(c.dx + r * math.cos(t), c.dy + r * math.sin(t));
        t == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      canvas.drawPath(p, line);
      break;
    case 'wings':
      for (final dir in [-1.0, 1.0]) {
        for (int i = 0; i < 3; i++) {
          final p = Path()
            ..moveTo(c.dx, c.dy + s * 0.10)
            ..quadraticBezierTo(c.dx + dir * s * (0.16 + i * 0.07), c.dy - s * (0.16 - i * 0.03),
                c.dx + dir * s * (0.30 + i * 0.05), c.dy + s * (0.02 + i * 0.05));
          canvas.drawPath(p, line);
        }
      }
      canvas.drawCircle(c, s * 0.05, white);
      break;
    case 'hat':
      canvas.drawOval(Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.06), width: s * 0.62, height: s * 0.20), white);
      canvas.drawArc(Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.06), width: s * 0.40, height: s * 0.36), math.pi, math.pi, true, white);
      break;
    case 'mask':
      canvas.drawOval(Rect.fromCenter(center: c, width: s * 0.42, height: s * 0.52), white);
      final dark = Paint()..color = const Color(0xFF111827);
      canvas.drawOval(Rect.fromCenter(center: Offset(c.dx - s * 0.10, c.dy - s * 0.05), width: s * 0.10, height: s * 0.06), dark);
      canvas.drawOval(Rect.fromCenter(center: Offset(c.dx + s * 0.10, c.dy - s * 0.05), width: s * 0.10, height: s * 0.06), dark);
      canvas.drawArc(Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.10), width: s * 0.24, height: s * 0.16), 0.2, math.pi - 0.4, false,
          Paint()..color = const Color(0xFFDC2626)..style = PaintingStyle.stroke..strokeWidth = s * 0.03);
      break;
    case 'heart':
      final p = Path()
        ..moveTo(c.dx, c.dy + s * 0.22)
        ..cubicTo(c.dx - s * 0.34, c.dy - s * 0.02, c.dx - s * 0.18, c.dy - s * 0.28, c.dx, c.dy - s * 0.10)
        ..cubicTo(c.dx + s * 0.18, c.dy - s * 0.28, c.dx + s * 0.34, c.dy - s * 0.02, c.dx, c.dy + s * 0.22);
      canvas.drawPath(p, white);
      break;
    case 'bolt':
      final p = Path()
        ..moveTo(c.dx + s * 0.06, c.dy - s * 0.28)
        ..lineTo(c.dx - s * 0.16, c.dy + s * 0.04)
        ..lineTo(c.dx - s * 0.01, c.dy + s * 0.04)
        ..lineTo(c.dx - s * 0.06, c.dy + s * 0.28)
        ..lineTo(c.dx + s * 0.16, c.dy - s * 0.04)
        ..lineTo(c.dx + s * 0.01, c.dy - s * 0.04)
        ..close();
      canvas.drawPath(p, white);
      break;
    case 'moon':
      canvas.drawCircle(c, s * 0.24, white);
      canvas.drawCircle(Offset(c.dx + s * 0.12, c.dy - s * 0.08), s * 0.20,
          Paint()..color = Colors.black.withOpacity(0.0)..blendMode = BlendMode.clear);
      break;
    case 'fire':
      final p = Path()
        ..moveTo(c.dx, c.dy - s * 0.30)
        ..cubicTo(c.dx + s * 0.22, c.dy - s * 0.05, c.dx + s * 0.20, c.dy + s * 0.16, c.dx, c.dy + s * 0.26)
        ..cubicTo(c.dx - s * 0.20, c.dy + s * 0.16, c.dx - s * 0.22, c.dy - s * 0.05, c.dx, c.dy - s * 0.30);
      canvas.drawPath(p, white);
      break;
    case 'wave':
      for (int i = 0; i < 3; i++) {
        final p = Path()..moveTo(c.dx - s * 0.30, c.dy - s * 0.12 + i * s * 0.13);
        for (double x = -0.30; x <= 0.30; x += 0.05) {
          p.lineTo(c.dx + s * x, c.dy - s * 0.12 + i * s * 0.13 + math.sin(x * 18) * s * 0.035);
        }
        canvas.drawPath(p, line);
      }
      break;
    case 'crown':
      final p = Path()
        ..moveTo(c.dx - s * 0.26, c.dy + s * 0.16)
        ..lineTo(c.dx - s * 0.26, c.dy - s * 0.10)
        ..lineTo(c.dx - s * 0.10, c.dy + s * 0.02)
        ..lineTo(c.dx, c.dy - s * 0.22)
        ..lineTo(c.dx + s * 0.10, c.dy + s * 0.02)
        ..lineTo(c.dx + s * 0.26, c.dy - s * 0.10)
        ..lineTo(c.dx + s * 0.26, c.dy + s * 0.16)
        ..close();
      canvas.drawPath(p, white);
      break;
    case 'leaf':
      final p = Path()
        ..moveTo(c.dx - s * 0.20, c.dy + s * 0.22)
        ..cubicTo(c.dx - s * 0.22, c.dy - s * 0.20, c.dx + s * 0.10, c.dy - s * 0.28, c.dx + s * 0.24, c.dy - s * 0.24)
        ..cubicTo(c.dx + s * 0.22, c.dy + s * 0.14, c.dx - s * 0.02, c.dy + s * 0.24, c.dx - s * 0.20, c.dy + s * 0.22);
      canvas.drawPath(p, white);
      break;
    case 'sword':
      canvas.drawLine(Offset(c.dx - s * 0.20, c.dy + s * 0.24), Offset(c.dx + s * 0.20, c.dy - s * 0.24), line);
      canvas.drawLine(Offset(c.dx - s * 0.08, c.dy + s * 0.10), Offset(c.dx + s * 0.04, c.dy + s * 0.22), line);
      break;
    case 'cat':
      canvas.drawCircle(c, s * 0.24, white);
      for (final dir in [-1.0, 1.0]) {
        final p = Path()
          ..moveTo(c.dx + dir * s * 0.20, c.dy - s * 0.14)
          ..lineTo(c.dx + dir * s * 0.24, c.dy - s * 0.34)
          ..lineTo(c.dx + dir * s * 0.05, c.dy - s * 0.22)
          ..close();
        canvas.drawPath(p, white);
      }
      final dark = Paint()..color = const Color(0xFF111827);
      canvas.drawCircle(Offset(c.dx - s * 0.09, c.dy - s * 0.03), s * 0.025, dark);
      canvas.drawCircle(Offset(c.dx + s * 0.09, c.dy - s * 0.03), s * 0.025, dark);
      break;
    case 'smile':
      canvas.drawCircle(c, s * 0.26, white);
      final dark = Paint()..color = const Color(0xFF92400E);
      canvas.drawCircle(Offset(c.dx - s * 0.09, c.dy - s * 0.06), s * 0.03, dark);
      canvas.drawCircle(Offset(c.dx + s * 0.09, c.dy - s * 0.06), s * 0.03, dark);
      canvas.drawArc(Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.02), width: s * 0.30, height: s * 0.24), 0.3, math.pi - 0.6, false,
          Paint()..color = const Color(0xFF92400E)..style = PaintingStyle.stroke..strokeWidth = s * 0.03..strokeCap = StrokeCap.round);
      break;
    case 'paw':
      canvas.drawOval(Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.10), width: s * 0.34, height: s * 0.26), white);
      for (final o in const [Offset(-0.20, -0.08), Offset(-0.07, -0.18), Offset(0.07, -0.18), Offset(0.20, -0.08)]) {
        canvas.drawOval(
            Rect.fromCenter(center: Offset(c.dx + o.dx * s, c.dy + o.dy * s), width: s * 0.11, height: s * 0.15), white);
      }
      break;
    case 'star':
    default:
      final p = Path();
      for (int i = 0; i < 10; i++) {
        final r = i.isEven ? s * 0.28 : s * 0.13;
        final a = -math.pi / 2 + i * math.pi / 5;
        final pt = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
        i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      p.close();
      canvas.drawPath(p, white);
  }
}

class StickerPreview extends StatelessWidget {
  final StickerPack pack;
  final int index;
  const StickerPreview({super.key, required this.pack, required this.index});
  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _Painter(pack, index), child: const SizedBox.expand());
  }
}

class _Painter extends CustomPainter {
  final StickerPack pack;
  final int index;
  _Painter(this.pack, this.index);
  @override
  void paint(Canvas canvas, Size size) => drawSticker(canvas, size, pack, index);
  @override
  bool shouldRepaint(covariant _Painter old) => old.pack.id != pack.id || old.index != index;
}

/// Gera os bytes PNG 512x512 de uma figurinha desenhada.
Future<List<int>> renderStickerPng(StickerPack pack, int index) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  drawSticker(canvas, const Size(512, 512), pack, index);
  final img = await recorder.endRecording().toImage(512, 512);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

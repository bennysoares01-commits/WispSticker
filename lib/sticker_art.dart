import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'catalog.dart';

/// Arte reserva dos pacotes sem imagem: personagem anime original
/// desenhado pelo app, com expressao, contorno branco de figurinha
/// e NENHUMA frase escrita. Pacotes com imagens reais (painel do
/// dono / criar as proprias) usam as imagens, nao esta arte.
void drawSticker(Canvas canvas, Size size, StickerPack pack, int index) {
  final s = size.width;
  final ch = _Character.forPack(pack);
  final expr = index % 12;
  _splash(canvas, s, pack, index);
  if (ch.animal != null) {
    _drawAnimal(canvas, s, pack, ch, expr, index);
  } else {
    _drawHuman(canvas, s, pack, ch, expr, index);
  }
  _frontEffects(canvas, s, pack, expr, index);
}

// ---------------------------------------------------------------- base

const _ink = Color(0xFF1E2433);

Color _shade(Color c, double f) {
  int v(double x) => (x * 255 * f).clamp(0, 255).round();
  return Color.fromARGB((c.a * 255).round(), v(c.r), v(c.g), v(c.b));
}

Color _tint(Color c, double f) {
  int v(double x) => ((x + (1 - x) * f) * 255).clamp(0, 255).round();
  return Color.fromARGB((c.a * 255).round(), v(c.r), v(c.g), v(c.b));
}

Paint _fill(Color c) => Paint()..color = c;
Paint _line(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// Forma com contorno branco grosso de figurinha + linha fina escura.
void _shape(Canvas canvas, double s, Path path, Color color,
    {double white = 0.045, bool ink = true}) {
  if (white > 0) canvas.drawPath(path, _line(Colors.white, s * white));
  canvas.drawPath(path, _fill(color));
  if (ink) canvas.drawPath(path, _line(_ink.withOpacity(0.55), s * 0.008));
}

void _oval(Canvas canvas, double s, Rect rect, Color color,
    {double white = 0.045, bool ink = true}) {
  _shape(canvas, s, Path()..addOval(rect), color, white: white, ink: ink);
}

void _circle(Canvas canvas, double s, Offset c, double r, Color color,
    {double white = 0.045, bool ink = true}) {
  _oval(canvas, s, Rect.fromCircle(center: c, radius: r), color,
      white: white, ink: ink);
}

Path _poly(List<Offset> pts) {
  final p = Path()..moveTo(pts.first.dx, pts.first.dy);
  for (final pt in pts.skip(1)) {
    p.lineTo(pt.dx, pt.dy);
  }
  return p..close();
}

Offset _p(double s, double x, double y) => Offset(s * x, s * y);

/// Mancha colorida atras do personagem, com borda branca.
void _splash(Canvas canvas, double s, StickerPack pack, int index) {
  final c = _p(s, 0.5, 0.5);
  final path = Path();
  const bumps = 9;
  for (int i = 0; i <= bumps * 2; i++) {
    final a = i * math.pi / bumps + index * 0.12;
    final r = s * (i.isEven ? 0.455 : 0.415);
    final pt = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
    if (i == 0) {
      path.moveTo(pt.dx, pt.dy);
    } else {
      final pa = (i - 1) * math.pi / bumps + index * 0.12;
      final pr = s * ((i - 1).isEven ? 0.455 : 0.415);
      final prev = Offset(c.dx + pr * math.cos(pa), c.dy + pr * math.sin(pa));
      final mid = Offset((prev.dx + pt.dx) / 2, (prev.dy + pt.dy) / 2);
      final ctrl = Offset(c.dx + (mid.dx - c.dx) * 1.13, c.dy + (mid.dy - c.dy) * 1.13);
      path.quadraticBezierTo(ctrl.dx, ctrl.dy, pt.dx, pt.dy);
    }
  }
  path.close();
  canvas.drawPath(path, _line(Colors.white, s * 0.055));
  final grad = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: pack.colors.length >= 2 ? pack.colors : [pack.colors.first, pack.colors.first],
  );
  canvas.drawPath(path, Paint()..shader = grad.createShader(Offset.zero & Size(s, s)));
  // brilhos suaves dentro da mancha
  canvas.drawCircle(_p(s, 0.78, 0.18), s * 0.16, _fill(Colors.white.withOpacity(0.16)));
  canvas.drawCircle(_p(s, 0.16, 0.84), s * 0.13, _fill(Colors.black.withOpacity(0.12)));
  for (int i = 0; i < 5; i++) {
    final a = index * 1.3 + i * 1.26;
    _sparkle(canvas, s, Offset(s * (0.5 + 0.37 * math.cos(a)), s * (0.5 + 0.37 * math.sin(a))),
        s * 0.028, Colors.white.withOpacity(0.75));
  }
}

void _sparkle(Canvas canvas, double s, Offset c, double r, Color color) {
  final p = Path()
    ..moveTo(c.dx, c.dy - r * 1.8)
    ..quadraticBezierTo(c.dx, c.dy, c.dx + r * 1.8, c.dy)
    ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r * 1.8)
    ..quadraticBezierTo(c.dx, c.dy, c.dx - r * 1.8, c.dy)
    ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r * 1.8)
    ..close();
  canvas.drawPath(p, _fill(color));
}

Path _heartPath(Offset c, double r) {
  return Path()
    ..moveTo(c.dx, c.dy + r * 0.95)
    ..cubicTo(c.dx - r * 1.5, c.dy + r * 0.1, c.dx - r * 0.85, c.dy - r * 1.05, c.dx, c.dy - r * 0.35)
    ..cubicTo(c.dx + r * 0.85, c.dy - r * 1.05, c.dx + r * 1.5, c.dy + r * 0.1, c.dx, c.dy + r * 0.95)
    ..close();
}

void _star(Canvas canvas, double s, Offset c, double r, Color color) {
  final pts = <Offset>[];
  for (int i = 0; i < 10; i++) {
    final rr = i.isEven ? r : r * 0.48;
    final a = -math.pi / 2 + i * math.pi / 5;
    pts.add(Offset(c.dx + rr * math.cos(a), c.dy + rr * math.sin(a)));
  }
  _shape(canvas, s, _poly(pts), color, white: 0.03);
}

// ------------------------------------------------------------ personagem

class _Character {
  final Color hair;
  final int hairStyle; // 0 espetado 1 longo 2 maria-chiquinha 3 baguncado 4 chanel 5 rabo 6 cacheado 7 careca
  final Color skin;
  final Color iris;
  final String? animal; // cat panda bunny dog bird unicorn
  final Color fur;
  const _Character(this.hair, this.hairStyle, this.skin, this.iris,
      {this.animal, this.fur = Colors.white});

  factory _Character.forPack(StickerPack pack) {
    const skins = [Color(0xFFFFDFC4), Color(0xFFF1C27D), Color(0xFFE0AC69), Color(0xFFC68642), Color(0xFF8D5524)];
    const hairs = [
      Color(0xFF23232B), Color(0xFF5B3A29), Color(0xFFF2C14E), Color(0xFFEC4899),
      Color(0xFF3B82F6), Color(0xFF8B5CF6), Color(0xFFDC2626), Color(0xFF14B8A6),
      Color(0xFFF8FAFC), Color(0xFFF97316),
    ];
    var hash = 0;
    for (final u in pack.id.codeUnits) {
      hash = (hash * 31 + u) & 0x7fffffff;
    }
    final skin = skins[hash % skins.length];
    final iris = pack.colors.isNotEmpty ? _shade(pack.colors.last, 0.85) : const Color(0xFF374151);

    // visual conhecido de cada tema (cor/corte inspirados, arte original)
    const known = <String, List<Object>>{
      'naruto': [Color(0xFFF7D154), 0], 'boruto': [Color(0xFFF7D154), 0],
      'titan': [Color(0xFF4A3226), 3], 'onepiece': [Color(0xFF23232B), 3],
      'bleach': [Color(0xFFF97316), 0], 'dragon': [Color(0xFF23232B), 0],
      'demon': [Color(0xFF7F1D2D), 3], 'jujutsu': [Color(0xFFF8FAFC), 0],
      'hero': [Color(0xFF16A34A), 6], 'chainsaw': [Color(0xFFF2C14E), 3],
      'spy': [Color(0xFFF9A8D4), 1], 'tokyo': [Color(0xFFF2C14E), 4],
      'frieren': [Color(0xFFE5E7EB), 2], 'solo': [Color(0xFF23232B), 3],
      'haikyuu': [Color(0xFFF97316), 3], 'pokemon': [Color(0xFF23232B), 3],
      'sailor': [Color(0xFFF7D154), 2], 'blackclover': [Color(0xFF9CA3AF), 3],
      'fairytail': [Color(0xFFF472B6), 0], 'hunter': [Color(0xFF14532D), 0],
      'fullmetal': [Color(0xFFF2C14E), 5], 'deathnote': [Color(0xFF5B3A29), 3],
      'onepunch': [Color(0xFFFFDFC4), 7], 'mob': [Color(0xFF23232B), 4],
      'rezero': [Color(0xFFE5E7EB), 1], 'sao': [Color(0xFF23232B), 3],
      'overlord': [Color(0xFFE5E7EB), 4], 'shield': [Color(0xFF5B3A29), 3],
      'slime': [Color(0xFF38BDF8), 1], 'drstone': [Color(0xFF22C55E), 0],
      'vinland': [Color(0xFFF2C14E), 3], 'berserk': [Color(0xFF23232B), 3],
      'jojo': [Color(0xFF1E3A8A), 3], 'gintama': [Color(0xFFE5E7EB), 6],
      'espada': [Color(0xFF23232B), 5],
    };
    const animals = <String, List<Object>>{
      'gatinho': ['cat', Color(0xFFF59E0B)],
      'pandinhas': ['panda', Color(0xFFF8FAFC)],
      'coelhinhos': ['bunny', Color(0xFFFCE7F3)],
      'cachorrinhos': ['dog', Color(0xFFD9A066)],
      'passarinhos': ['bird', Color(0xFF38BDF8)],
      'unicornio': ['unicorn', Color(0xFFFCE7F3)],
    };
    final an = animals[pack.id];
    if (an != null) {
      return _Character(hairs[hash % hairs.length], hash % 7, skin, iris,
          animal: an[0] as String, fur: an[1] as Color);
    }
    final k = known[pack.id];
    if (k != null) return _Character(k[0] as Color, k[1] as int, skin, iris);
    return _Character(hairs[hash % hairs.length], hash % 7, skin, iris);
  }
}

void _drawHuman(Canvas canvas, double s, StickerPack pack, _Character ch, int expr, int index) {
  final outfit = pack.colors.isNotEmpty ? pack.colors.first : const Color(0xFF7C3AED);
  final outfit2 = pack.colors.length > 1 ? pack.colors[1] : _shade(outfit, 0.7);
  _behind(canvas, s, pack, ch);
  _arms(canvas, s, ch, outfit, expr, behind: true);
  // corpo: moletom/jaqueta
  final body = Path()
    ..moveTo(s * 0.32, s * 0.66)
    ..quadraticBezierTo(s * 0.5, s * 0.60, s * 0.68, s * 0.66)
    ..lineTo(s * 0.72, s * 0.90)
    ..quadraticBezierTo(s * 0.5, s * 0.95, s * 0.28, s * 0.90)
    ..close();
  _shape(canvas, s, body, outfit);
  // faixa central e gola
  final stripe = Path()
    ..moveTo(s * 0.455, s * 0.645)
    ..lineTo(s * 0.545, s * 0.645)
    ..lineTo(s * 0.565, s * 0.925)
    ..lineTo(s * 0.435, s * 0.925)
    ..close();
  canvas.drawPath(stripe, _fill(_tint(outfit2, 0.25)));
  canvas.drawPath(
      Path()
        ..moveTo(s * 0.42, s * 0.635)
        ..quadraticBezierTo(s * 0.5, s * 0.70, s * 0.58, s * 0.635)
        ..lineTo(s * 0.58, s * 0.675)
        ..quadraticBezierTo(s * 0.5, s * 0.735, s * 0.42, s * 0.675)
        ..close(),
      _fill(Colors.white));
  _emblem(canvas, s, pack, _p(s, 0.5, 0.80));
  // sapatinhos
  _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.40, 0.935), width: s * 0.17, height: s * 0.075), _shade(outfit2, 0.75));
  _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.60, 0.935), width: s * 0.17, height: s * 0.075), _shade(outfit2, 0.75));
  // pescoco e cabeca
  _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.635), width: s * 0.13, height: s * 0.11), _shade(ch.skin, 0.92), white: 0.03);
  _circle(canvas, s, _p(s, 0.255, 0.45), s * 0.045, ch.skin, white: 0.035);
  _circle(canvas, s, _p(s, 0.745, 0.45), s * 0.045, ch.skin, white: 0.035);
  if (pack.id == 'frieren') {
    // orelhas pontudas de elfa
    _shape(canvas, s, _poly([_p(s, 0.27, 0.40), _p(s, 0.10, 0.30), _p(s, 0.25, 0.50)]), ch.skin);
    _shape(canvas, s, _poly([_p(s, 0.73, 0.40), _p(s, 0.90, 0.30), _p(s, 0.75, 0.50)]), ch.skin);
  }
  _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.42), width: s * 0.52, height: s * 0.50), ch.skin);
  _hairFront(canvas, s, ch);
  _headAccessory(canvas, s, pack, ch, expr);
  _face(canvas, s, ch, expr, animal: false);
  _arms(canvas, s, ch, outfit, expr, behind: false);
  _prop(canvas, s, pack, expr);
}

void _behind(Canvas canvas, double s, StickerPack pack, _Character ch) {
  // cabelo longo / chiquinhas / rabo atras do corpo
  if (ch.hairStyle == 1) {
    final p = Path()
      ..moveTo(s * 0.27, s * 0.30)
      ..quadraticBezierTo(s * 0.20, s * 0.62, s * 0.25, s * 0.84)
      ..lineTo(s * 0.38, s * 0.80)
      ..lineTo(s * 0.38, s * 0.34)
      ..close();
    _shape(canvas, s, p, ch.hair);
    final p2 = Path()
      ..moveTo(s * 0.73, s * 0.30)
      ..quadraticBezierTo(s * 0.80, s * 0.62, s * 0.75, s * 0.84)
      ..lineTo(s * 0.62, s * 0.80)
      ..lineTo(s * 0.62, s * 0.34)
      ..close();
    _shape(canvas, s, p2, ch.hair);
  } else if (ch.hairStyle == 2) {
    for (final dir in [-1.0, 1.0]) {
      final p = Path()
        ..moveTo(s * (0.5 + dir * 0.20), s * 0.26)
        ..quadraticBezierTo(s * (0.5 + dir * 0.42), s * 0.42, s * (0.5 + dir * 0.36), s * 0.80)
        ..quadraticBezierTo(s * (0.5 + dir * 0.26), s * 0.62, s * (0.5 + dir * 0.24), s * 0.36)
        ..close();
      _shape(canvas, s, p, ch.hair);
      _circle(canvas, s, _p(s, 0.5 + dir * 0.21, 0.27), s * 0.038,
          pack.colors.isNotEmpty ? pack.colors.first : Colors.pink);
    }
  } else if (ch.hairStyle == 5) {
    final p = Path()
      ..moveTo(s * 0.66, s * 0.22)
      ..quadraticBezierTo(s * 0.88, s * 0.38, s * 0.80, s * 0.72)
      ..quadraticBezierTo(s * 0.72, s * 0.50, s * 0.62, s * 0.32)
      ..close();
    _shape(canvas, s, p, ch.hair);
  } else if (ch.hairStyle == 4) {
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.40), width: s * 0.60, height: s * 0.56), ch.hair);
  }
  // asas / katana / cauda conforme o tema
  if (pack.motif == 'wings' || pack.id == 'passarinhos') {
    for (final dir in [-1.0, 1.0]) {
      for (int i = 0; i < 3; i++) {
        final p = Path()
          ..moveTo(s * 0.5, s * (0.60 + i * 0.05))
          ..quadraticBezierTo(s * (0.5 + dir * (0.30 + i * 0.05)), s * (0.34 + i * 0.07),
              s * (0.5 + dir * 0.46), s * (0.52 + i * 0.09))
          ..quadraticBezierTo(s * (0.5 + dir * 0.28), s * (0.56 + i * 0.07), s * 0.5, s * (0.66 + i * 0.05))
          ..close();
        _shape(canvas, s, p, _tint(pack.colors.last, 0.45), white: 0.035);
      }
    }
  }
  if (pack.motif == 'sword') {
    canvas.drawLine(_p(s, 0.30, 0.86), _p(s, 0.78, 0.30), _line(Colors.white, s * 0.075));
    canvas.drawLine(_p(s, 0.30, 0.86), _p(s, 0.78, 0.30), _line(const Color(0xFF374151), s * 0.045));
    canvas.drawLine(_p(s, 0.70, 0.38), _p(s, 0.80, 0.28), _line(const Color(0xFFDC2626), s * 0.055));
  }
  if (pack.motif == 'cat') {
    final tail = Path()
      ..moveTo(s * 0.68, s * 0.88)
      ..quadraticBezierTo(s * 0.94, s * 0.86, s * 0.90, s * 0.62);
    canvas.drawPath(tail, _line(Colors.white, s * 0.085));
    canvas.drawPath(tail, _line(ch.hair, s * 0.05));
  }
}

void _hairFront(Canvas canvas, double s, _Character ch) {
  if (ch.hairStyle == 7) {
    canvas.drawArc(Rect.fromCenter(center: _p(s, 0.44, 0.30), width: s * 0.20, height: s * 0.12),
        math.pi * 1.05, math.pi * 0.55, false, _line(Colors.white.withOpacity(0.85), s * 0.022));
    return;
  }
  if (ch.hairStyle == 6) {
    // cacheado: bolinhas no topo
    for (int i = 0; i < 9; i++) {
      final a = math.pi + i * math.pi / 8;
      final c = Offset(s * 0.5 + s * 0.235 * math.cos(a), s * 0.40 + s * 0.235 * math.sin(a));
      _circle(canvas, s, c, s * 0.085, ch.hair, white: 0.03, ink: false);
    }
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.235), width: s * 0.42, height: s * 0.20), ch.hair, white: 0.03, ink: false);
    return;
  }
  // franja com pontas (espetado tem pontas maiores e mais altas)
  final spiky = ch.hairStyle == 0;
  final top = spiky ? 0.10 : 0.155;
  final pts = <Offset>[_p(s, 0.245, 0.42)];
  const spikes = 7;
  for (int i = 0; i <= spikes; i++) {
    final x = 0.245 + i * (0.51 / spikes);
    final peak = top + (i.isEven ? 0.0 : (spiky ? 0.085 : 0.045));
    pts.add(_p(s, x, peak + 0.06 * math.sin(i / spikes * math.pi) * -1 + 0.05));
    if (i < spikes) {
      pts.add(_p(s, x + 0.51 / spikes / 2, spiky ? 0.30 : 0.335));
    }
  }
  pts.add(_p(s, 0.755, 0.42));
  pts.add(_p(s, 0.72, 0.30));
  pts.add(_p(s, 0.28, 0.30));
  _shape(canvas, s, _poly(pts), ch.hair, white: 0.04);
  // brilho no cabelo
  canvas.drawArc(Rect.fromCenter(center: _p(s, 0.5, 0.30), width: s * 0.38, height: s * 0.26),
      math.pi * 1.15, math.pi * 0.5, false,
      _line(Colors.white.withOpacity(0.35), s * 0.025));
}

void _arms(Canvas canvas, double s, _Character ch, Color outfit, int expr, {required bool behind}) {
  // poses: 0/1/3/7 bracos abertos, 2/8 punho, 5 maos no rosto,
  // 9/10 bracos baixos, 11 os dois pra cima, resto acenando
  final up = expr == 11;
  final fist = expr == 2 || expr == 8;
  final cheeks = expr == 5;
  final down = expr == 9 || expr == 10;
  for (final dir in [-1.0, 1.0]) {
    final isLeft = dir < 0;
    if (behind != isLeft && !up) continue; // um atras, um na frente
    if (up && behind) continue;
    final shoulder = _p(s, 0.5 + dir * 0.185, 0.685);
    Offset hand;
    if (up) {
      hand = _p(s, 0.5 + dir * 0.34, 0.34);
    } else if (cheeks) {
      hand = _p(s, 0.5 + dir * 0.235, 0.53);
    } else if (fist && !isLeft) {
      hand = _p(s, 0.80, 0.52);
    } else if (down) {
      hand = _p(s, 0.5 + dir * 0.30, 0.86);
    } else if (!isLeft && expr % 3 == 0) {
      hand = _p(s, 0.84, 0.46); // acenando
    } else {
      hand = _p(s, 0.5 + dir * 0.345, 0.72);
    }
    final elbow = Offset((shoulder.dx + hand.dx) / 2 + dir * s * 0.03,
        (shoulder.dy + hand.dy) / 2 + s * 0.04);
    final arm = Path()
      ..moveTo(shoulder.dx, shoulder.dy)
      ..quadraticBezierTo(elbow.dx, elbow.dy, hand.dx, hand.dy);
    canvas.drawPath(arm, _line(Colors.white, s * 0.115));
    canvas.drawPath(arm, _line(outfit, s * 0.082));
    _circle(canvas, s, hand, s * 0.052, ch.skin, white: 0.035);
    if (fist && !isLeft) {
      canvas.drawArc(Rect.fromCircle(center: hand, radius: s * 0.03), 0, math.pi, false,
          _line(_ink.withOpacity(0.6), s * 0.012));
    }
  }
}

// ------------------------------------------------------------------ rosto

void _face(Canvas canvas, double s, _Character ch, int expr, {required bool animal}) {
  final eyeY = animal ? 0.42 : 0.435;
  _brows(canvas, s, ch, expr, eyeY);
  _eye(canvas, s, _p(s, 0.395, eyeY), expr, ch, left: true);
  _eye(canvas, s, _p(s, 0.605, eyeY), expr, ch, left: false);
  // narizinho
  if (!animal) {
    canvas.drawLine(_p(s, 0.5, 0.495), _p(s, 0.492, 0.515),
        _line(_shade(ch.skin, 0.72), s * 0.011));
  }
  _mouth(canvas, s, expr, animal: animal);
  // bochechas rosadas
  final blush = expr == 3 || expr == 7 || expr == 0 || expr == 6;
  final alpha = blush ? 0.55 : 0.28;
  for (final dir in [-1.0, 1.0]) {
    _oval(canvas, s,
        Rect.fromCenter(center: _p(s, 0.5 + dir * 0.175, 0.525), width: s * 0.11, height: s * 0.055),
        const Color(0xFFF472B6).withOpacity(alpha),
        white: 0, ink: false);
  }
}

void _brows(Canvas canvas, double s, _Character ch, int expr, double eyeY) {
  final color = _shade(ch.hair, 0.8);
  for (final dir in [-1.0, 1.0]) {
    final cx = 0.5 + dir * 0.105;
    final y = eyeY - 0.085;
    Path p;
    if (expr == 2 || expr == 8) {
      // bravas / determinadas, inclinadas pra dentro
      p = Path()
        ..moveTo(s * (cx - dir * 0.055), s * (y - 0.018))
        ..lineTo(s * (cx + dir * 0.055), s * (y + 0.022));
    } else if (expr == 4 || expr == 10) {
      p = Path()
        ..moveTo(s * (cx - dir * 0.055), s * (y + 0.015))
        ..lineTo(s * (cx + dir * 0.055), s * (y - 0.02));
    } else if (expr == 5 || expr == 11) {
      p = Path()
        ..moveTo(s * (cx - 0.055), s * (y - 0.01))
        ..quadraticBezierTo(s * cx, s * (y - 0.045), s * (cx + 0.055), s * (y - 0.01));
    } else {
      p = Path()
        ..moveTo(s * (cx - 0.055), s * y)
        ..quadraticBezierTo(s * cx, s * (y - 0.028), s * (cx + 0.055), s * y);
    }
    canvas.drawPath(p, _line(color, s * 0.018));
  }
}

void _eye(Canvas canvas, double s, Offset c, int expr, _Character ch, {required bool left}) {
  final dark = _line(_ink, s * 0.02);
  switch (expr) {
    case 1: // rindo: olho fechado em arco pra cima
    case 11:
      if (expr == 11) {
        _star(canvas, s, c, s * 0.055, const Color(0xFFF59E0B));
        return;
      }
      canvas.drawArc(Rect.fromCenter(center: c, width: s * 0.11, height: s * 0.09),
          math.pi * 1.08, math.pi * 0.84, false, dark);
      return;
    case 3: // apaixonado: coracao
      _shape(canvas, s, _heartPath(c, s * 0.052), const Color(0xFFEC4899), white: 0.025);
      return;
    case 4: // chorando: olho apertado
      final dir = left ? 1.0 : -1.0;
      canvas.drawLine(Offset(c.dx - s * 0.05, c.dy - s * 0.03),
          Offset(c.dx + dir * s * 0.01, c.dy + s * 0.01), dark);
      canvas.drawLine(Offset(c.dx - s * 0.05, c.dy + s * 0.045),
          Offset(c.dx + dir * s * 0.01, c.dy + s * 0.01), dark);
      return;
    case 6: // piscando um olho
      if (!left) {
        canvas.drawArc(Rect.fromCenter(center: c, width: s * 0.11, height: s * 0.08),
            math.pi * 0.12, math.pi * 0.76, false, dark);
        return;
      }
      break;
    case 9: // sonolento: fechado pra baixo
      canvas.drawArc(Rect.fromCenter(center: c, width: s * 0.11, height: s * 0.08),
          math.pi * 0.12, math.pi * 0.76, false, dark);
      return;
    case 7: // timido: olhar pra baixo, olho menor
      _oval(canvas, s, Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.015), width: s * 0.075, height: s * 0.085),
          Colors.white, white: 0, ink: false);
      _oval(canvas, s, Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.03), width: s * 0.055, height: s * 0.065),
          ch.iris, white: 0, ink: false);
      _circle(canvas, s, Offset(c.dx - s * 0.014, c.dy + s * 0.012), s * 0.013, Colors.white, white: 0, ink: false);
      canvas.drawArc(Rect.fromCenter(center: c, width: s * 0.095, height: s * 0.10),
          math.pi * 1.05, math.pi * 0.9, false, _line(_ink, s * 0.024));
      return;
  }
  // olho anime grande (feliz, bravo, surpreso, confiante, assustado, piscando aberto)
  final wide = expr == 5 || expr == 10;
  final w = wide ? 0.105 : 0.092;
  final h = wide ? 0.145 : 0.13;
  _oval(canvas, s, Rect.fromCenter(center: c, width: s * w, height: s * h), Colors.white, white: 0, ink: false);
  final irisC = Offset(c.dx, c.dy + (expr == 2 ? s * 0.008 : 0));
  _oval(canvas, s, Rect.fromCenter(center: irisC, width: s * w * 0.72, height: s * h * 0.78),
      expr == 2 ? const Color(0xFFDC2626) : ch.iris, white: 0, ink: false);
  _oval(canvas, s, Rect.fromCenter(center: irisC, width: s * w * 0.36, height: s * h * 0.42),
      _ink, white: 0, ink: false);
  _circle(canvas, s, Offset(c.dx - s * 0.016, c.dy - s * 0.028), s * 0.016, Colors.white, white: 0, ink: false);
  _circle(canvas, s, Offset(c.dx + s * 0.018, c.dy + s * 0.026), s * 0.009, Colors.white.withOpacity(0.9), white: 0, ink: false);
  // cilios grossos em cima
  canvas.drawArc(Rect.fromCenter(center: c, width: s * (w + 0.018), height: s * (h + 0.018)),
      math.pi * 1.02, math.pi * 0.96, false, _line(_ink, s * 0.026));
  final dir = left ? -1.0 : 1.0;
  canvas.drawLine(Offset(c.dx + dir * s * w * 0.52, c.dy - s * h * 0.30),
      Offset(c.dx + dir * s * w * 0.72, c.dy - s * h * 0.44), _line(_ink, s * 0.018));
}

void _mouth(Canvas canvas, double s, int expr, {required bool animal}) {
  final c = _p(s, 0.5, animal ? 0.545 : 0.555);
  final dark = _line(const Color(0xFF7C2D3E), s * 0.018);
  switch (expr) {
    case 0: // feliz aberto
    case 3:
    case 11:
      final p = Path()
        ..moveTo(c.dx - s * 0.055, c.dy - s * 0.01)
        ..quadraticBezierTo(c.dx, c.dy + s * 0.085, c.dx + s * 0.055, c.dy - s * 0.01)
        ..quadraticBezierTo(c.dx, c.dy + s * 0.018, c.dx - s * 0.055, c.dy - s * 0.01)
        ..close();
      canvas.drawPath(p, _fill(const Color(0xFF7C2D3E)));
      _oval(canvas, s, Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.035), width: s * 0.06, height: s * 0.035),
          const Color(0xFFF472B6), white: 0, ink: false);
      break;
    case 1: // gargalhada
      final p = Path()
        ..moveTo(c.dx - s * 0.07, c.dy - s * 0.015)
        ..quadraticBezierTo(c.dx, c.dy + s * 0.13, c.dx + s * 0.07, c.dy - s * 0.015)
        ..close();
      canvas.drawPath(p, _fill(const Color(0xFF7C2D3E)));
      _oval(canvas, s, Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.055), width: s * 0.085, height: s * 0.05),
          const Color(0xFFF472B6), white: 0, ink: false);
      canvas.drawRect(Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.008), width: s * 0.11, height: s * 0.028),
          _fill(Colors.white));
      break;
    case 2: // bravo: zig-zag
      final p = Path()..moveTo(c.dx - s * 0.055, c.dy + s * 0.02);
      for (int i = 1; i <= 4; i++) {
        p.lineTo(c.dx - s * 0.055 + i * s * 0.0275, c.dy + (i.isOdd ? -s * 0.012 : s * 0.02));
      }
      canvas.drawPath(p, dark);
      break;
    case 4: // chorando: boquinha tremendo
    case 10:
      final p = Path()..moveTo(c.dx - s * 0.045, c.dy + s * 0.015);
      for (double x = -0.045; x <= 0.045; x += 0.015) {
        p.lineTo(c.dx + s * x, c.dy + s * 0.015 + math.sin(x * 160) * s * 0.012);
      }
      canvas.drawPath(p, dark);
      break;
    case 5: // surpreso: O
      _oval(canvas, s, Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.02), width: s * 0.055, height: s * 0.075),
          const Color(0xFF7C2D3E), white: 0, ink: false);
      break;
    case 6: // linguinha de fora
      canvas.drawArc(Rect.fromCenter(center: c, width: s * 0.10, height: s * 0.07),
          math.pi * 0.15, math.pi * 0.7, false, dark);
      final tongue = Path()
        ..moveTo(c.dx + s * 0.005, c.dy + s * 0.022)
        ..lineTo(c.dx + s * 0.05, c.dy + s * 0.022)
        ..quadraticBezierTo(c.dx + s * 0.055, c.dy + s * 0.085, c.dx + s * 0.028, c.dy + s * 0.085)
        ..quadraticBezierTo(c.dx + s * 0.005, c.dy + s * 0.08, c.dx + s * 0.005, c.dy + s * 0.022)
        ..close();
      _shape(canvas, s, tongue, const Color(0xFFF472B6), white: 0.025);
      break;
    case 7: // timido: sorrisinho
      canvas.drawArc(Rect.fromCenter(center: c, width: s * 0.07, height: s * 0.05),
          math.pi * 0.2, math.pi * 0.6, false, dark);
      break;
    case 8: // confiante: sorriso de dentes
      final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.015), width: s * 0.13, height: s * 0.055),
          Radius.circular(s * 0.025));
      canvas.drawRRect(rect, _fill(Colors.white));
      canvas.drawRRect(rect, _line(const Color(0xFF7C2D3E), s * 0.014));
      canvas.drawLine(Offset(c.dx - s * 0.065, c.dy + s * 0.015),
          Offset(c.dx + s * 0.065, c.dy + s * 0.015), _line(const Color(0xFF7C2D3E), s * 0.008));
      break;
    case 9: // bocejo
      _oval(canvas, s, Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.025), width: s * 0.07, height: s * 0.085),
          const Color(0xFF7C2D3E), white: 0, ink: false);
      _oval(canvas, s, Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.05), width: s * 0.045, height: s * 0.04),
          const Color(0xFFF472B6), white: 0, ink: false);
      break;
    default:
      canvas.drawArc(Rect.fromCenter(center: c, width: s * 0.10, height: s * 0.07),
          math.pi * 0.15, math.pi * 0.7, false, dark);
  }
  if (animal) {
    // focinho
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.50), width: s * 0.055, height: s * 0.04),
        const Color(0xFF374151), white: 0, ink: false);
  }
}

// ------------------------------------------------------- acessorios/props

void _emblem(Canvas canvas, double s, StickerPack pack, Offset c) {
  _circle(canvas, s, c, s * 0.052, Colors.white, white: 0.02);
  _motifMini(canvas, s, pack.motif, c, s * 0.038,
      pack.colors.length > 1 ? pack.colors[1] : pack.colors.first);
}

void _motifMini(Canvas canvas, double s, String motif, Offset c, double r, Color color) {
  switch (motif) {
    case 'heart':
      canvas.drawPath(_heartPath(c, r * 0.85), _fill(color));
      break;
    case 'bolt':
      canvas.drawPath(
          _poly([
            Offset(c.dx + r * 0.25, c.dy - r),
            Offset(c.dx - r * 0.55, c.dy + r * 0.15),
            Offset(c.dx - r * 0.05, c.dy + r * 0.15),
            Offset(c.dx - r * 0.25, c.dy + r),
            Offset(c.dx + r * 0.55, c.dy - r * 0.15),
            Offset(c.dx + r * 0.05, c.dy - r * 0.15),
          ]),
          _fill(color));
      break;
    case 'moon':
      final outer = Path()..addOval(Rect.fromCircle(center: c, radius: r));
      final cut = Path()..addOval(Rect.fromCircle(center: Offset(c.dx + r * 0.45, c.dy - r * 0.3), radius: r * 0.85));
      canvas.drawPath(Path.combine(PathOperation.difference, outer, cut), _fill(color));
      break;
    case 'spiral':
      final p = Path();
      for (double t = 0; t < math.pi * 5; t += 0.2) {
        final rr = r * 0.07 * t;
        final pt = Offset(c.dx + rr * math.cos(t), c.dy + rr * math.sin(t));
        if (t == 0) {
          p.moveTo(pt.dx, pt.dy);
        } else {
          p.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(p, _line(color, s * 0.014));
      break;
    case 'fire':
      final p = Path()
        ..moveTo(c.dx, c.dy - r)
        ..cubicTo(c.dx + r * 0.8, c.dy - r * 0.1, c.dx + r * 0.65, c.dy + r * 0.7, c.dx, c.dy + r)
        ..cubicTo(c.dx - r * 0.65, c.dy + r * 0.7, c.dx - r * 0.8, c.dy - r * 0.1, c.dx, c.dy - r)
        ..close();
      canvas.drawPath(p, _fill(color));
      break;
    case 'leaf':
      final p = Path()
        ..moveTo(c.dx - r * 0.7, c.dy + r * 0.8)
        ..cubicTo(c.dx - r * 0.8, c.dy - r * 0.6, c.dx + r * 0.3, c.dy - r, c.dx + r * 0.85, c.dy - r * 0.85)
        ..cubicTo(c.dx + r * 0.8, c.dy + r * 0.5, c.dx - r * 0.1, c.dy + r * 0.85, c.dx - r * 0.7, c.dy + r * 0.8)
        ..close();
      canvas.drawPath(p, _fill(color));
      break;
    case 'crown':
      canvas.drawPath(
          _poly([
            Offset(c.dx - r, c.dy + r * 0.65), Offset(c.dx - r, c.dy - r * 0.4),
            Offset(c.dx - r * 0.4, c.dy + r * 0.1), Offset(c.dx, c.dy - r * 0.85),
            Offset(c.dx + r * 0.4, c.dy + r * 0.1), Offset(c.dx + r, c.dy - r * 0.4),
            Offset(c.dx + r, c.dy + r * 0.65),
          ]),
          _fill(color));
      break;
    case 'paw':
      _oval(canvas, s, Rect.fromCenter(center: Offset(c.dx, c.dy + r * 0.35), width: r * 1.25, height: r * 0.95),
          color, white: 0, ink: false);
      for (final o in const [Offset(-0.75, -0.3), Offset(-0.28, -0.65), Offset(0.28, -0.65), Offset(0.75, -0.3)]) {
        _oval(canvas, s,
            Rect.fromCenter(center: Offset(c.dx + o.dx * r, c.dy + o.dy * r), width: r * 0.42, height: r * 0.55),
            color, white: 0, ink: false);
      }
      break;
    case 'wave':
      for (int i = 0; i < 2; i++) {
        final p = Path()..moveTo(c.dx - r, c.dy - r * 0.35 + i * r * 0.65);
        for (double x = -1; x <= 1; x += 0.2) {
          p.lineTo(c.dx + r * x, c.dy - r * 0.35 + i * r * 0.65 + math.sin(x * 4.5) * r * 0.22);
        }
        canvas.drawPath(p, _line(color, s * 0.016));
      }
      break;
    default:
      _star(canvas, s, c, r, color);
  }
}

void _headAccessory(Canvas canvas, double s, StickerPack pack, _Character ch, int expr) {
  final id = pack.id;
  // meses e datas primeiro
  if (id == 'dezembro') {
    _shape(canvas, s, _poly([_p(s, 0.30, 0.24), _p(s, 0.66, 0.10), _p(s, 0.74, 0.26), _p(s, 0.38, 0.30)]),
        const Color(0xFFDC2626));
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.275), width: s * 0.46, height: s * 0.085), Colors.white);
    _circle(canvas, s, _p(s, 0.72, 0.27), s * 0.05, Colors.white);
    return;
  }
  if (id == 'outubro') {
    _shape(canvas, s, _poly([_p(s, 0.36, 0.26), _p(s, 0.56, 0.03), _p(s, 0.64, 0.26)]),
        const Color(0xFF312E81));
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.27), width: s * 0.58, height: s * 0.075),
        const Color(0xFF312E81));
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.255), width: s * 0.30, height: s * 0.05),
        const Color(0xFFF97316), white: 0, ink: false);
    return;
  }
  if (id == 'junho' || pack.motif == 'hat') {
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.27), width: s * 0.66, height: s * 0.13),
        const Color(0xFFF2C14E));
    canvas.drawArc(Rect.fromCenter(center: _p(s, 0.5, 0.27), width: s * 0.42, height: s * 0.34),
        math.pi, math.pi, true, _fill(const Color(0xFFF7D154)));
    canvas.drawArc(Rect.fromCenter(center: _p(s, 0.5, 0.27), width: s * 0.42, height: s * 0.34),
        math.pi, math.pi, false, _line(Colors.white, s * 0.035));
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.265), width: s * 0.44, height: s * 0.06),
        pack.colors.first, white: 0, ink: false);
    return;
  }
  if (id == 'julho') {
    canvas.drawArc(Rect.fromCenter(center: _p(s, 0.5, 0.30), width: s * 0.54, height: s * 0.42),
        math.pi, math.pi, true, _fill(const Color(0xFF2563EB)));
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.285), width: s * 0.56, height: s * 0.085),
        const Color(0xFF38BDF8));
    _circle(canvas, s, _p(s, 0.5, 0.10), s * 0.045, Colors.white);
    return;
  }
  if (id == 'abril') {
    for (final dir in [-1.0, 1.0]) {
      _oval(canvas, s,
          Rect.fromCenter(center: _p(s, 0.5 + dir * 0.14, 0.13), width: s * 0.11, height: s * 0.30),
          Colors.white);
      _oval(canvas, s,
          Rect.fromCenter(center: _p(s, 0.5 + dir * 0.14, 0.145), width: s * 0.055, height: s * 0.20),
          const Color(0xFFF9A8D4), white: 0, ink: false);
    }
    return;
  }
  if (id == 'fevereiro') {
    // mascara de carnaval na testa
    final p = Path()
      ..moveTo(s * 0.30, s * 0.30)
      ..quadraticBezierTo(s * 0.5, s * 0.20, s * 0.70, s * 0.30)
      ..quadraticBezierTo(s * 0.5, s * 0.37, s * 0.30, s * 0.30)
      ..close();
    _shape(canvas, s, p, const Color(0xFF7C3AED));
    _star(canvas, s, _p(s, 0.5, 0.285), s * 0.035, const Color(0xFFFACC15));
    return;
  }
  if (id == 'maio' || id == 'setembro') {
    for (int i = 0; i < 5; i++) {
      final x = 0.33 + i * 0.085;
      final y = 0.235 - math.sin(i / 4 * math.pi) * 0.045;
      _flower(canvas, s, _p(s, x, y), s * 0.035,
          i.isEven ? const Color(0xFFEC4899) : const Color(0xFFFACC15));
    }
    return;
  }
  if (pack.motif == 'spiral') {
    // faixa ninja com placa de metal
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.285), width: s * 0.54, height: s * 0.10),
        pack.colors.first);
    final plate = RRect.fromRectAndRadius(
        Rect.fromCenter(center: _p(s, 0.5, 0.285), width: s * 0.24, height: s * 0.085),
        Radius.circular(s * 0.03));
    canvas.drawRRect(plate, _fill(const Color(0xFFD1D5DB)));
    canvas.drawRRect(plate, _line(_ink.withOpacity(0.5), s * 0.008));
    _motifMini(canvas, s, 'spiral', _p(s, 0.5, 0.285), s * 0.032, const Color(0xFF374151));
    return;
  }
  if (id == 'pokemon' || pack.motif == 'smile') {
    // bone
    canvas.drawArc(Rect.fromCenter(center: _p(s, 0.5, 0.30), width: s * 0.52, height: s * 0.40),
        math.pi, math.pi, true, _fill(const Color(0xFFDC2626)));
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.295), width: s * 0.60, height: s * 0.07),
        Colors.white);
    _circle(canvas, s, _p(s, 0.5, 0.225), s * 0.045, Colors.white, white: 0.02);
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.225), width: s * 0.09, height: s * 0.045),
        const Color(0xFFDC2626), white: 0, ink: false);
    return;
  }
  if (pack.motif == 'mask') {
    // mascara branca de lado na cabeca
    final c = _p(s, 0.72, 0.28);
    _oval(canvas, s, Rect.fromCenter(center: c, width: s * 0.20, height: s * 0.26), Colors.white);
    _oval(canvas, s, Rect.fromCenter(center: Offset(c.dx - s * 0.04, c.dy - s * 0.03), width: s * 0.045, height: s * 0.03),
        _ink, white: 0, ink: false);
    _oval(canvas, s, Rect.fromCenter(center: Offset(c.dx + s * 0.04, c.dy - s * 0.03), width: s * 0.045, height: s * 0.03),
        _ink, white: 0, ink: false);
    canvas.drawArc(Rect.fromCenter(center: Offset(c.dx, c.dy + s * 0.05), width: s * 0.11, height: s * 0.08),
        0.2, math.pi - 0.4, false, _line(const Color(0xFFDC2626), s * 0.016));
    return;
  }
  if (pack.motif == 'crown') {
    _motifMini(canvas, s, 'crown', _p(s, 0.5, 0.17), s * 0.11, const Color(0xFFFACC15));
    _circle(canvas, s, _p(s, 0.5, 0.185), s * 0.022, const Color(0xFFEC4899), white: 0.015);
    return;
  }
  if (pack.motif == 'cat' || pack.motif == 'paw') {
    for (final dir in [-1.0, 1.0]) {
      _shape(canvas, s,
          _poly([_p(s, 0.5 + dir * 0.10, 0.24), _p(s, 0.5 + dir * 0.24, 0.06), _p(s, 0.5 + dir * 0.27, 0.27)]),
          ch.hair);
      _shape(canvas, s,
          _poly([_p(s, 0.5 + dir * 0.16, 0.22), _p(s, 0.5 + dir * 0.23, 0.12), _p(s, 0.5 + dir * 0.24, 0.24)]),
          const Color(0xFFF9A8D4), white: 0.02, ink: false);
    }
    return;
  }
  if (id == 'jujutsu') {
    // venda levantada na testa
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.27), width: s * 0.54, height: s * 0.10),
        const Color(0xFF111827));
    return;
  }
  if (id == 'sailor') {
    _shape(canvas, s, _poly([_p(s, 0.42, 0.30), _p(s, 0.5, 0.24), _p(s, 0.58, 0.30), _p(s, 0.5, 0.33)]),
        const Color(0xFFFACC15));
    _circle(canvas, s, _p(s, 0.5, 0.285), s * 0.02, const Color(0xFFEC4899), white: 0.012);
    return;
  }
  // presilha do tema
  final pin = _p(s, 0.71, 0.30);
  _circle(canvas, s, pin, s * 0.052, Colors.white, white: 0.025);
  _motifMini(canvas, s, pack.motif, pin, s * 0.036, pack.colors.first);
}

void _flower(Canvas canvas, double s, Offset c, double r, Color color) {
  for (int i = 0; i < 5; i++) {
    final a = i * math.pi * 2 / 5;
    _circle(canvas, s, Offset(c.dx + r * 0.75 * math.cos(a), c.dy + r * 0.75 * math.sin(a)),
        r * 0.62, color, white: 0.02, ink: false);
  }
  _circle(canvas, s, c, r * 0.45, const Color(0xFFFACC15), white: 0.015, ink: false);
}

void _prop(Canvas canvas, double s, StickerPack pack, int expr) {
  final id = pack.id;
  final c = _p(s, 0.82, 0.84);
  if (id == 'futebol' || id == 'torcida' || id == 'futgame' || id == 'haikyuu') {
    _circle(canvas, s, c, s * 0.105, Colors.white);
    _shape(canvas, s,
        _poly(List.generate(5, (i) {
          final a = -math.pi / 2 + i * math.pi * 2 / 5;
          return Offset(c.dx + s * 0.042 * math.cos(a), c.dy + s * 0.042 * math.sin(a));
        })),
        _ink, white: 0, ink: false);
    for (int i = 0; i < 5; i++) {
      final a = -math.pi / 2 + i * math.pi * 2 / 5;
      canvas.drawLine(Offset(c.dx + s * 0.042 * math.cos(a), c.dy + s * 0.042 * math.sin(a)),
          Offset(c.dx + s * 0.10 * math.cos(a), c.dy + s * 0.10 * math.sin(a)),
          _line(_ink.withOpacity(0.7), s * 0.01));
    }
  } else if (id == 'musica' || id == 'poprock') {
    // fone de ouvido
    canvas.drawArc(Rect.fromCenter(center: _p(s, 0.5, 0.42), width: s * 0.60, height: s * 0.58),
        math.pi * 1.02, math.pi * 0.96, false, _line(Colors.white, s * 0.075));
    canvas.drawArc(Rect.fromCenter(center: _p(s, 0.5, 0.42), width: s * 0.60, height: s * 0.58),
        math.pi * 1.02, math.pi * 0.96, false, _line(const Color(0xFF312E81), s * 0.045));
    for (final dir in [-1.0, 1.0]) {
      final r = RRect.fromRectAndRadius(
          Rect.fromCenter(center: _p(s, 0.5 + dir * 0.285, 0.46), width: s * 0.10, height: s * 0.17),
          Radius.circular(s * 0.045));
      canvas.drawRRect(r, _line(Colors.white, s * 0.04));
      canvas.drawRRect(r, _fill(const Color(0xFFEC4899)));
    }
    _musicNote(canvas, s, _p(s, 0.86, 0.30), s * 0.05, const Color(0xFF7C3AED));
    _musicNote(canvas, s, _p(s, 0.13, 0.24), s * 0.04, const Color(0xFFEC4899));
  } else if (id == 'game' || id == 'battleroyale') {
    final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: s * 0.27, height: s * 0.16), Radius.circular(s * 0.07));
    canvas.drawRRect(r, _line(Colors.white, s * 0.045));
    canvas.drawRRect(r, _fill(const Color(0xFF312E81)));
    _circle(canvas, s, Offset(c.dx - s * 0.07, c.dy), s * 0.028, Colors.white, white: 0, ink: false);
    _circle(canvas, s, Offset(c.dx + s * 0.075, c.dy - s * 0.03), s * 0.02, const Color(0xFFEC4899), white: 0, ink: false);
    _circle(canvas, s, Offset(c.dx + s * 0.105, c.dy + s * 0.02), s * 0.02, const Color(0xFF38BDF8), white: 0, ink: false);
  } else if (id == 'pizza') {
    _shape(canvas, s, _poly([_p(s, 0.70, 0.74), _p(s, 0.95, 0.74), _p(s, 0.825, 0.97)]),
        const Color(0xFFFACC15));
    canvas.drawArc(Rect.fromCenter(center: _p(s, 0.825, 0.74), width: s * 0.27, height: s * 0.10),
        math.pi, math.pi, false, _line(const Color(0xFFD97706), s * 0.045));
    for (final o in const [Offset(0.79, 0.80), Offset(0.87, 0.79), Offset(0.825, 0.88)]) {
      _circle(canvas, s, _p(s, o.dx, o.dy), s * 0.026, const Color(0xFFDC2626), white: 0.012, ink: false);
    }
  } else if (id == 'acai' || id == 'docinhos') {
    _shape(canvas, s, _poly([_p(s, 0.73, 0.76), _p(s, 0.92, 0.76), _p(s, 0.885, 0.95), _p(s, 0.765, 0.95)]),
        const Color(0xFF7C3AED));
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.825, 0.755), width: s * 0.21, height: s * 0.06),
        const Color(0xFF5B21B6));
    _circle(canvas, s, _p(s, 0.79, 0.72), s * 0.032, const Color(0xFFEC4899), white: 0.02);
    _circle(canvas, s, _p(s, 0.86, 0.715), s * 0.028, const Color(0xFFDC2626), white: 0.02);
    canvas.drawLine(_p(s, 0.87, 0.75), _p(s, 0.93, 0.63), _line(Colors.white, s * 0.045));
    canvas.drawLine(_p(s, 0.87, 0.75), _p(s, 0.93, 0.63), _line(const Color(0xFFEC4899), s * 0.025));
  } else if (id == 'academia') {
    canvas.drawLine(_p(s, 0.72, 0.86), _p(s, 0.93, 0.86), _line(Colors.white, s * 0.07));
    canvas.drawLine(_p(s, 0.72, 0.86), _p(s, 0.93, 0.86), _line(const Color(0xFF374151), s * 0.035));
    for (final x in [0.725, 0.765, 0.885, 0.925]) {
      final r = RRect.fromRectAndRadius(
          Rect.fromCenter(center: _p(s, x, 0.86), width: s * 0.045, height: s * (x == 0.765 || x == 0.885 ? 0.17 : 0.13)),
          Radius.circular(s * 0.02));
      canvas.drawRRect(r, _line(Colors.white, s * 0.03));
      canvas.drawRRect(r, _fill(const Color(0xFF111827)));
    }
  } else if (id == 'escola' || id == 'prova') {
    final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: s * 0.20, height: s * 0.26), Radius.circular(s * 0.03));
    canvas.drawRRect(r, _line(Colors.white, s * 0.045));
    canvas.drawRRect(r, _fill(const Color(0xFF2563EB)));
    canvas.drawRect(Rect.fromCenter(center: Offset(c.dx, c.dy - s * 0.05), width: s * 0.13, height: s * 0.09),
        _fill(Colors.white));
    _star(canvas, s, Offset(c.dx, c.dy + s * 0.06), s * 0.04, const Color(0xFFFACC15));
  } else if (id == 'aniversario' || id == 'parabens') {
    _shape(canvas, s, _poly([_p(s, 0.72, 0.84), _p(s, 0.94, 0.84), _p(s, 0.94, 0.95), _p(s, 0.72, 0.95)]),
        const Color(0xFFEC4899));
    _shape(canvas, s, _poly([_p(s, 0.75, 0.74), _p(s, 0.91, 0.74), _p(s, 0.91, 0.84), _p(s, 0.75, 0.84)]),
        Colors.white);
    canvas.drawLine(_p(s, 0.83, 0.74), _p(s, 0.83, 0.65), _line(const Color(0xFF38BDF8), s * 0.02));
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.83, 0.615), width: s * 0.035, height: s * 0.06),
        const Color(0xFFF59E0B), white: 0.015, ink: false);
  } else if (id == 'janeiro' || id == 'ferias') {
    _circle(canvas, s, _p(s, 0.85, 0.20), s * 0.07, const Color(0xFFFACC15));
    for (int i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      canvas.drawLine(
          Offset(s * 0.85 + s * 0.09 * math.cos(a), s * 0.20 + s * 0.09 * math.sin(a)),
          Offset(s * 0.85 + s * 0.125 * math.cos(a), s * 0.20 + s * 0.125 * math.sin(a)),
          _line(const Color(0xFFF59E0B), s * 0.02));
    }
  }
}

void _musicNote(Canvas canvas, double s, Offset c, double r, Color color) {
  _oval(canvas, s, Rect.fromCenter(center: c, width: r * 1.5, height: r * 1.1), color, white: 0.025);
  canvas.drawLine(Offset(c.dx + r * 0.7, c.dy), Offset(c.dx + r * 0.7, c.dy - r * 2.4),
      _line(Colors.white, s * 0.04));
  canvas.drawLine(Offset(c.dx + r * 0.7, c.dy), Offset(c.dx + r * 0.7, c.dy - r * 2.4),
      _line(color, s * 0.022));
  final flag = Path()
    ..moveTo(c.dx + r * 0.7, c.dy - r * 2.4)
    ..quadraticBezierTo(c.dx + r * 1.9, c.dy - r * 2.0, c.dx + r * 1.6, c.dy - r * 1.1)
    ..quadraticBezierTo(c.dx + r * 1.2, c.dy - r * 1.7, c.dx + r * 0.7, c.dy - r * 1.7)
    ..close();
  _shape(canvas, s, flag, color, white: 0.025);
}

// ----------------------------------------------------------------- animal

void _drawAnimal(Canvas canvas, double s, StickerPack pack, _Character ch, int expr, int index) {
  final fur = ch.fur;
  final dark = _shade(fur, 0.72);
  // corpo
  _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.80), width: s * 0.44, height: s * 0.36), fur);
  _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.83), width: s * 0.27, height: s * 0.24),
      Colors.white.withOpacity(0.92), white: 0, ink: false);
  // patinhas
  for (final dir in [-1.0, 1.0]) {
    final up = expr == 11;
    final paw = _p(s, 0.5 + dir * 0.30, up ? 0.52 : 0.78);
    canvas.drawLine(_p(s, 0.5 + dir * 0.17, 0.76), paw, _line(Colors.white, s * 0.105));
    canvas.drawLine(_p(s, 0.5 + dir * 0.17, 0.76), paw, _line(fur, s * 0.07));
    _circle(canvas, s, paw, s * 0.055, fur, white: 0.035);
    _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5 + dir * 0.13, 0.95), width: s * 0.16, height: s * 0.07), dark);
  }
  // orelhas / crista
  switch (ch.animal) {
    case 'cat':
    case 'unicorn':
      for (final dir in [-1.0, 1.0]) {
        _shape(canvas, s,
            _poly([_p(s, 0.5 + dir * 0.10, 0.26), _p(s, 0.5 + dir * 0.25, 0.07), _p(s, 0.5 + dir * 0.28, 0.29)]),
            fur);
        _shape(canvas, s,
            _poly([_p(s, 0.5 + dir * 0.16, 0.24), _p(s, 0.5 + dir * 0.24, 0.13), _p(s, 0.5 + dir * 0.25, 0.26)]),
            const Color(0xFFF9A8D4), white: 0.02, ink: false);
      }
      if (ch.animal == 'unicorn') {
        _shape(canvas, s, _poly([_p(s, 0.465, 0.24), _p(s, 0.5, 0.02), _p(s, 0.535, 0.24)]),
            const Color(0xFFFACC15));
        // crina colorida
        for (int i = 0; i < 4; i++) {
          _circle(canvas, s, _p(s, 0.70 + i * 0.015, 0.30 + i * 0.11), s * 0.07,
              [const Color(0xFFEC4899), const Color(0xFF38BDF8), const Color(0xFFA78BFA), const Color(0xFFFACC15)][i],
              white: 0.03, ink: false);
        }
      }
      break;
    case 'panda':
    case 'dog':
      for (final dir in [-1.0, 1.0]) {
        _circle(canvas, s, _p(s, 0.5 + dir * 0.21, 0.22), s * 0.095,
            ch.animal == 'panda' ? _ink : dark);
        if (ch.animal == 'dog') {
          _oval(canvas, s,
              Rect.fromCenter(center: _p(s, 0.5 + dir * 0.27, 0.40), width: s * 0.13, height: s * 0.30), dark);
        }
      }
      break;
    case 'bunny':
      for (final dir in [-1.0, 1.0]) {
        _oval(canvas, s,
            Rect.fromCenter(center: _p(s, 0.5 + dir * 0.14, 0.15), width: s * 0.12, height: s * 0.34), fur);
        _oval(canvas, s,
            Rect.fromCenter(center: _p(s, 0.5 + dir * 0.14, 0.17), width: s * 0.06, height: s * 0.24),
            const Color(0xFFF9A8D4), white: 0, ink: false);
      }
      break;
    case 'bird':
      for (int i = -1; i <= 1; i++) {
        canvas.drawLine(_p(s, 0.5 + i * 0.05, 0.20), _p(s, 0.5 + i * 0.09, 0.07),
            _line(Colors.white, s * 0.055));
        canvas.drawLine(_p(s, 0.5 + i * 0.05, 0.20), _p(s, 0.5 + i * 0.09, 0.07),
            _line(dark, s * 0.03));
      }
      break;
  }
  // cabeca
  _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.44), width: s * 0.56, height: s * 0.52), fur);
  if (ch.animal == 'panda') {
    for (final dir in [-1.0, 1.0]) {
      _oval(canvas, s,
          Rect.fromCenter(center: _p(s, 0.5 + dir * 0.105, 0.42), width: s * 0.13, height: s * 0.17),
          _ink, white: 0, ink: false);
    }
  }
  if (ch.animal == 'cat') {
    for (int i = -1; i <= 1; i++) {
      canvas.drawLine(_p(s, 0.5 + i * 0.07, 0.21), _p(s, 0.5 + i * 0.07, 0.27),
          _line(dark, s * 0.018));
    }
    for (final dir in [-1.0, 1.0]) {
      for (int i = 0; i < 3; i++) {
        canvas.drawLine(_p(s, 0.5 + dir * 0.16, 0.50 + i * 0.035),
            _p(s, 0.5 + dir * 0.30, 0.47 + i * 0.045), _line(_ink.withOpacity(0.55), s * 0.009));
      }
    }
  }
  // focinho claro
  _oval(canvas, s, Rect.fromCenter(center: _p(s, 0.5, 0.545), width: s * 0.30, height: s * 0.20),
      Colors.white.withOpacity(0.95), white: 0, ink: false);
  if (ch.animal == 'bird') {
    _shape(canvas, s, _poly([_p(s, 0.44, 0.50), _p(s, 0.56, 0.50), _p(s, 0.5, 0.59)]),
        const Color(0xFFF59E0B), white: 0.03);
    _brows(canvas, s, ch, expr, 0.42);
    _eye(canvas, s, _p(s, 0.395, 0.42), expr, ch, left: true);
    _eye(canvas, s, _p(s, 0.605, 0.42), expr, ch, left: false);
  } else {
    _face(canvas, s, ch, expr, animal: true);
  }
  _prop(canvas, s, pack, expr);
}

// ------------------------------------------------------------- efeitos

void _frontEffects(Canvas canvas, double s, StickerPack pack, int expr, int index) {
  switch (expr) {
    case 3: // coracoes
      for (int i = 0; i < 4; i++) {
        final x = [0.14, 0.86, 0.20, 0.80][i];
        final y = [0.30, 0.26, 0.62, 0.60][i];
        _shape(canvas, s, _heartPath(_p(s, x, y), s * (0.035 + (i % 2) * 0.014)),
            const Color(0xFFEC4899), white: 0.028);
      }
      break;
    case 4: // lagrimas
      for (final dir in [-1.0, 1.0]) {
        for (int i = 0; i < 3; i++) {
          final c = _p(s, 0.5 + dir * (0.16 + i * 0.045), 0.52 + i * 0.11);
          final tear = Path()
            ..moveTo(c.dx, c.dy - s * 0.045)
            ..quadraticBezierTo(c.dx + s * 0.035, c.dy + s * 0.02, c.dx, c.dy + s * 0.045)
            ..quadraticBezierTo(c.dx - s * 0.035, c.dy + s * 0.02, c.dx, c.dy - s * 0.045)
            ..close();
          _shape(canvas, s, tear, const Color(0xFF38BDF8), white: 0.025);
        }
      }
      break;
    case 2: // veia de raiva
      final c = _p(s, 0.80, 0.24);
      for (int i = 0; i < 4; i++) {
        final a = i * math.pi / 2 + 0.4;
        canvas.drawLine(
            Offset(c.dx + s * 0.018 * math.cos(a), c.dy + s * 0.018 * math.sin(a)),
            Offset(c.dx + s * 0.055 * math.cos(a), c.dy + s * 0.055 * math.sin(a)),
            _line(const Color(0xFFDC2626), s * 0.02));
      }
      break;
    case 5: // exclamacao desenhada (sem texto: ponto e traco)
    case 10:
      final c = _p(s, 0.84, 0.22);
      _oval(canvas, s, Rect.fromCenter(center: c, width: s * 0.045, height: s * 0.11),
          const Color(0xFFF59E0B), white: 0.03);
      _circle(canvas, s, _p(s, 0.84, 0.315), s * 0.026, const Color(0xFFF59E0B), white: 0.025);
      if (expr == 10) {
        final drop = Path()
          ..moveTo(s * 0.15, s * 0.20)
          ..quadraticBezierTo(s * 0.20, s * 0.30, s * 0.15, s * 0.35)
          ..quadraticBezierTo(s * 0.10, s * 0.30, s * 0.15, s * 0.20)
          ..close();
        _shape(canvas, s, drop, const Color(0xFF38BDF8), white: 0.03);
      }
      break;
    case 11: // confete
      const confetti = [Color(0xFFEC4899), Color(0xFF38BDF8), Color(0xFFFACC15), Color(0xFF22C55E), Color(0xFFA78BFA)];
      for (int i = 0; i < 14; i++) {
        final x = 0.10 + (i * 0.618) % 0.80;
        final y = 0.08 + (i * 0.37) % 0.55;
        if (x > 0.30 && x < 0.70 && y > 0.18 && y < 0.60) continue;
        canvas.save();
        canvas.translate(s * x, s * y);
        canvas.rotate(i * 0.7);
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: s * 0.045, height: s * 0.018),
            _fill(confetti[i % confetti.length]));
        canvas.restore();
      }
      break;
    case 9: // lua do sono
      _motifMini(canvas, s, 'moon', _p(s, 0.84, 0.20), s * 0.055, const Color(0xFFFACC15));
      _sparkle(canvas, s, _p(s, 0.16, 0.18), s * 0.03, const Color(0xFFFACC15));
      break;
    case 8: // brilho de confianca
      _sparkle(canvas, s, _p(s, 0.15, 0.26), s * 0.04, const Color(0xFFFACC15));
      _sparkle(canvas, s, _p(s, 0.87, 0.38), s * 0.032, const Color(0xFFFACC15));
      break;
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

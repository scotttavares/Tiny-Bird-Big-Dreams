/// Draws the kitchen: background, friend at the counter, plate, tower, spatula, sparkles.
library;

import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'data.dart';
import 'game.dart';
import 'rules.dart';

class KitchenPainter extends CustomPainter {
  KitchenPainter(this.g, this.sprites) : super(repaint: g.frame);

  final GameEngine g;
  final Map<String, ui.Image> sprites;

  static final _img = Paint()..filterQuality = FilterQuality.medium;

  ui.Image? _sprite(String name) => sprites[name];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    _background(canvas);
    _customer(canvas);
    _plate(canvas, g.vw / 2, g.plateSurfaceY + g.cameraY);

    final n = g.stack.length;
    for (var i = 0; i < n; i++) {
      final p = g.stack[i];
      final isTop = i == n - 1 && g.phase != Phase.toppling;
      final hFrac = i / max(1, n);
      final tilt = g.stackTilt * hFrac * 1.15 +
          sin(g.wobblePhase) * (g.wobbleAmp * 0.0045 * hFrac);
      _pancake(canvas, g.stackX(i), p.y + g.cameraY, p, isTop: isTop, rot: tilt);
    }
    for (final tp in g.topplePieces) {
      _pancake(canvas, tp.x, tp.y, tp,
          isTop: tp.isTop, rot: tp.rot, extraBend: tp.flop, shadow: false);
    }

    if (g.phase == Phase.playing && n >= 3) _balanceMeter(canvas);
    if (g.phase == Phase.playing && n > 0) _guideRing(canvas);

    final f = g.falling;
    if (f != null) {
      final flutter = -(f.vy * 0.095).clamp(0.15, 1.15) + sin(g.time * 18) * 0.18;
      _pancake(canvas, f.x, f.y, f, rot: f.rot, extraBend: flutter, shadow: false);
    }

    if (g.phase == Phase.playing || g.phase == Phase.paused) _spatula(canvas);
    _particles(canvas);
    _floatTexts(canvas);
    canvas.restore();
  }

  void _background(Canvas c) {
    final bg = _sprite('bg_kitchen');
    final area = Rect.fromLTWH(0, 0, g.vw, g.vh);
    if (bg != null) {
      final scale = max(g.vw / bg.width, g.vh / bg.height);
      final dw = bg.width * scale, dh = bg.height * scale;
      c.drawImageRect(
        bg,
        Rect.fromLTWH(0, 0, bg.width.toDouble(), bg.height.toDouble()),
        Rect.fromLTWH((g.vw - dw) / 2, (g.vh - dh) / 2, dw, dh),
        _img,
      );
    } else {
      c.drawRect(area, Paint()..color = const Color(0xFFFFF6DF));
    }

    final t = g.time / 0.9;
    const hearts = [
      [0.14, 0.43, 10.0, 0xFFFFB8D2, 0.3],
      [0.85, 0.41, 11.0, 0xFFD2C0FF, 2.1],
      [0.22, 0.31, 7.0, 0xFFFFD9E8, 4.0],
      [0.78, 0.29, 8.0, 0xFFFFF0B8, 1.2],
    ];
    for (final h in hearts) {
      _heart(c, h[0] * g.vw, h[1] * g.vh + sin(t + h[4]) * 7, h[2].toDouble(),
          Color(h[3].toInt()), const Color(0xFFE3A4BC));
    }

    final top = g.topInset;
    final decor = g.save.unlockedDecor;
    if (decor.contains('lights')) {
      final cord = Path()
        ..moveTo(0, top + 108)
        ..quadraticBezierTo(g.vw * 0.5, top + 134, g.vw, top + 108);
      c.drawPath(
          cord,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0xFF9C735B));
      for (var i = 1; i <= 7; i++) {
        final u = i / 8;
        final lx = u * g.vw;
        final ly = top + 108 + 4 * u * (1 - u) * 26;
        final glow = 0.72 + 0.28 * sin(t * 2.1 + i);
        c.drawCircle(Offset(lx, ly + 4), 12,
            Paint()..color = Color.fromRGBO(255, 232, 135, glow * 0.55));
        c.drawCircle(Offset(lx, ly + 4), 5,
            Paint()..color = i.isEven ? const Color(0xFFFFE680) : const Color(0xFFFFB8D2));
      }
    }
    if (decor.contains('bunting')) {
      const colors = [0xFFFF9EBB, 0xFFFFE07D, 0xFF8CE5C4, 0xFF8ECBFF, 0xFFC8B0FA];
      const count = 8;
      final bw = g.vw / count;
      for (var i = 0; i < count; i++) {
        final flag = Path()
          ..moveTo(i * bw, top + 94)
          ..lineTo((i + 1) * bw, top + 94)
          ..lineTo(i * bw + bw / 2, top + 118 + sin(t + i) * 2)
          ..close();
        c.drawPath(flag, Paint()..color = Color(colors[i % colors.length]));
        c.drawPath(
            flag,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6
              ..color = Colors.white);
      }
    }
    if (decor.contains('balloons')) {
      const list = [
        [0.09, 0.34, 0xFFFF9EBB, 0.2],
        [0.91, 0.32, 0xFF8ECBFF, 1.8],
        [0.14, 0.45, 0xFFFFE07D, 3.1],
      ];
      for (final b in list) {
        final bx = b[0] * g.vw;
        final by = b[1] * g.vh + sin(t * 1.1 + b[3]) * 8;
        final string = Path()
          ..moveTo(bx, by + 18)
          ..quadraticBezierTo(bx - 5, by + 40, bx + 2, by + 58);
        c.drawPath(
            string,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.4
              ..color = const Color(0x598B6248));
        final body = Rect.fromCenter(center: Offset(bx, by), width: 28, height: 36);
        c.drawOval(body, Paint()..color = Color(b[2].toInt()));
        c.drawOval(
            body,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = Colors.white);
        c.save();
        c.translate(bx - 4, by - 6);
        c.rotate(-0.3);
        c.drawOval(Rect.fromCenter(center: Offset.zero, width: 7, height: 12),
            Paint()..color = const Color(0x73FFFFFF));
        c.restore();
      }
    }
    if (decor.contains('sparkles')) {
      for (var i = 0; i < 6; i++) {
        final sx = (i * 79 + t * 14) % g.vw;
        final sy = (0.18 + i * 0.11) * g.vh + sin(t + i) * 14;
        _sparkle(c, sx, sy, 6 + 3 * sin(t * 2 + i), const Color(0xFFFFE680));
      }
    }

    const spots = [[0.18, 0.36], [0.81, 0.35], [0.72, 0.25], [0.3, 0.26]];
    for (var i = 0; i < spots.length; i++) {
      final pulse = 0.6 + 0.4 * sin(t * 1.4 + i);
      _sparkle(c, spots[i][0] * g.vw, spots[i][1] * g.vh, 7 * pulse, Colors.white);
    }
  }

  void _heart(Canvas c, double x, double y, double r, Color fill, Color stroke) {
    final path = Path()
      ..moveTo(0, r * 0.45)
      ..cubicTo(-r * 1.1, -r * 0.25, -r * 0.75, -r * 1.05, 0, -r * 0.4)
      ..cubicTo(r * 0.75, -r * 1.05, r * 1.1, -r * 0.25, 0, r * 0.45);
    c.save();
    c.translate(x, y);
    c.drawPath(path, Paint()..color = fill);
    c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = stroke);
    c.restore();
  }

  void _sparkle(Canvas c, double x, double y, double r, Color color) {
    final path = Path()
      ..moveTo(0, -r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..quadraticBezierTo(0, 0, 0, r)
      ..quadraticBezierTo(0, 0, -r, 0)
      ..quadraticBezierTo(0, 0, 0, -r);
    c.save();
    c.translate(x, y);
    c.drawPath(path, Paint()..color = color);
    c.restore();
  }

  void _customer(Canvas c) {
    final cust = g.customer;
    final spr = _sprite(cust.sprite);
    if (spr == null) return;
    final almost = g.placed >= cust.target - 1;
    final t = g.time / (almost ? 0.18 : 0.38);
    final bob = sin(t) * (almost ? 5.5 : 3);
    final jump = g.custCheerTimer > 0 ? sin(g.custCheerTimer * 0.28).abs() * 22 : 0.0;
    final pop = g.custPopIn * g.custPopIn * 55;

    final cw = min(g.vw * 0.36, 148.0);
    final ch = cw * spr.height / spr.width;
    final cx = g.vw * 0.77;
    final edgeY = g.vh * 0.706 + min(g.cameraY * 0.14, 18);
    final cy = edgeY - ch * 0.85 + bob - jump + pop;

    if (almost || g.custCheerTimer > 0) {
      final centre = Offset(cx, cy + ch * 0.45);
      c.drawCircle(
        centre,
        cw * 0.65,
        Paint()
          ..shader = ui.Gradient.radial(centre, cw * 0.65, const [
            Color(0x8CFFF0AA),
            Color(0x00FFF0AA),
          ]),
      );
    }
    c.drawImageRect(
      spr,
      Rect.fromLTWH(0, 0, spr.width.toDouble(), spr.height.toDouble()),
      Rect.fromLTWH(cx - cw / 2, cy, cw, ch),
      _img,
    );
    if (almost && g.custCheerTimer == 0) {
      _heart(c, cx + cw * 0.34, cy + ch * 0.12 + sin(t * 1.3) * 4, 8,
          const Color(0xFFFF99BB), const Color(0xFFD9487A));
    }
  }

  void _plate(Canvas c, double cx, double cy) {
    final bounce = g.plateHappy > 0 ? sin(g.plateHappy * 0.35) * 2.5 : 0.0;
    final pw = min(g.vw * 0.86, 336.0);
    c.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 36), width: pw * 0.88, height: 30),
      Paint()..color = const Color(0x218B6248),
    );
    final spr = _sprite('plate');
    if (spr == null) return;
    final ph = pw * spr.height / spr.width;
    c.drawImageRect(
      spr,
      Rect.fromLTWH(0, 0, spr.width.toDouble(), spr.height.toDouble()),
      Rect.fromLTWH(cx - pw / 2, cy - ph * 0.44 + bounce, pw, ph),
      _img,
    );
  }

  /// Draws a sprite in sixteen upright strips so its edges can droop or curl like a floppy pancake.
  void _flimsy(Canvas c, ui.Image img, double cx, double cy, double w, double h,
      double bend, double rot, double flipX, double squash) {
    c.save();
    c.translate(cx, cy);
    c.rotate(rot);
    c.scale(flipX * (1 + (1 - squash) * 0.34), squash);
    const slices = 16;
    final sw = img.width / slices;
    final dw = w / slices;
    for (var i = 0; i < slices; i++) {
      final edge = ((i + 0.5) / slices - 0.5) * 2;
      final dy = edge * edge * bend * 18;
      c.drawImageRect(
        img,
        Rect.fromLTWH(i * sw, 0, min(sw + 0.6, img.width - i * sw), img.height.toDouble()),
        Rect.fromLTWH(-w / 2 + i * dw, -h / 2 + dy, dw + 0.8, h),
        _img,
      );
    }
    c.restore();
  }

  void _pancake(Canvas c, double x, double y, Pancake p,
      {bool isTop = false, double rot = 0, double extraBend = 0, bool shadow = true}) {
    final flavor = flavors.firstWhere((f) => f.id == g.save.activeFlavor,
        orElse: () => flavors.first);
    final base = _sprite(p.special != null ? 'pancake_unicorn' : flavor.sprite) ??
        _sprite('pancake');
    final img = isTop ? _sprite('crown') : base;
    if (img == null || base == null) return;
    final w = p.w * (isTop ? 1.06 : 1.0);
    final h = w * img.height / img.width;
    final bend = p.flop + extraBend;
    if (!isTop && shadow) {
      c.drawOval(
        Rect.fromCenter(center: Offset(x, y + h * 0.24), width: w * 0.86, height: 18),
        Paint()..color = const Color(0x24824822),
      );
    }
    final lift = isTop ? -h * 0.12 : 0.0;
    final r = rot + p.baseTilt;
    if (isTop && flavor.id != 'classic') {
      // The flavour peeks out under the syrup-and-strawberry topper.
      _flimsy(c, base, x, y + lift + 10, w * 0.99, w * 0.57, bend, r, p.flip, p.squash);
    }
    _flimsy(c, img, x, y + lift, w, h, bend, r, p.flip, p.squash);

    if (p.special != null && !isTop) {
      final golden = p.special == 'golden';
      _text(c, golden ? '✨ +2' : '🍯 STEADY', x, y - h * 0.25, 13,
          Color(golden ? 0xFFD98E04 : 0xFFB5630A), 4);
    }
  }

  void _spatula(Canvas c) {
    final s = g.spatula;
    final x = s.x, y = g.spatulaY;
    const sw = 152.0;
    final tilt = (s.dir > 0 ? 0.04 : -0.05) - s.flick * 0.28;
    final spr = _sprite('spatula');
    if (spr != null) {
      c.save();
      c.translate(x + 34, y - 34);
      c.rotate(tilt);
      c.drawImageRect(
        spr,
        Rect.fromLTWH(0, 0, spr.width.toDouble(), spr.height.toDouble()),
        const Rect.fromLTWH(-sw * 0.5, -sw * 0.42, sw, sw),
        _img,
      );
      c.restore();
    }
    final held = s.holding;
    if (held != null) {
      final speedBend = 0.28 + sin(g.time * 6.25) * 0.12;
      _pancake(c, x - 16, y - 4 - s.flick * 10, held,
          rot: s.dir * -0.055, extraBend: speedBend, shadow: false);
    }
  }

  void _balanceMeter(Canvas c) {
    const bw = 128.0;
    final bx = g.vw / 2 - bw / 2;
    final by = g.vh - 110 - g.bottomInset;
    final danger = g.dangerLevel;
    final bar = RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, 12), const Radius.circular(6));
    c.drawRRect(bar, Paint()..color = const Color(0xE0FFFDF5));
    c.drawRRect(
        bar,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = Color(danger > 0.72 ? 0xFFFF6B98 : 0xFFE5CFC0));
    c.drawRect(Rect.fromLTWH(g.vw / 2 - 1, by + 1, 2, 10),
        Paint()..color = const Color(0xFFB89B89));

    final norm = (g.comOffset / 40).clamp(-1.0, 1.0);
    final dot = Offset(g.vw / 2 + norm * bw * 0.44, by + 6);
    final r = 7.5 + (danger > 0.72 ? sin(g.time * 14) * 1.5 : 0);
    c.drawCircle(
        dot,
        r,
        Paint()
          ..color = Color(danger > 0.72
              ? 0xFFFF5C8A
              : danger > 0.45
                  ? 0xFFFFB347
                  : 0xFF5BD3A6));
    c.drawCircle(
        dot,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white);
    if (danger > 0.68) {
      _text(c, 'WOBBLY! Balance it!', g.vw / 2, by - 14, 12, const Color(0xFFE04D7D), 3);
    }
  }

  void _guideRing(Canvas c) {
    final topIdx = g.stack.length - 1;
    final gx = g.stackX(topIdx);
    final gy = g.stack[topIdx].y + g.cameraY - pancakeH * 1.45;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = const Color(0xB8FFFFFF);
    const dashes = 14;
    final oval = Rect.fromCenter(center: Offset(gx, gy), width: 72, height: 18);
    for (var i = 0; i < dashes; i++) {
      c.drawArc(oval, i * 2 * pi / dashes, pi / dashes, false, paint);
    }
  }

  void _particles(Canvas c) {
    for (final pt in g.particles) {
      final a = (pt.life / Particle.maxLife).clamp(0.0, 1.0);
      final color = Color(pt.color).withValues(alpha: a);
      switch (pt.kind) {
        case ParticleKind.star:
          _sparkle(c, pt.x, pt.y, pt.r * 1.5, color);
        case ParticleKind.heart:
          _heart(c, pt.x, pt.y, pt.r * 1.1, color,
              const Color(0xFFD9487A).withValues(alpha: a));
        case ParticleKind.puff:
          c.drawCircle(Offset(pt.x, pt.y), pt.r, Paint()..color = color);
      }
    }
  }

  void _floatTexts(Canvas c) {
    for (final ft in g.floats) {
      final a = (ft.life / FloatText.maxLife).clamp(0.0, 1.0);
      _text(c, ft.text, ft.x, ft.y, 22, Color(ft.color), 5, alpha: a);
    }
  }

  void _text(Canvas c, String text, double x, double y, double size, Color color,
      double outline, {double alpha = 1}) {
    TextPainter make(Paint? stroke) => TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              fontSize: size,
              fontWeight: FontWeight.w900,
              color: stroke == null ? color.withValues(alpha: alpha) : null,
              foreground: stroke,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = outline
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white.withValues(alpha: alpha);
    final under = make(strokePaint);
    final over = make(null);
    // Keep floating words inside the screen.
    final half = over.width / 2;
    final cx = g.vw <= over.width + 8 ? g.vw / 2 : x.clamp(half + 4, g.vw - half - 4);
    final at = Offset(cx - half, y - over.height / 2);
    under.paint(c, at);
    over.paint(c, at);
    under.dispose();
    over.dispose();
  }

  @override
  bool shouldRepaint(KitchenPainter old) => old.g != g || old.sprites != sprites;
}

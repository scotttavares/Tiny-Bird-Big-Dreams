/// The game itself: the spatula, the falling pancake, the wobbling tower.
///
/// Speeds and easings are written per 1/60 s, the way the game was tuned, and
/// the simulation advances in fixed 1/120 s steps so it plays the same on a
/// 60 Hz and a 120 Hz screen.
library;

import 'dart:math';

import 'package:flutter/foundation.dart';

import 'audio.dart';
import 'data.dart';
import 'rules.dart';
import 'store.dart';

enum Phase { playing, paused, toppling, over }

class Pancake {
  Pancake({
    this.offsetX = 0,
    this.y = 0,
    required this.w,
    this.squash = 1,
    this.flop = 0,
    this.flopVel = 0,
    this.flip = 1,
    this.baseTilt = 0,
    this.special,
  });

  double offsetX, y, w, squash, flop, flopVel, flip, baseTilt;

  /// 'golden', 'honey' or null.
  String? special;

  // Used while the pancake is in the air or tumbling.
  double x = 0, vx = 0, vy = 0, rot = 0, vrot = 0;
  bool missed = false, isTop = false;
}

enum ParticleKind { star, heart, puff }

class Particle {
  Particle(this.x, this.y, this.vx, this.vy, this.r, this.color, this.life, this.kind);
  double x, y, vx, vy, r, life;
  final int color;
  final ParticleKind kind;
  static const double maxLife = 46;
}

class FloatText {
  FloatText(this.x, this.y, this.text, this.color);
  double x, y;
  final String text;
  final int color;
  double life = 54;
  static const double maxLife = 54;
}

class Spatula {
  double x = 0, dir = -1, speed = 2.2, flick = 0, cooldown = 0;
  Pancake? holding;
}

class GameOverInfo {
  const GameOverInfo(this.message, this.total, this.earned, this.best);
  final String message;
  final int total, earned, best;
}

class GameEngine {
  GameEngine(this.save, this.audio);

  final SaveData save;
  final GameAudio audio;
  final _rng = Random();

  /// Bumped whenever something the heads-up display shows has changed.
  final hud = ValueNotifier<int>(0);

  /// Bumped every drawn frame.
  final frame = ValueNotifier<int>(0);

  void Function(GameOverInfo info)? onGameOver;

  // Play area in logical pixels, and how much of it the system bars cover.
  double vw = 420, vh = 746, topInset = 0, bottomInset = 0;

  Phase phase = Phase.paused;
  GameMode mode = GameMode.story;
  List<Pancake> stack = [];
  Pancake? falling;
  List<Pancake> topplePieces = [];
  List<Particle> particles = [];
  List<FloatText> floats = [];
  final spatula = Spatula();

  int combo = 1, level = 1, earnedThisRun = 0, customerIdx = 0, dropsMade = 0;
  int rushTimeLeft = 45;
  double _rushClock = 0;
  double cameraY = 0;
  double wobblePhase = 0, wobbleAmp = 0, comOffset = 0, stackTilt = 0, dangerLevel = 0;
  double toppleTimer = 0;
  double plateHappy = 0, custCheerTimer = 0, custPopIn = 0;
  String _toppleMsg = '';
  int? _finalHeight;

  /// Seconds since launch, for idle animation.
  double time = 0;
  double _acc = 0;

  static const double _k = 0.5; // one step is half of a 1/60 s frame
  static const double _stepSeconds = 1 / 120;

  bool get precision => mode == GameMode.precision;
  int get placed => max(0, stack.length - 1);
  Customer get customer => customerAt(customerIdx);
  double get plateSurfaceY => vh * 0.755;
  double get spatulaY => vh * 0.315;

  static double _ease(double perFrame) => 1 - pow(1 - perFrame, _k).toDouble();

  void setSize(double w, double h, double top, double bottom) {
    if (w == vw && h == vh && top == topInset && bottom == bottomInset) return;
    final oldBase = plateSurfaceY;
    vw = w;
    vh = h;
    topInset = top;
    bottomInset = bottom;
    // Keep an existing tower sitting on the plate when the window changes size.
    final dy = plateSurfaceY - oldBase;
    for (final p in stack) {
      p.y += dy;
    }
    spatula.x = spatula.x.clamp(84.0, max(84.0, vw - 84));
  }

  Pancake _makeNext() {
    dropsMade += 1;
    String? special;
    if (isSpecialDrop(dropsMade)) {
      special = _rng.nextBool() ? 'golden' : 'honey';
    }
    return Pancake(
      w: nextWidth(stack.length),
      special: special,
      flip: _rng.nextBool() ? 1 : -1,
      baseTilt: (_rng.nextDouble() - 0.5) * 0.045,
      flop: 0.35,
    );
  }

  void reset() {
    stack = [Pancake(w: baseW, y: plateSurfaceY - pancakeH * 0.5)];
    falling = null;
    particles = [];
    floats = [];
    topplePieces = [];
    combo = 1;
    level = 1;
    earnedThisRun = 0;
    if (mode != GameMode.story) customerIdx = 0;
    dropsMade = 0;
    rushTimeLeft = 45;
    _rushClock = 0;
    cameraY = 0;
    wobblePhase = 0;
    wobbleAmp = 0;
    comOffset = 0;
    stackTilt = 0;
    dangerLevel = 0;
    toppleTimer = 0;
    _finalHeight = null;
    plateHappy = 30;
    spatula
      ..x = vw * 0.72
      ..dir = -1
      ..speed = 2.2
      ..flick = 0
      ..cooldown = 0
      ..holding = _makeNext();
    _bump();
  }

  /// The little tower shown behind the title screen; the first game starts from it.
  void showcase() {
    reset();
    stack = [
      for (var i = 0; i < 3; i++)
        Pancake(
          offsetX: (i.isEven ? -1 : 1) * i * 1.4,
          y: plateSurfaceY - pancakeH * 0.5 - i * pancakeRise,
          w: baseW - i * 0.8,
          flop: i.isEven ? 0.08 : -0.06,
          flip: i.isEven ? 1 : -1,
          baseTilt: i.isEven ? 0.012 : -0.014,
        ),
    ];
    phase = Phase.paused;
    _bump();
  }

  void startRun() {
    reset();
    phase = Phase.playing;
  }

  void startChapter(int index) {
    mode = GameMode.story;
    customerIdx = index;
    reset();
    phase = Phase.playing;
  }

  void _bump() => hud.value++;

  void drop() {
    final held = spatula.holding;
    if (phase != Phase.playing || falling != null || spatula.cooldown > 0 || held == null) {
      return;
    }
    audio.drop();
    held
      ..x = spatula.x
      ..y = spatulaY - 6
      ..vy = 1.5
      ..rot = 0
      ..vrot = (_rng.nextDouble() - 0.5) * 0.03
      ..missed = false;
    falling = held;
    spatula.holding = null;
    spatula.flick = 1;
    spatula.cooldown = 18;
  }

  /// Uses one jar of honey glue to pull the tower straight.
  void useHoney() {
    if (phase != Phase.playing || save.honeyCount <= 0) return;
    save.honeyCount -= 1;
    save.persist();
    wobbleAmp *= 0.15;
    stackTilt = 0;
    for (final p in stack) {
      p.offsetX *= 0.4;
    }
    audio.perfect(6);
    _float(vw / 2, vh * 0.45, 'STEADIED! 🍯', 0xFFC97B0E);
    _bump();
  }

  void _burst(double x, double y, int color, int count, ParticleKind kind) {
    for (var i = 0; i < count; i++) {
      final ang = _rng.nextDouble() * pi * 2;
      final spd = 1.6 + _rng.nextDouble() * 4.5;
      particles.add(Particle(
        x, y, cos(ang) * spd, sin(ang) * spd - 2,
        4 + _rng.nextDouble() * 5, color, 28 + _rng.nextDouble() * 18, kind,
      ));
    }
  }

  void _float(double x, double y, String text, [int color = 0xFFFF6B98]) {
    floats.add(FloatText(x, y, text, color));
  }

  Stability _stability() => analyzeStability(
        [for (final p in stack) p.offsetX],
        [for (final p in stack) p.w],
      );

  /// Where pancake [index] is drawn, with the tower's sway and lean applied.
  double stackX(int index) {
    final hFrac = index / max(1, stack.length);
    final curve = hFrac * hFrac;
    final sway = sin(wobblePhase) * wobbleAmp * (0.35 * hFrac + 0.65 * curve);
    final lean = sin(stackTilt) * (index * pancakeRise);
    return vw / 2 + stack[index].offsetX + sway + lean * 0.48;
  }

  void _topple(double dir, String msg, int pivot) {
    if (phase != Phase.playing) return;
    phase = Phase.toppling;
    final d = dir >= 0 ? 1.0 : -1.0;
    toppleTimer = 0;
    audio.tumble();
    final topIdx = stack.length - 1;
    _float(stackX(topIdx), stack[topIdx].y + cameraY - 44, 'TIMBER!! 🥞', 0xFFFF5C8A);

    final pivotIdx = pivot.clamp(1, stack.length - 1);
    topplePieces = [];
    for (var i = pivotIdx; i < stack.length; i++) {
      final p = stack[i];
      final h = (i - pivotIdx + 1).toDouble();
      p
        ..isTop = i == stack.length - 1
        ..x = stackX(i)
        ..y = p.y + cameraY
        ..vx = d * (1.5 + h * 0.95 + _rng.nextDouble() * 0.9)
        ..vy = -1.8 - h * 0.25 + (_rng.nextDouble() - 0.5) * 0.8
        ..rot = p.baseTilt + stackTilt * (i / stack.length)
        ..vrot = d * (0.04 + h * 0.012 + _rng.nextDouble() * 0.025)
        ..flop = (_rng.nextDouble() - 0.5) * 0.5
        ..flopVel = d * 0.08;
      // The painter adds the resting tilt back on, so keep only the spin here.
      p.rot -= p.baseTilt;
      topplePieces.add(p);
    }
    final total = stack.length - 1;
    stack = stack.sublist(0, pivotIdx);
    _toppleMsg = msg;
    _finalHeight = max(0, total);
  }

  void _gameOver(String msg) {
    if (phase == Phase.over) return;
    phase = Phase.over;
    final fh = _finalHeight;
    final total = (fh != null && fh > placed) ? fh : placed;
    _finalHeight = null;
    if (total > save.best) save.best = total;
    save.magnetNext = false;
    save.persist();
    _bump();
    onGameOver?.call(GameOverInfo(msg, total, earnedThisRun, save.best));
  }

  void _checkOrder() {
    final c = customer;
    if (placed >= c.target) {
      earnedThisRun += c.bonus;
      save.stars += c.bonus;
      audio.levelUp();
      _burst(vw / 2, vh * 0.3, 0xFFFFD166, 18, ParticleKind.star);
      _burst(vw / 2, vh * 0.3, 0xFFFF8FB8, 12, ParticleKind.heart);
      _float(vw / 2, vh * 0.27, '${c.emoji} YUM! +${c.bonus} ⭐', 0xFFD9487A);
      if (c.id.isNotEmpty && !save.storyCleared.contains(c.id)) {
        save.storyCleared.add(c.id);
      }
      save.persist();
      custCheerTimer = 58;
      custPopIn = 1;
      customerIdx += 1;
    }
    _bump();
  }

  /// Advances the game by [dt] seconds of real time.
  void advance(double dt) {
    time += dt;
    _acc = min(_acc + dt, 0.1);
    while (_acc >= _stepSeconds) {
      _acc -= _stepSeconds;
      _step();
    }
    frame.value++;
  }

  void _step() {
    if (phase == Phase.paused) return;
    const k = _k;

    if (custCheerTimer > 0) custCheerTimer = max(0, custCheerTimer - k);
    if (custPopIn > 0) custPopIn = max(0, custPopIn - 0.045 * k);
    if (plateHappy > 0) plateHappy = max(0, plateHappy - k);

    final target = max(0, (stack.length - 5) * pancakeRise).toDouble();
    cameraY += (target - cameraY) * _ease(0.08);

    if (phase == Phase.toppling) {
      toppleTimer += k;
      for (final tp in topplePieces) {
        tp.x += tp.vx * k;
        tp.y += tp.vy * k;
        tp.vy += 0.42 * k;
        tp.rot += tp.vrot * k;
        tp.flop += sin(toppleTimer * 0.25) * 0.08 * k;
      }
      if (toppleTimer >= 72) {
        topplePieces = [];
        _gameOver(_toppleMsg.isEmpty
            ? 'Oh no! The tower got too wobbly and tumbled over!'
            : _toppleMsg);
      }
    }

    if (phase == Phase.playing) {
      if (mode == GameMode.rush) {
        _rushClock += _stepSeconds;
        if (_rushClock >= 1) {
          _rushClock -= 1;
          rushTimeLeft -= 1;
          _bump();
          if (rushTimeLeft <= 0) {
            final bonus = rushBonus(placed);
            if (bonus > 0) {
              earnedThisRun += bonus;
              save.stars += bonus;
            }
            _gameOver("Time's up! You stacked $placed pancakes in 45s!");
            return;
          }
        }
      }

      final st = _stability();
      comOffset = st.signedRatio * 40;
      dangerLevel = stack.length >= 2 ? min(1, st.worstRatio) : 0;

      wobblePhase +=
          (0.038 + dangerLevel * 0.065 + min(0.025, stack.length * 0.0012)) * k;
      final baseSway = max(0, (stack.length - 2) * 0.85);
      final targetAmp = min(38.0, baseSway + dangerLevel * dangerLevel * 30);
      wobbleAmp += (targetAmp - wobbleAmp) * _ease(0.07);

      final targetTilt = (st.signedRatio * 0.25).clamp(-0.36, 0.36);
      stackTilt += (targetTilt - stackTilt) * _ease(0.08);

      if (mode != GameMode.zen &&
          stack.length >= 2 &&
          st.worstRatio >= toppleRatio(precision: precision)) {
        _topple(st.leanDir.toDouble(), 'Whoa! That stack tipped right off balance!', st.pivotIdx);
      }
    } else {
      wobblePhase += 0.025 * k;
    }

    final damp = pow(0.80, k).toDouble();
    final squashEase = _ease(0.16);
    for (final p in stack) {
      p.squash += (1 - p.squash) * squashEase;
      p.flopVel += -p.flop * 0.18 * k;
      p.flopVel *= damp;
      p.flop += p.flopVel * k;
    }

    if (phase == Phase.playing) {
      const margin = 84.0;
      spatula.x += spatula.dir * spatula.speed * k;
      if (spatula.x < margin) {
        spatula.x = margin;
        spatula.dir = 1;
      } else if (spatula.x > vw - margin) {
        spatula.x = vw - margin;
        spatula.dir = -1;
      }
      if (spatula.flick > 0) spatula.flick = max(0, spatula.flick - 0.12 * k);
      if (spatula.cooldown > 0) spatula.cooldown = max(0, spatula.cooldown - k);
      if (spatula.holding == null && falling == null && spatula.cooldown == 0) {
        spatula.holding = _makeNext();
      }
    }

    final f = falling;
    if (f != null) _stepFalling(f, k);

    for (final pt in particles) {
      pt.x += pt.vx * k;
      pt.y += pt.vy * k;
      pt.vy += 0.16 * k;
      pt.life -= k;
    }
    particles.removeWhere((p) => p.life <= 0);

    for (final ft in floats) {
      ft.y -= 1.25 * k;
      ft.life -= k;
    }
    floats.removeWhere((t) => t.life <= 0);
  }

  void _stepFalling(Pancake f, double k) {
    f.vy += 0.56 * k;
    f.y += f.vy * k;
    f.rot += f.vrot * k;

    final topIdx = stack.length - 1;
    final top = stack[topIdx];
    final topY = top.y + cameraY - pancakeH * 0.78;
    final topX = stackX(topIdx);

    if (!f.missed && f.vy > 0 && f.y >= topY) {
      final dx = f.x - topX;
      if (dx.abs() <= landTolerance(top.w)) {
        _land(f, top, topIdx, dx, topY);
        falling = null;
      } else {
        f.missed = true;
        f.vrot = dx > 0 ? 0.08 : -0.08;
        audio.tumble();
      }
    }

    if (falling != null && f.y > vh + 80) {
      falling = null;
      if (save.cushionCount > 0) {
        save.cushionCount -= 1;
        save.persist();
        audio.perfect(5);
        _float(vw / 2, vh * 0.55, 'SAVED! 🛡️', 0xFF34B082);
        _bump();
      } else if (mode == GameMode.zen) {
        _float(vw / 2, vh * 0.55, 'Try again! ☁️', 0xFF4A99C4);
      } else {
        _gameOver('Oops! That fluffy pancake slid off the plate.');
      }
    }
  }

  void _land(Pancake f, Pancake top, int topIdx, double dx, double topY) {
    final prevCom = comOffset;
    f
      ..offsetX = top.offsetX + dx * 0.92
      ..y = top.y - pancakeRise
      ..squash = 0.68
      ..flop = -0.9
      ..flopVel = 0.28
      ..rot = 0;
    stack.add(f);

    // A soft jiggle runs down through the pancakes underneath.
    for (var j = 0; j < 3; j++) {
      final i = topIdx - j;
      if (i < 0) break;
      final t = stack[i];
      t.squash = min(t.squash, 0.84 + j * 0.045);
      t.flopVel += (0.24 - j * 0.06) * (j.isEven ? 1 : -1);
    }

    if (isPerfect(dx)) {
      combo += 1;
      final gain = save.magnetNext ? 2 : 1;
      earnedThisRun += gain;
      save.stars += gain;
      wobbleAmp = max(0, wobbleAmp - 4);
      plateHappy = 45;
      audio.perfect(combo);
      _burst(f.x, topY, 0xFFFFD166, 14, ParticleKind.star);
      _burst(f.x, topY, 0xFFFF8FB8, 8, ParticleKind.heart);
      _float(f.x, topY - 26, combo >= 3 ? 'SUPER x$combo!' : 'PERFECT!');
    } else {
      combo = 1;
      wobbleAmp = min(26, wobbleAmp + dx.abs() * 0.14);
      audio.plop();
      _burst(f.x, topY, 0xFFFFFDF5, 8, ParticleKind.puff);
      _float(f.x, topY - 22, 'NICE!', 0xFFB57B4A);
    }

    if (f.special == 'golden') {
      earnedThisRun += 2;
      save.stars += 2;
      audio.levelUp();
      _burst(f.x, topY, 0xFFFFD166, 18, ParticleKind.star);
      _float(f.x, topY - 46, 'GOLDEN! +2 ⭐', 0xFFD98E04);
    } else if (f.special == 'honey') {
      // A sticky honey pancake pulls the tower straight and calms the wobble.
      wobbleAmp *= 0.25;
      stackTilt *= 0.25;
      for (final sp in stack) {
        sp.offsetX *= 0.6;
      }
      audio.perfect(4);
      _burst(f.x, topY, 0xFFFFE082, 14, ParticleKind.heart);
      _float(f.x, topY - 46, 'HONEY STEADY! 🍯', 0xFFC97B0E);
    }
    _checkOrder();

    final newLevel = levelFor(placed);
    if (newLevel > level) {
      level = newLevel;
      earnedThisRun += 1;
      save.stars += 1;
      spatula.speed = spatulaSpeed(level);
      audio.levelUp();
      _burst(vw / 2, vh * 0.35, 0xFFFFD166, 16, ParticleKind.star);
      _float(vw / 2, vh * 0.32, 'LEVEL $level! +1 ⭐', 0xFF37B38E);
    }

    final post = _stability();
    if (stack.length >= 4 && prevCom.abs() > 18 && post.com.abs() < prevCom.abs() - 4) {
      _float(f.x, topY - 46, 'BALANCED! ✨', 0xFF34B082);
      plateHappy = 35;
    }

    if (mode != GameMode.zen &&
        (post.worstRatio >= toppleRatio(precision: precision) ||
            dx.abs() > overhangLimit(top.w, precision: precision))) {
      final pivot = post.pivotIdx == 0 ? topIdx + 1 : min(topIdx + 1, post.pivotIdx);
      _topple(dx != 0 ? dx : post.leanDir.toDouble(),
          'Whoa! That pancake hung too far off the edge!', pivot);
    }

    save.persist();
    _bump();
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:pancake_tower/audio.dart';
import 'package:pancake_tower/data.dart';
import 'package:pancake_tower/game.dart';
import 'package:pancake_tower/rules.dart';
import 'package:pancake_tower/store.dart';

GameEngine newGame() {
  final audio = GameAudio()..muted = true;
  return GameEngine(SaveData(), audio)..setSize(400, 800, 0, 0);
}

/// Plays until the held pancake has been dropped from [x] and has landed or fallen.
void dropAt(GameEngine g, double x) {
  for (var i = 0; i < 400 && g.spatula.holding == null; i++) {
    g.advance(1 / 60);
  }
  g.spatula
    ..x = x
    ..cooldown = 0;
  g.drop();
  g.falling!.x = x;
  for (var i = 0; i < 600 && g.falling != null; i++) {
    g.advance(1 / 60);
  }
}

void main() {
  group('stability', () {
    test('a straight tower is perfectly stable', () {
      final s = analyzeStability([0, 0, 0, 0], [186, 186, 186, 186]);
      expect(s.worstRatio, 0);
    });

    test('one pancake hanging over leans the way it hangs', () {
      final s = analyzeStability([0, 0, 40], [186, 186, 186]);
      expect(s.leanDir, 1);
      expect(s.pivotIdx, 2);
      // 40 over a limit of 186 * 0.24 * 0.97
      expect(s.worstRatio, closeTo(40 / (186 * 0.24 * 0.97), 1e-9));
    });

    test('a staircase tips at the bottom joint', () {
      final s = analyzeStability([0, 30, 60, 90], [186, 186, 186, 186]);
      expect(s.worstRatio, greaterThan(1));
      expect(s.pivotIdx, 1);
    });
  });

  test('landing, level and speed rules', () {
    expect(landTolerance(186), closeTo(63.24, 1e-9));
    expect(isPerfect(14.9), isTrue);
    expect(isPerfect(-15), isFalse);
    expect(levelFor(4), 1);
    expect(levelFor(5), 2);
    expect(spatulaSpeed(1), 2.2);
    expect(spatulaSpeed(20), 5.2);
    expect(nextWidth(1), 186);
    expect(nextWidth(100), 168); // never narrower than base - 18
    expect(isSpecialDrop(6), isTrue);
    expect(isSpecialDrop(7), isFalse);
    expect(customerAt(6).target, 45);
  });

  test('a centred drop lands, scores a perfect and earns a star', () {
    final g = newGame()..startRun();
    dropAt(g, 200);
    expect(g.placed, 1);
    expect(g.combo, 2);
    expect(g.save.stars, 1);
    expect(g.phase, Phase.playing);
  });

  test('a drop far to the side misses and ends the run', () {
    final g = newGame()..startRun();
    GameOverInfo? over;
    g.onGameOver = (o) => over = o;
    dropAt(g, 320);
    expect(g.phase, Phase.over);
    expect(over!.total, 0);
  });

  test('a cushion saves one miss', () {
    final g = newGame()..startRun();
    g.save.cushionCount = 1;
    dropAt(g, 320);
    expect(g.phase, Phase.playing);
    expect(g.save.cushionCount, 0);
  });

  test('an overhanging landing topples the tower, but not in zen', () {
    final g = newGame()..startRun();
    dropAt(g, 255); // 55 off centre: lands, but hangs past 27% of the width
    expect(g.phase, anyOf(Phase.toppling, Phase.over));

    final z = newGame()
      ..mode = GameMode.zen
      ..startRun();
    dropAt(z, 255);
    expect(z.phase, Phase.playing);
    expect(z.placed, 1);
  });

  test('five pancakes feed the bunny and bring the bear', () {
    final g = newGame()..startRun();
    for (var i = 0; i < 5; i++) {
      dropAt(g, g.stackX(g.stack.length - 1));
    }
    expect(g.placed, 5);
    expect(g.customer.name, 'Bear');
    expect(g.save.storyCleared, contains('ch1'));
    expect(g.level, 2);
  });

  test('rush ends after 45 seconds with a bonus', () {
    final g = newGame()
      ..mode = GameMode.rush
      ..startRun();
    for (var i = 0; i < 5; i++) {
      dropAt(g, g.stackX(g.stack.length - 1));
    }
    final before = g.save.stars;
    for (var i = 0; i < 60 * 46 && g.phase != Phase.over; i++) {
      g.advance(1 / 60);
    }
    expect(g.phase, Phase.over);
    expect(g.save.stars, before + 1);
  });

  test('shop purchases cost stars and cannot overspend', () {
    final s = SaveData()..stars = 30;
    expect(s.chooseFlavor(flavors[1]), isTrue); // strawberry, 25
    expect(s.stars, 5);
    expect(s.activeFlavor, 'strawberry');
    expect(s.buyDecor(decorItems[0]), isFalse);
    s.stars = 100;
    expect(s.buyPowerUp(powerUps[2]), isTrue);
    expect(s.buyPowerUp(powerUps[2]), isFalse); // star boost already waiting
    expect(s.stars, 50);
  });
}

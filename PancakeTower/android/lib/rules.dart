/// The rules that decide whether a tower stands, with no drawing or timing in them.
library;

import 'dart:math';

const double pancakeH = 34;
const double pancakeRise = pancakeH - 12; // how much taller each pancake makes the stack
const double baseW = 186;
const double minW = 152;

class Stability {
  const Stability({
    this.worstRatio = 0,
    this.pivotIdx = 0,
    this.leanDir = 0,
    this.signedRatio = 0,
    this.com = 0,
  });

  /// How close the weakest joint is to giving way: 1.0 means it tips.
  final double worstRatio;

  /// The first pancake that would slide off.
  final int pivotIdx;

  /// -1 leaning left, 1 leaning right.
  final int leanDir;
  final double signedRatio;

  /// Centre of mass of everything above the bottom pancake.
  final double com;
}

/// Every pancake has to hold up the centre of mass of all the pancakes above it.
Stability analyzeStability(List<double> offsets, List<double> widths) {
  final n = offsets.length;
  if (n <= 1) return const Stability();
  var worst = 0.0, signed = 0.0;
  var pivot = 0, lean = 0;

  var gSum = 0.0;
  for (var i = 1; i < n; i++) {
    gSum += offsets[i];
  }

  for (var k = 0; k < n - 1; k++) {
    var sub = 0.0;
    final count = n - 1 - k;
    for (var j = k + 1; j < n; j++) {
      sub += offsets[j];
    }
    final diff = sub / count - offsets[k];
    // The safe overhang shrinks a little as more weight rests on the joint.
    final weight = max(0.72, 1 - count * 0.03);
    final limit = widths[k] * 0.24 * weight;
    final ratio = diff.abs() / limit;
    if (ratio > worst) {
      worst = ratio;
      pivot = k + 1;
      lean = diff >= 0 ? 1 : -1;
      signed = (diff / limit).clamp(-1.2, 1.2);
    }
  }
  return Stability(
    worstRatio: worst,
    pivotIdx: pivot,
    leanDir: lean,
    signedRatio: signed,
    com: gSum / (n - 1),
  );
}

/// How far off-centre a pancake may land and still stay on.
double landTolerance(double topWidth) => topWidth * 0.34;

bool isPerfect(double dx) => dx.abs() < 15;

/// A landed pancake hanging this far over tips the tower at once.
double overhangLimit(double topWidth, {required bool precision}) =>
    topWidth * (precision ? 0.21 : 0.27);

double toppleRatio({required bool precision}) => precision ? 0.78 : 1.0;

int levelFor(int placed) => 1 + placed ~/ 5;

/// Spatula speed in pixels per 1/60 s.
double spatulaSpeed(int level) => min(5.2, 2.2 + (level - 1) * 0.42);

/// Pancakes get slightly narrower as the tower grows. [stackLength] counts the base pancake.
double nextWidth(int stackLength) =>
    max(minW, baseW - min(18, (stackLength - 1) * 0.6));

/// Every sixth pancake is a surprise one.
bool isSpecialDrop(int dropsMade) => dropsMade > 1 && dropsMade % 6 == 0;

int rushBonus(int placed) => placed ~/ 5;

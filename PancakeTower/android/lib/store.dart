/// What the player keeps between sessions.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';

class SaveData {
  int best = 0;
  int stars = 0;
  bool muted = false;
  List<String> unlockedFlavors = ['classic'];
  String activeFlavor = 'classic';
  List<String> unlockedDecor = [];
  int honeyCount = 0;
  int cushionCount = 0;
  bool magnetNext = false;
  List<String> storyCleared = [];
  String playerName = 'You';

  static const _key = 'pancake_tower_save_v1';
  SharedPreferences? _prefs;

  Future<void> load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final raw = _prefs!.getString(_key);
      if (raw == null) return;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      best = (m['best'] as num?)?.toInt() ?? 0;
      stars = (m['stars'] as num?)?.toInt() ?? 0;
      muted = m['muted'] == true;
      unlockedFlavors = _strings(m['unlockedFlavors'], ['classic']);
      activeFlavor = m['activeFlavor'] as String? ?? 'classic';
      unlockedDecor = _strings(m['unlockedDecor'], []);
      honeyCount = (m['honeyCount'] as num?)?.toInt() ?? 0;
      cushionCount = (m['cushionCount'] as num?)?.toInt() ?? 0;
      magnetNext = m['magnetNext'] == true;
      storyCleared = _strings(m['storyCleared'], []);
      playerName = m['playerName'] as String? ?? 'You';
      if (!flavors.any((f) => f.id == activeFlavor)) activeFlavor = 'classic';
    } catch (_) {
      // A damaged save just starts fresh.
    }
  }

  static List<String> _strings(Object? v, List<String> fallback) =>
      v is List ? v.whereType<String>().toList() : List.of(fallback);

  void persist() {
    _prefs?.setString(
      _key,
      jsonEncode({
        'best': best,
        'stars': stars,
        'muted': muted,
        'unlockedFlavors': unlockedFlavors,
        'activeFlavor': activeFlavor,
        'unlockedDecor': unlockedDecor,
        'honeyCount': honeyCount,
        'cushionCount': cushionCount,
        'magnetNext': magnetNext,
        'storyCleared': storyCleared,
        'playerName': playerName,
      }),
    );
  }

  /// Buys or puts on a flavor. Returns false when there are too few stars.
  bool chooseFlavor(Flavor f) {
    if (unlockedFlavors.contains(f.id)) {
      activeFlavor = f.id;
    } else {
      if (stars < f.cost) return false;
      stars -= f.cost;
      unlockedFlavors.add(f.id);
      activeFlavor = f.id;
    }
    persist();
    return true;
  }

  bool buyDecor(ShopItem d) {
    if (unlockedDecor.contains(d.id) || stars < d.cost) return false;
    stars -= d.cost;
    unlockedDecor.add(d.id);
    persist();
    return true;
  }

  bool buyPowerUp(ShopItem p) {
    if (stars < p.cost) return false;
    if (p.id == 'magnet' && magnetNext) return false;
    stars -= p.cost;
    if (p.id == 'honey') honeyCount += 1;
    if (p.id == 'cushion') cushionCount += 1;
    if (p.id == 'magnet') magnetNext = true;
    persist();
    return true;
  }
}

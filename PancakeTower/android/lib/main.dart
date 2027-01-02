import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'audio.dart';
import 'data.dart';
import 'game.dart';
import 'painter.dart';
import 'store.dart';
import 'widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const PancakeTowerApp());
}

class PancakeTowerApp extends StatelessWidget {
  const PancakeTowerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Pancake Tower',
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: const Color(0xFFFF6B98)),
        home: const GameScreen(),
      );
}

enum Sheet { none, splash, pause, shop, map, story, board, modes, gameOver }

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final save = SaveData();
  final audio = GameAudio();
  late final GameEngine game = GameEngine(save, audio);
  late final Ticker _ticker;
  final _focus = FocusNode();
  final Map<String, ui.Image> _sprites = {};
  bool _ready = false;
  Duration _last = Duration.zero;

  Sheet sheet = Sheet.splash;
  bool _resumeOnClose = false;
  bool _appActive = true;
  String _shopTab = 'flavors';
  int _storyIdx = 0;
  GameOverInfo? _over;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    game.onGameOver = (info) => setState(() {
          _over = info;
          sheet = Sheet.gameOver;
        });
    _ticker = createTicker((now) {
      final dt = (now - _last).inMicroseconds / 1e6;
      _last = now;
      if (_ready) game.advance(dt.clamp(0.0, 0.1));
    });
    _boot();
  }

  Future<void> _boot() async {
    await save.load();
    audio.muted = save.muted;
    await audio.init();
    for (final file in spriteNames) {
      try {
        final data = await rootBundle.load('assets/images/$file');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        _sprites[file.split('.').first] = (await codec.getNextFrame()).image;
      } catch (_) {
        // A missing picture leaves a gap rather than stopping the game.
      }
    }
    if (!mounted) return;
    setState(() => _ready = true);
    game.showcase();
    _ticker.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    if (!_appActive && sheet == Sheet.none && game.phase == Phase.playing) {
      _open(Sheet.pause);
    }
    _syncMusic();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _syncMusic() => audio.setMusicHeld(!_appActive || game.phase == Phase.paused);

  /// Opens a card over the game, pausing a run in progress.
  void _open(Sheet s) {
    if (sheet == Sheet.none) {
      _resumeOnClose = game.phase == Phase.playing;
      if (_resumeOnClose) game.phase = Phase.paused;
    }
    setState(() => sheet = s);
    _syncMusic();
  }

  /// Closes the card and carries on with the run that was paused for it.
  void _close() {
    if (_resumeOnClose) game.phase = Phase.playing;
    _resumeOnClose = false;
    setState(() => sheet = Sheet.none);
    _syncMusic();
  }

  void _startRun() {
    game.startRun();
    _resumeOnClose = false;
    setState(() => sheet = Sheet.none);
    _syncMusic();
  }

  void _tapThen(VoidCallback action) {
    audio.click();
    action();
  }

  void _toggleMute() {
    save.muted = !save.muted;
    save.persist();
    audio.setMuted(save.muted);
    if (!save.muted) audio.click();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFF5E4),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFF5E4), Color(0xFFFFEAF2), Color(0xFFE7F6FF)],
          ),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: !_ready
                ? const Center(child: Text('🥞', style: TextStyle(fontSize: 56)))
                : LayoutBuilder(builder: (context, box) {
                    final pad = MediaQuery.paddingOf(context);
                    game.setSize(box.maxWidth, box.maxHeight, pad.top, pad.bottom);
                    return Focus(
                      focusNode: _focus,
                      autofocus: true,
                      onKeyEvent: (_, e) {
                        if (e is KeyDownEvent &&
                            sheet == Sheet.none &&
                            (e.logicalKey == LogicalKeyboardKey.space ||
                                e.logicalKey == LogicalKeyboardKey.enter ||
                                e.logicalKey == LogicalKeyboardKey.arrowDown)) {
                          game.drop();
                          return KeyEventResult.handled;
                        }
                        return KeyEventResult.ignored;
                      },
                      child: ClipRect(
                        child: Stack(children: [
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapDown: (_) => game.drop(),
                              child: CustomPaint(painter: KitchenPainter(game, _sprites)),
                            ),
                          ),
                          ValueListenableBuilder<int>(
                            valueListenable: game.hud,
                            builder: (_, _, _) => _hud(pad),
                          ),
                          ..._sheet(),
                        ]),
                      ),
                    );
                  }),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- heads-up display

  Widget _hud(EdgeInsets pad) {
    final String emoji, name, progress;
    switch (game.mode) {
      case GameMode.rush:
        emoji = '⏱️';
        name = 'Rush';
        progress = '${game.rushTimeLeft}s · ${game.placed} 🥞';
      case GameMode.zen:
        emoji = '☁️';
        name = 'Zen';
        progress = '${game.placed} ∞';
      case GameMode.precision:
        emoji = '🎯';
        name = 'Exact';
        progress = 'Combo x${game.combo}';
      case GameMode.story:
        final c = game.customer;
        emoji = c.emoji;
        name = c.name;
        progress = '${game.placed} / ${c.target} 🥞';
    }

    return Stack(children: [
      // Header strip with its pastel trim.
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: IgnorePointer(
          ignoring: sheet != Sheet.none,
          child: Column(children: [
            Container(
              padding: EdgeInsets.fromLTRB(14, pad.top + 10, 14, 8),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFFFDF5), Color(0xFFFFF5E3)],
                ),
                boxShadow: [BoxShadow(color: Color(0x1F7B4A2D), offset: Offset(0, 6), blurRadius: 14)],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Pill(
                    colors: const [Color(0xFFFFE8A6), Color(0xFFFFD584)],
                    padding: const EdgeInsets.fromLTRB(6, 4, 14, 4),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Text('⭐', style: TextStyle(fontSize: 22, height: 1.1)),
                      const SizedBox(width: 6),
                      OutlinedText('${save.stars}',
                          size: 21, fill: Colors.white, outline: const Color(0xFFB56F1A), width: 1.5),
                    ]),
                  ),
                  const _Logo(),
                  Chunky(
                    label: 'Pause game',
                    onTap: () {
                      if (game.phase == Phase.playing) _tapThen(() => _open(Sheet.pause));
                    },
                    colors: const [Color(0xFFFFA3B2), Color(0xFFF26B83)],
                    shadow: const Color(0xFFC44761),
                    radius: 15,
                    depth: 4,
                    borderWidth: 2.5,
                    width: 46,
                    height: 46,
                    padding: EdgeInsets.zero,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      for (var i = 0; i < 2; i++)
                        Container(
                          width: 5,
                          height: 18,
                          margin: const EdgeInsets.symmetric(horizontal: 2.5),
                          decoration:
                              BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
                        ),
                    ]),
                  ),
                ],
              ),
            ),
            Container(
              height: 6,
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [
                  Color(0xFFA9E6DA),
                  Color(0xFFF7A8C4),
                  Color(0xFFF7A8C4),
                  Color(0xFFA9E6DA),
                ]),
              ),
            ),
            const SizedBox(height: 6),
            Pill(
              colors: const [Colors.white, Color(0xFFFCEEF4)],
              border: const Color(0xFFA9E6DA),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
              child: Text('LEVEL ${game.level}', style: txt(13, const Color(0xFF8B573A))),
            ),
            const SizedBox(height: 5),
            Pill(
              colors: const [Color(0xFFFFF7DC), Color(0xFFEDE2FF)],
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 1),
              child: Text('COMBO x${game.combo}',
                  style: txt(12, game.combo > 1 ? pink : const Color(0xFF8B573A))),
            ),
          ]),
        ),
      ),

      // Who we are cooking for.
      Positioned(
        top: pad.top + 96,
        left: 10,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 4, 12, 4),
            decoration: BoxDecoration(
              color: const Color(0xF0FFFDF5),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: const [BoxShadow(color: Color(0x247B4A2D), offset: Offset(0, 4), blurRadius: 10)],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(emoji, style: const TextStyle(fontSize: 24, height: 1.1)),
              const SizedBox(width: 6),
              Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(name.toUpperCase(), style: txt(10, softBrown, height: 1.1)),
                Text(progress, style: txt(12, pink, height: 1.15)),
              ]),
            ]),
          ),
        ),
      ),

      // Boosts in hand.
      Positioned(
        top: pad.top + 96,
        right: 12,
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (save.magnetNext) const _Boost('2x ⭐ ON', active: true),
          if (save.cushionCount > 0) _Boost('🛡️ x${save.cushionCount}', active: true),
          if (save.honeyCount > 0)
            GestureDetector(
              onTap: sheet == Sheet.none ? game.useHoney : null,
              child: _Boost('🍯 x${save.honeyCount} Use'),
            ),
        ]),
      ),

      // Bottom bar: the big DROP button and four round chips.
      Positioned(
        left: 0,
        right: 0,
        bottom: pad.bottom + 12,
        child: IgnorePointer(
          ignoring: sheet != Sheet.none,
          child: Stack(alignment: Alignment.bottomCenter, children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 12,
              child: Container(
                height: 6,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [Color(0xFFF7A8C4), Color(0xFFFFD8E6), Color(0xFFC7AEF8)]),
                  border: Border.symmetric(horizontal: const BorderSide(color: Colors.white, width: 1.5)),
                ),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    _chip('🗺️', 'Breakfast Story Path', const [Color(0xFFD5F5FF), Color(0xFF8BD8FA)],
                        const Color(0x59358DBD), () => _open(Sheet.map)),
                    const SizedBox(height: 6),
                    _chip('🛍️', 'Kitchen Star Shop', const [Color(0xFFFFF3BF), Color(0xFFFFD670)],
                        const Color(0x59C48A2D), () => _open(Sheet.shop)),
                  ]),
                ),
                Chunky(
                  label: 'Drop pancake',
                  onTap: game.drop,
                  colors: const [Color(0xFFFFA2BF), Color(0xFFFF6B98), Color(0xFFF15486)],
                  shadow: pinkShadow,
                  radius: 26,
                  depth: 7,
                  borderWidth: 3.5,
                  padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 9),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('DROP!', style: txt(30, Colors.white, weight: FontWeight.w900)),
                    const SizedBox(width: 8),
                    const Text('🥞', style: TextStyle(fontSize: 26)),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    _chip('🏆', 'Leaderboard', const [Color(0xFFFFE8A3), Color(0xFFFFB84D)],
                        const Color(0x59C27A16), () => _open(Sheet.board)),
                    const SizedBox(height: 6),
                    _chip(save.muted ? '🔇' : '🔊', 'Toggle sound',
                        const [Color(0xFFFFFDF5), Color(0xFFFFFDF5)], const Color(0x297B4A2D), _toggleMute,
                        click: false),
                  ]),
                ),
              ],
            ),
          ]),
        ),
      ),
    ]);
  }

  Widget _chip(String emoji, String label, List<Color> colors, Color shadow, VoidCallback onTap,
          {bool click = true}) =>
      Chunky(
        label: label,
        onTap: click ? () => _tapThen(onTap) : onTap,
        colors: colors,
        shadow: shadow,
        circle: true,
        depth: 3,
        borderWidth: 2.5,
        width: 44,
        height: 44,
        padding: EdgeInsets.zero,
        child: Text(emoji, style: const TextStyle(fontSize: 19)),
      );

  // ---------------------------------------------------------------- cards

  List<Widget> _sheet() {
    switch (sheet) {
      case Sheet.none:
        return const [];
      case Sheet.splash:
        return [_splash()];
      case Sheet.pause:
        return [
          ModalCard(children: [
            const Text('☕', style: TextStyle(fontSize: 52)),
            Text('Take a Break!', style: txt(27, brown, weight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text('Your pancake tower is waiting warmly on the plate.',
                textAlign: TextAlign.center, style: txt(15, softBrown, weight: FontWeight.w600)),
            const SizedBox(height: 16),
            CardButton('RESUME ▶', onTap: () => _tapThen(_close)),
            const SizedBox(height: 6),
            CardButton('CHANGE MODE 🎮',
                colors: blueButton, shadow: blueShadow, onTap: () => _tapThen(() => setState(() => sheet = Sheet.modes))),
            const SizedBox(height: 6),
            CardButton('RESTART ↻', colors: mintButton, shadow: mintShadow, onTap: () => _tapThen(_startRun)),
          ]),
        ];
      case Sheet.shop:
        return [_shop()];
      case Sheet.map:
        return [_map()];
      case Sheet.story:
        return [_story()];
      case Sheet.board:
        return [_board()];
      case Sheet.modes:
        return [_modes()];
      case Sheet.gameOver:
        final o = _over!;
        return [
          ModalCard(children: [
            const Text('🍓', style: TextStyle(fontSize: 52)),
            Text('Yummy Stack!', style: txt(27, brown, weight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text(o.message, textAlign: TextAlign.center, style: txt(15, softBrown, weight: FontWeight.w600)),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: StatBox('Pancakes', '${o.total}', const Color(0xFFFFEAF2))),
              const SizedBox(width: 10),
              Expanded(child: StatBox('Earned', '+${o.earned} ⭐', const Color(0xFFFFF2C4))),
            ]),
            const SizedBox(height: 10),
            StatBox('Personal Best', '${o.best} pancakes', const Color(0xFFE3F9F1)),
            const SizedBox(height: 16),
            CardButton('STACK AGAIN!', onTap: () => _tapThen(_startRun)),
          ]),
        ];
    }
  }

  Widget _splash() {
    final art = _sprites['splash_art'];
    final pad = MediaQuery.paddingOf(context);
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0xFFFFF6E3),
        child: Stack(fit: StackFit.expand, children: [
          if (art != null) RawImage(image: art, fit: BoxFit.cover),
          Padding(
            padding: EdgeInsets.fromLTRB(22, pad.top + 40, 22, pad.bottom + 30),
            child: Column(children: [
              const OutlinedText('PANCAKE', size: 50, fill: Color(0xFFFFD970), width: 3.5),
              const SizedBox(height: 4),
              Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('🥞', style: TextStyle(fontSize: 30)),
                const SizedBox(width: 4),
                for (final (ch, color) in const [
                  ('T', Color(0xFFFFB36E)),
                  ('O', Color(0xFFFF8FB8)),
                  ('W', Color(0xFFFFE169)),
                  ('E', Color(0xFF7FDDB7)),
                  ('R', Color(0xFF8AC8FF)),
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: OutlinedText(ch, size: 46, fill: color, width: 3.5),
                  ),
                const SizedBox(width: 4),
                const Text('🍓', style: TextStyle(fontSize: 30)),
              ]),
              const SizedBox(height: 10),
              Pill(
                colors: const [Color(0xEBFFFDF5), Color(0xEBFFFDF5)],
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
                child: Text('✨ The Great Breakfast Journey! ✨', style: txt(14, pink)),
              ),
              const Spacer(),
              Chunky(
                label: 'Play',
                onTap: () {
                  audio.levelUp();
                  audio.startMusic();
                  game.phase = Phase.playing;
                  setState(() => sheet = Sheet.none);
                  _syncMusic();
                },
                colors: const [Color(0xFFFFA5C2), Color(0xFFFF6696), Color(0xFFEE4F82)],
                shadow: const Color(0xFFC73F6C),
                radius: 30,
                depth: 8,
                borderWidth: 4,
                padding: const EdgeInsets.symmetric(horizontal: 54, vertical: 13),
                child: Text('PLAY! ▶', style: txt(32, Colors.white, weight: FontWeight.w900)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _shop() {
    final List<Widget> cards;
    if (_shopTab == 'flavors') {
      cards = [
        for (final f in flavors)
          GridCard(
            active: save.activeFlavor == f.id,
            onTap: () {
              final owned = save.unlockedFlavors.contains(f.id);
              if (save.chooseFlavor(f)) {
                owned ? audio.click() : audio.levelUp();
              } else {
                audio.tumble();
              }
              setState(() {});
            },
            children: [
              Image.asset('assets/images/${f.sprite}.png', width: 68, height: 40, fit: BoxFit.contain),
              const SizedBox(height: 4),
              Text(f.name, style: txt(13, brown)),
              const SizedBox(height: 4),
              Tag(
                save.activeFlavor == f.id
                    ? 'Using ✓'
                    : save.unlockedFlavors.contains(f.id)
                        ? 'Equip'
                        : '${f.cost} ⭐',
                good: save.unlockedFlavors.contains(f.id),
              ),
            ],
          ),
      ];
    } else if (_shopTab == 'decor') {
      cards = [
        for (final d in decorItems)
          GridCard(
            active: save.unlockedDecor.contains(d.id),
            onTap: () {
              if (save.unlockedDecor.contains(d.id)) {
                audio.click();
              } else if (save.buyDecor(d)) {
                audio.levelUp();
              } else {
                audio.tumble();
              }
              setState(() {});
            },
            children: [
              Text(d.emoji, style: const TextStyle(fontSize: 30, height: 1.1)),
              Text(d.name, style: txt(13, brown)),
              Text(d.desc, style: txt(10, softBrown, weight: FontWeight.w600)),
              const SizedBox(height: 4),
              Tag(save.unlockedDecor.contains(d.id) ? 'Active ✓' : '${d.cost} ⭐',
                  good: save.unlockedDecor.contains(d.id)),
            ],
          ),
      ];
    } else {
      cards = [
        for (final p in powerUps)
          GridCard(
            active: false,
            onTap: () {
              if (p.id == 'magnet' && save.magnetNext) {
                audio.click();
              } else if (save.buyPowerUp(p)) {
                audio.levelUp();
              } else {
                audio.tumble();
              }
              setState(() {});
            },
            children: [
              Text(p.emoji, style: const TextStyle(fontSize: 30, height: 1.1)),
              Text(p.name, style: txt(13, brown)),
              Text(p.desc, style: txt(10, softBrown, weight: FontWeight.w600)),
              const SizedBox(height: 4),
              Tag('${p.cost} ⭐ (${switch (p.id) {
                'honey' => 'Owned: ${save.honeyCount}',
                'cushion' => 'Owned: ${save.cushionCount}',
                _ => save.magnetNext ? 'Active!' : 'Ready',
              }})'),
            ],
          ),
      ];
    }

    return ModalCard(wide: true, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text('🛍️ Star Shop', style: txt(23, brown, weight: FontWeight.w900)),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF2C4),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: Text('⭐ ${save.stars}', style: txt(15, const Color(0xFF8A520D))),
        ),
      ]),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: const Color(0xFFF6E9DA), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          for (final (id, label) in const [
            ('flavors', '🥞 Flavors'),
            ('decor', '🎈 Decor'),
            ('powerups', '✨ Boosts'),
          ])
            Expanded(
              child: GestureDetector(
                onTap: () => _tapThen(() => setState(() => _shopTab = id)),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: _shopTab == id ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(label,
                      textAlign: TextAlign.center,
                      style: txt(12, _shopTab == id ? pink : const Color(0xFF8C6349))),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 10),
      _grid(cards),
      const SizedBox(height: 14),
      CardButton('BACK TO KITCHEN',
          size: 18, colors: mintButton, shadow: mintShadow, onTap: () => _tapThen(_close)),
    ]);
  }

  /// Two cards to a row, each as tall as its neighbour.
  Widget _grid(List<Widget> cards) => Column(children: [
        for (var i = 0; i < cards.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: cards[i]),
                const SizedBox(width: 10),
                Expanded(child: i + 1 < cards.length ? cards[i + 1] : const SizedBox()),
              ]),
            ),
          ),
      ]);

  Widget _map() => ModalCard(wide: true, children: [
        const Text('🗺️', style: TextStyle(fontSize: 38)),
        Text('Breakfast Journey', style: txt(22, brown, weight: FontWeight.w900)),
        const SizedBox(height: 2),
        Text('Stack tall to feed every hungry friend on the path!',
            textAlign: TextAlign.center, style: txt(13, softBrown, weight: FontWeight.w600)),
        const SizedBox(height: 10),
        for (var i = 0; i < customers.length; i++) _mapRow(i),
        const SizedBox(height: 8),
        CardButton('KEEP STACKING!',
            size: 18, colors: mintButton, shadow: mintShadow, onTap: () => _tapThen(_close)),
      ]);

  Widget _mapRow(int i) {
    final c = customers[i];
    final cleared = save.storyCleared.contains(c.id);
    final current = i == game.customerIdx && game.mode == GameMode.story;
    final locked = !cleared && !current && i > game.customerIdx;
    return Opacity(
      opacity: locked ? 0.6 : 1,
      child: GestureDetector(
        onTap: () => _tapThen(() => setState(() {
              _storyIdx = i;
              sheet = Sheet.story;
            })),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: cleared
                ? const Color(0xFFEDFAF3)
                : current
                    ? const Color(0xFFFFF0F6)
                    : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              width: 2.5,
              color: cleared
                  ? const Color(0xFF7ED8B2)
                  : current
                      ? const Color(0xFFFF7DA8)
                      : const Color(0xFFF0DFCC),
            ),
          ),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E6),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: Text(c.emoji, style: const TextStyle(fontSize: 20)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.title, style: txt(13, brown)),
                Text(c.story, style: txt(11, softBrown, weight: FontWeight.w500, height: 1.25)),
              ]),
            ),
            const SizedBox(width: 6),
            Tag(cleared ? 'Done ✓' : '${c.target} 🥞', good: cleared),
          ]),
        ),
      ),
    );
  }

  Widget _story() {
    final c = customers[_storyIdx];
    return ModalCard(wide: true, children: [
      Text(c.emoji, style: const TextStyle(fontSize: 46)),
      Text(c.title, textAlign: TextAlign.center, style: txt(21, brown, weight: FontWeight.w900)),
      const SizedBox(height: 2),
      Text('Order: ${c.target} pancakes · Reward: +${c.bonus} ⭐', style: txt(12, pink)),
      const SizedBox(height: 8),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF9EC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFEBC79B), width: 2),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final b in c.beats)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Text(b, style: txt(12, brown, weight: FontWeight.w600, height: 1.35)),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      CardButton('COOK FOR FRIEND! ▶',
          size: 18,
          onTap: () => _tapThen(() {
                game.startChapter(_storyIdx);
                _resumeOnClose = false;
                setState(() => sheet = Sheet.none);
                _syncMusic();
              })),
      const SizedBox(height: 6),
      Chunky(
        onTap: () => _tapThen(() => setState(() => sheet = Sheet.map)),
        colors: const [Colors.white, Colors.white],
        shadow: const Color(0xFFDEC6AE),
        border: const Color(0xFFF0DFCC),
        depth: 4,
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        child: Text('← Back to Map', style: txt(17, const Color(0xFF8B573A))),
      ),
    ]);
  }

  Widget _board() {
    final me = save.playerName.isEmpty ? 'You' : save.playerName;
    final rows = [
      for (final r in rivals) (r.name, r.score, r.avatar, false),
      (me, save.best, '⭐', true),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return ModalCard(wide: true, children: [
      const Text('🏆', style: TextStyle(fontSize: 38)),
      Text('Top Pancake Stackers', style: txt(22, brown, weight: FontWeight.w900)),
      const SizedBox(height: 8),
      TextFormField(
        initialValue: me,
        maxLength: 16,
        textAlign: TextAlign.center,
        style: txt(14, brown, weight: FontWeight.w700),
        decoration: InputDecoration(
          counterText: '',
          isDense: true,
          hintText: 'Your cute nickname!',
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFF0DFCC), width: 2),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFFF7DA8), width: 2),
          ),
        ),
        onChanged: (v) {
          final cleaned = v.trim();
          save.playerName = cleaned.isEmpty ? 'You' : cleaned;
          save.persist();
          setState(() {});
        },
      ),
      const SizedBox(height: 8),
      for (var i = 0; i < rows.length; i++)
        Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: rows[i].$4 ? const Color(0xFFFFF0F6) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: rows[i].$4 ? const Color(0xFFFF7DA8) : const Color(0xFFF0DFCC), width: 2),
          ),
          child: Row(children: [
            SizedBox(
              width: 26,
              child: Text(const ['🥇', '🥈', '🥉'].elementAtOrNull(i) ?? '${i + 1}',
                  textAlign: TextAlign.center, style: txt(14, brown)),
            ),
            const SizedBox(width: 8),
            Text(rows[i].$3, style: const TextStyle(fontSize: 17)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(rows[i].$1, overflow: TextOverflow.ellipsis, style: txt(13, brown)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration:
                  BoxDecoration(color: const Color(0xFFFFF2C4), borderRadius: BorderRadius.circular(999)),
              child: Text('${rows[i].$2} 🥞', style: txt(12, const Color(0xFF8A520D))),
            ),
          ]),
        ),
      const SizedBox(height: 6),
      CardButton('BACK TO KITCHEN',
          size: 18, colors: mintButton, shadow: mintShadow, onTap: () => _tapThen(_close)),
    ]);
  }

  Widget _modes() => ModalCard(wide: true, children: [
        const Text('🎮', style: TextStyle(fontSize: 36)),
        Text('Choose a Mode', style: txt(22, brown, weight: FontWeight.w900)),
        const SizedBox(height: 10),
        _grid([
          for (final m in modes)
            GridCard(
              active: game.mode == m.mode,
              onTap: () => _tapThen(() => setState(() => game.mode = m.mode)),
              children: [
                Text(m.icon, style: const TextStyle(fontSize: 24, height: 1.1)),
                Text(m.name, style: txt(13, brown)),
                Text(m.desc,
                    textAlign: TextAlign.center, style: txt(10, softBrown, weight: FontWeight.w600)),
              ],
            ),
        ]),
        const SizedBox(height: 4),
        CardButton('PLAY!', size: 18, colors: mintButton, shadow: mintShadow, onTap: () => _tapThen(_startRun)),
      ]);
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        const OutlinedText('PANCAKE', size: 21, fill: Color(0xFFFFD875)),
        const SizedBox(height: 1),
        Row(mainAxisSize: MainAxisSize.min, children: [
          const Text('🥞', style: TextStyle(fontSize: 14)),
          const SizedBox(width: 3),
          for (final (ch, color) in const [
            ('T', Color(0xFFFFB36E)),
            ('O', Color(0xFFFF8FB8)),
            ('W', Color(0xFFFFE169)),
            ('E', Color(0xFF7FDDB7)),
            ('R', Color(0xFF8AC8FF)),
          ])
            OutlinedText(ch, size: 20, fill: color, width: 1.8),
          const SizedBox(width: 3),
          const Text('🍓', style: TextStyle(fontSize: 14)),
        ]),
      ]);
}

class _Boost extends StatelessWidget {
  const _Boost(this.text, {this.active = false});
  final String text;
  final bool active;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 5),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active ? null : const Color(0xF2FFF5CC),
          gradient: active ? const LinearGradient(colors: [Color(0xFFFFE484), Color(0xFFFFB8D8)]) : null,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const [BoxShadow(color: Color(0x40B57A1A), offset: Offset(0, 3))],
        ),
        child: Text(text, style: txt(12, Color(active ? 0xFF6B324B : 0xFF8A520D))),
      );
}

/// The bubbly pastel building blocks shared by the heads-up display and the cards.
library;

import 'package:flutter/material.dart';

const brown = Color(0xFF7B4A2D);
const softBrown = Color(0xFF9A6D53);
const pink = Color(0xFFD9487A);

TextStyle txt(double size, Color color, {FontWeight weight = FontWeight.w800, double? height}) =>
    TextStyle(fontSize: size, color: color, fontWeight: weight, height: height, letterSpacing: 0.3);

/// Text with a coloured outline, like the game's logo.
class OutlinedText extends StatelessWidget {
  const OutlinedText(this.text,
      {super.key, required this.size, required this.fill, this.outline = const Color(0xFF8B4E2D), this.width = 2});

  final String text;
  final double size, width;
  final Color fill, outline;

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(fontSize: size, fontWeight: FontWeight.w900, height: 1, letterSpacing: 0.5);
    return Stack(children: [
      Text(text,
          style: base.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = width * 2
                ..strokeJoin = StrokeJoin.round
                ..color = outline)),
      Text(text, style: base.copyWith(color: fill)),
    ]);
  }
}

/// A raised, squishy button: it sinks onto its shadow while pressed.
class Chunky extends StatefulWidget {
  const Chunky({
    super.key,
    required this.onTap,
    required this.child,
    required this.colors,
    required this.shadow,
    this.radius = 22,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    this.depth = 5,
    this.border = Colors.white,
    this.borderWidth = 3,
    this.width,
    this.height,
    this.circle = false,
    this.label,
  });

  final VoidCallback onTap;
  final Widget child;
  final List<Color> colors;
  final Color shadow, border;
  final double radius, depth, borderWidth;
  final EdgeInsets padding;
  final double? width, height;
  final bool circle;
  final String? label;

  @override
  State<Chunky> createState() => _ChunkyState();
}

class _ChunkyState extends State<Chunky> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final d = _down ? widget.depth - 2 : 0.0;
    final shape = widget.circle ? BoxShape.circle : BoxShape.rectangle;
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: Padding(
          padding: EdgeInsets.only(top: d, bottom: widget.depth - d),
          child: Container(
            width: widget.width,
            height: widget.height,
            padding: widget.padding,
            alignment: widget.width != null || widget.height != null ? Alignment.center : null,
            decoration: BoxDecoration(
              shape: shape,
              borderRadius: widget.circle ? null : BorderRadius.circular(widget.radius),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: widget.colors,
              ),
              border: Border.all(color: widget.border, width: widget.borderWidth),
              boxShadow: [
                BoxShadow(color: widget.shadow, offset: Offset(0, widget.depth - d)),
              ],
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

const pinkButton = [Color(0xFFFFA2BF), Color(0xFFFF6B98)];
const pinkShadow = Color(0xFFCE4572);
const mintButton = [Color(0xFF9CE7D7), Color(0xFF58C8AF)];
const mintShadow = Color(0xFF379982);
const blueButton = [Color(0xFFA9E6FF), Color(0xFF5BC4F5)];
const blueShadow = Color(0xFF3194C7);

/// A full-width button for the cards.
class CardButton extends StatelessWidget {
  const CardButton(this.text,
      {super.key, required this.onTap, this.colors = pinkButton, this.shadow = pinkShadow, this.size = 21});

  final String text;
  final VoidCallback onTap;
  final List<Color> colors;
  final Color shadow;
  final double size;

  @override
  Widget build(BuildContext context) => Chunky(
        onTap: onTap,
        colors: colors,
        shadow: shadow,
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Text(text, textAlign: TextAlign.center, style: txt(size, Colors.white, weight: FontWeight.w900)),
      );
}

/// The cream card every pop-up sits in, over a dimmed kitchen.
class ModalCard extends StatelessWidget {
  const ModalCard({super.key, required this.children, this.wide = false});

  final List<Widget> children;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: GestureDetector(
        onTap: () {}, // taps on the dimmed kitchen do nothing
        child: ColoredBox(
          color: const Color(0x8C5E3E2E),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.7, end: 1),
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutBack,
                  builder: (_, s, child) => Transform.scale(scale: s, child: child),
                  child: Container(
                    constraints: BoxConstraints(maxWidth: wide ? 340 : 310),
                    padding: EdgeInsets.symmetric(horizontal: wide ? 18 : 22, vertical: wide ? 20 : 26),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFFFFFDF8), Color(0xFFFFF4E4)],
                      ),
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(color: Colors.white, width: 4),
                      boxShadow: const [
                        BoxShadow(color: Color(0x40A8724E), offset: Offset(0, 10)),
                        BoxShadow(color: Color(0x474A2A18), offset: Offset(0, 22), blurRadius: 44),
                      ],
                    ),
                    child: Column(mainAxisSize: MainAxisSize.min, children: children),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StatBox extends StatelessWidget {
  const StatBox(this.label, this.value, this.color, {super.key});
  final String label, value;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white, width: 2.5),
        ),
        child: Column(children: [
          Text(label.toUpperCase(), style: txt(11, softBrown)),
          const SizedBox(height: 2),
          Text(value, style: txt(23, brown, weight: FontWeight.w900)),
        ]),
      );
}

class Pill extends StatelessWidget {
  const Pill({super.key, required this.child, required this.colors, this.border = Colors.white, this.padding});
  final Widget child;
  final List<Color> colors;
  final Color border;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding ?? const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: border, width: 2.5),
          boxShadow: const [BoxShadow(color: Color(0x1F7B4A2D), offset: Offset(0, 3))],
        ),
        child: child,
      );
}

/// A tile in the shop and mode grids.
class GridCard extends StatelessWidget {
  const GridCard({super.key, required this.onTap, required this.active, required this.children});
  final VoidCallback onTap;
  final bool active;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            color: active ? const Color(0xFFFFF0F6) : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: active ? const Color(0xFFFF7DA8) : const Color(0xFFF0DFCC), width: 2.5),
            boxShadow: active ? const [BoxShadow(color: Color(0xFFF4A7C2), offset: Offset(0, 3))] : null,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      );
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.good = false});
  final String text;
  final bool good;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: good ? const Color(0xFFE3F9F1) : const Color(0xFFFFF2C4),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(text,
            textAlign: TextAlign.center,
            style: txt(11, good ? const Color(0xFF2D8A6B) : const Color(0xFF9C6615))),
      );
}

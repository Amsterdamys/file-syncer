/// What a film is played with, white over its picture: the tutorial's
/// (`tutorial_page.dart`), and one of the user's own (`view_page.dart`).
library;

import 'package:flutter/material.dart';

import 'symbols.dart';
import 'tutorial.dart' show clock;

/// A round-cornered square button over the film: a white symbol, named
/// by its [label] for a long press, a pointer and a screen reader.
class FilmButton extends StatelessWidget {
  const FilmButton({
    super.key,
    required this.symbol,
    required this.label,
    required this.onPressed,
    this.size = 44,
    this.lit = false,
    this.backed = false,
  });

  final Symbol symbol;
  final String label;
  final VoidCallback onPressed;
  final double size;

  /// What it switches is on.
  final bool lit;

  /// Stands alone over the picture, on a shade of its own.
  final bool backed;

  @override
  Widget build(BuildContext context) {
    final big = size > 44;
    return IconButton(
      tooltip: label,
      onPressed: onPressed,
      icon: SymbolIcon(symbol, size: big ? 30 : 22, color: Colors.white),
      style: IconButton.styleFrom(
        fixedSize: Size.square(size),
        minimumSize: Size.square(size),
        padding: EdgeInsets.zero,
        backgroundColor: big || backed
            ? const Color(0x99000000)
            : (lit ? Colors.white24 : Colors.transparent),
        highlightColor: Colors.white24,
        hoverColor: Colors.white12,
        focusColor: Colors.white24,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(big ? size / 2 : 10),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
      ),
    );
  }
}

/// The bar that says how far a film is, and goes to any place in it: [at]
/// of [length], in milliseconds. While it is dragged it tells [onDrag],
/// and [onSeek] where it was let go.
class FilmSlider extends StatelessWidget {
  const FilmSlider({
    super.key,
    required this.length,
    required this.at,
    required this.onDrag,
    required this.onSeek,
  });

  final double length;
  final double at;
  final ValueChanged<double> onDrag;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) => SliderTheme(
    data: SliderThemeData(
      trackHeight: 3,
      activeTrackColor: Colors.white,
      inactiveTrackColor: Colors.white30,
      thumbColor: Colors.white,
      overlayColor: Colors.white24,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
    ),
    child: Slider(
      max: length,
      value: at,
      semanticFormatterCallback: (value) =>
          clock(Duration(milliseconds: value.round())),
      onChanged: onDrag,
      onChangeEnd: onSeek,
    ),
  );
}

/// How far a film is, in words: "0:12 / 1:30".
class FilmTime extends StatelessWidget {
  const FilmTime(this.words, {super.key});

  final String words;

  @override
  Widget build(BuildContext context) => Text(
    words,
    maxLines: 1,
    softWrap: false,
    style: const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: Colors.white,
      fontFeatures: [FontFeature.tabularFigures()],
    ),
  );
}

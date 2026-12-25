/// Paints the app's own screens into pictures, for `designs/screenshots/`.
///
/// A scene is a widget test: it tells the fakes of `test/fakes.dart` what
/// to say, opens a screen on a [Stage] and takes a [Stage.shot]. Nothing
/// is sent or received. `designs/screenshots/README.md` says how to run
/// the scenes and what they need.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/system_pictures.dart';
import 'package:screensync/src/widgets.dart';

/// Where the pictures go: `OUT`, or `build/pictures` in the app's folder.
final String picturesOut =
    Platform.environment['OUT'] ?? '${Directory.current.path}/build/pictures';

/// The folder with Android's own fonts for emoji and symbols
/// (`NotoColorEmoji.ttf`, `NotoSansSymbols-Regular-Subsetted.ttf`, pulled
/// from a phone's `/system/fonts`): `FONTS`. Without it the phone's
/// pictures show boxes where such a sign stands.
final String? _androidFonts = Platform.environment['FONTS'];

/// How large the system's text is, for every scene of a run: `SCALE`
/// (2 is Android's largest).
final double _scale = double.parse(Platform.environment['SCALE'] ?? '1');

/// Another size of the phone's screen, in points: `PHONE`, as `914x411`
/// (a phone on its side) or `800x1280` (a tablet).
final Size? _phoneSize = switch (Platform.environment['PHONE']?.split('x')) {
  [final w, final h] => Size(double.parse(w), double.parse(h)),
  _ => null,
};

const _emoji = 'PaintEmoji';
const _symbols = 'PaintSymbols';
const _macFont = '.AppleSystemUIFont';

Future<void>? _fontsLoaded;

Future<void> _font(String family, List<String> files) async {
  final loader = FontLoader(family);
  var any = false;
  for (final path in files) {
    final file = File(path);
    if (!file.existsSync()) continue;
    loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    any = true;
  }
  if (any) await loader.load();
}

Future<void> _loadFonts() async {
  // Flutter's own Roboto and icons lie near the engine that runs the test.
  var dir = File(Platform.resolvedExecutable).parent;
  Directory? material;
  for (var up = 0; up < 6 && material == null; up++) {
    final candidate = Directory('${dir.path}/material_fonts');
    if (candidate.existsSync()) material = candidate;
    dir = dir.parent;
  }
  if (material == null) {
    throw StateError('Roboto not found near ${Platform.resolvedExecutable}');
  }
  await _font('Roboto', [
    for (final weight in ['Light', 'Regular', 'Medium', 'Bold', 'Black'])
      '${material.path}/Roboto-$weight.ttf',
  ]);
  await _font('MaterialIcons', ['${material.path}/MaterialIcons-Regular.otf']);
  // The Mac's font, also under the names an iPhone's texts ask for.
  for (final name in [
    _macFont,
    'CupertinoSystemText',
    'CupertinoSystemDisplay',
  ]) {
    await _font(name, ['/System/Library/Fonts/SFNS.ttf']);
  }
  await _font('${_emoji}Mac', ['/System/Library/Fonts/Apple Color Emoji.ttc']);
  final android = _androidFonts;
  if (android != null) {
    await _font('${_emoji}Phone', ['$android/NotoColorEmoji.ttf']);
    await _font(_symbols, ['$android/NotoSansSymbols-Regular-Subsetted.ttf']);
  }
}

/// A scene: a widget test that leaves the test's own switches as it found
/// them, which a picture needs otherwise (shadows, the system it is).
void scene(String name, Future<void> Function(WidgetTester tester) body) {
  testWidgets(name, (tester) async {
    try {
      await body(tester);
    } finally {
      debugDisableShadows = true;
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

/// Call from `setUpAll`.
Future<void> loadPaintFonts() => _fontsLoaded ??= _loadFonts();

/// The phone's screen or the computer's window, as a picture is taken of
/// it.
class Stage {
  /// An Android phone, at the emulator's size: 1080 x 2400 pixels.
  Stage.phone({this.prefix = 'android', this.apple = false})
    : phone = true,
      size = _phoneSize ?? const Size(1080 / 2.625, 2400 / 2.625),
      ratio = _phoneSize == null ? 2.625 : 1.5,
      folder = 'mobile';

  /// The Mac's window: 810 x 620 as at the first start, [compact]
  /// (420 x 540) and [wide] (1190 x 735) where the layout changes.
  Stage.mac({this.size = usual, this.prefix = 'mac'})
    : phone = false,
      apple = true,
      ratio = 2,
      folder = 'desktop';

  static const usual = Size(810, 620);
  static const compact = Size(420, 540);
  static const wide = Size(1190, 735);

  final bool phone;

  /// An iPhone, or the Mac: Apple's font.
  final bool apple;
  final Size size;
  final double ratio;
  final String prefix;
  final String folder;

  final _key = GlobalKey();

  String get _family => apple ? _macFont : 'Roboto';
  List<String> get _fallback => [
    apple ? '${_emoji}Mac' : '${_emoji}Phone',
    _symbols,
  ];

  ThemeData _theme(Brightness brightness) {
    final theme = appTheme(brightness, desktop: !phone);
    return theme.copyWith(
      textTheme: theme.textTheme.apply(fontFamilyFallback: _fallback),
    );
  }

  /// Shows [home] as the app would: in its own frame, in the language and
  /// the look of [app]'s settings (`Appearance.dark` for a dark picture).
  Future<void> open(
    WidgetTester tester, {
    required AppController app,
    required Widget home,
    GlobalKey<NavigatorState>? navigatorKey,
  }) async {
    debugDisableShadows = false;
    if (!phone) {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    } else if (apple) {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    }
    tester.view.physicalSize = size * ratio;
    tester.view.devicePixelRatio = ratio;
    if (_scale != 1) {
      tester.platformDispatcher.textScaleFactorTestValue = _scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }
    if (phone) {
      // The status bar and the handle at the foot, as on the emulator.
      tester.view.padding = const FakeViewPadding(top: 132, bottom: 65);
      tester.view.viewPadding = const FakeViewPadding(top: 132, bottom: 65);
    }
    addTearDown(tester.view.reset);
    final pictures = SystemPictures(app.shell.smallPicture);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _key,
        child: ListenableBuilder(
          listenable: app,
          builder: (context, _) {
            final material = MaterialApp(
              title: 'File Syncer',
              debugShowCheckedModeBanner: false,
              navigatorKey: navigatorKey,
              locale: localeOf(app.strings.lang),
              supportedLocales: [
                for (final lang in Lang.values) localeOf(lang),
              ],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: _theme(Brightness.light),
              darkTheme: _theme(Brightness.dark),
              themeMode: themeModeOf(app.settings.appearance),
              builder: (context, child) {
                final dark = Theme.of(context).brightness == Brightness.dark;
                return Stack(
                  children: [
                    SystemPicturesScope(pictures: pictures, child: child!),
                    if (phone) IgnorePointer(child: _Bars(dark: dark)),
                  ],
                );
              },
              home: home,
            );
            return Device(phone: phone, child: material);
          },
        ),
      ),
    );
    await settle(tester);
  }

  /// Lets pictures load and animations end: some time on a real clock (a
  /// picture of the app's own is read from a file), then the frames.
  Future<void> settle(WidgetTester tester, {int frames = 12}) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// A text whose style names no font is painted as blocks in a test:
  /// such a text gets the stage's font.
  void _nameFonts(WidgetTester tester) {
    void visit(RenderObject object) {
      if (object is RenderParagraph) {
        final text = object.text;
        if (text.style?.fontFamily == null) {
          object.text = TextSpan(
            style: (text.style ?? const TextStyle()).copyWith(
              fontFamily: _family,
              fontFamilyFallback: _fallback,
            ),
            children: [
              if (text is TextSpan)
                TextSpan(
                  text: text.text,
                  children: text.children,
                  recognizer: text.recognizer,
                  semanticsLabel: text.semanticsLabel,
                )
              else
                text,
            ],
          );
        }
      }
      object.visitChildren(visit);
    }

    visit(tester.binding.rootElement!.renderObject!);
  }

  /// Takes the picture `<prefix>-<name>.png`. [settled] `false` for a
  /// screen that never stands still (a turning sign): it is taken as it
  /// is.
  Future<void> shot(
    WidgetTester tester,
    String name, {
    bool settled = true,
  }) async {
    if (settled) await settle(tester, frames: 4);
    _nameFonts(tester);
    await tester.pump();
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(_key),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: ratio);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      File('$picturesOut/$folder/$prefix-$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  /// Scrolls the page that holds [inside] to its end. Whether it moved:
  /// a picture of the foot of a page that did not scroll is a twin.
  Future<bool> toEnd(WidgetTester tester, {Finder? inside}) async {
    final scrollable = inside == null
        ? find.byType(Scrollable).first
        : find.ancestor(of: inside, matching: find.byType(Scrollable)).first;
    final position = tester.state<ScrollableState>(scrollable).position;
    if (position.maxScrollExtent <= position.pixels + 1) return false;
    position.jumpTo(position.maxScrollExtent);
    await settle(tester, frames: 4);
    return true;
  }
}

/// The phone's own bars, which the app does not draw: the clock, the
/// signs for Wi-Fi and the battery, and the handle at the foot.
class _Bars extends StatelessWidget {
  const _Bars({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final ink = dark ? const Color(0xFFE8EAED) : const Color(0xFF5F6368);
    return Column(
      children: [
        SizedBox(
          height: 132 / 2.625,
          child: Padding(
            padding: const EdgeInsets.only(left: 28, right: 22, top: 6),
            child: Row(
              children: [
                Text(
                  '9:41',
                  style: TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: ink,
                    decoration: TextDecoration.none,
                  ),
                ),
                const Spacer(),
                Icon(Icons.signal_wifi_4_bar, size: 17, color: ink),
                const SizedBox(width: 3),
                Icon(Icons.battery_full, size: 17, color: ink),
              ],
            ),
          ),
        ),
        const Spacer(),
        SizedBox(
          height: 65 / 2.625,
          child: Center(
            child: Container(
              width: 108,
              height: 4,
              decoration: BoxDecoration(
                color: dark ? const Color(0xFFDADCE0) : const Color(0xFF5F6368),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// What every scene needs to name the look and the language. English
/// unless another is named: a language of `null` in the settings would be
/// the build computer's own.
Settings look(Settings settings, {bool dark = false, String? language}) =>
    settings.copyWith(
      appearance: dark ? Appearance.dark : Appearance.light,
      language: language ?? 'en',
    );

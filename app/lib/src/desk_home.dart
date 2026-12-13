import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'activity.dart';
import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'recipients.dart';
import 'send_controller.dart';
import 'sheets.dart';
import 'symbols.dart';

/// The bar at the top of a computer's window, 44 high with a line under
/// it. On a Mac it holds the app's mark and name, and **Settings** at the
/// end when [onSettings] is set. On Windows, which keeps its own title,
/// it holds **Settings** alone. Before **Settings** stands a **?** that
/// opens the tutorial, when [onHelp] is set.
class DeskBar extends StatelessWidget {
  const DeskBar({
    super.key,
    required this.s,
    required this.windows,
    this.onSettings,
    this.onHelp,
    this.settingsFocus,
  });

  final Strings s;
  final bool windows;

  /// Opens the Settings page; without it the button is not there.
  final VoidCallback? onSettings;

  /// Opens the tutorial; without it the **?** is not there.
  final VoidCallback? onHelp;

  /// Lets the window put the focus on the button when Settings is left.
  final FocusNode? settingsFocus;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      height: 44,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.bar,
          border: Border(bottom: BorderSide(color: p.line)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(left: 28, right: 15),
          child: Row(
            children: [
              if (!windows)
                Expanded(
                  // Where the buttons leave no room even for the mark
                  // (very large text in a narrow window), it goes too.
                  child: LayoutBuilder(
                    builder: (context, box) => box.maxWidth < 28
                        ? const SizedBox.shrink()
                        : Row(
                            children: [
                              BrandMark(size: 20, color: p.accent),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'File Syncer',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: p.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                )
              else
                const Spacer(),
              if (onHelp != null)
                Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: IconButton(
                    tooltip: s.tutorialTitle,
                    onPressed: onHelp,
                    icon: SymbolIcon(Symbol.help, size: 16, color: p.ink),
                    style: IconButton.styleFrom(
                      fixedSize: const Size(32, 32),
                      minimumSize: const Size(32, 32),
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.standard,
                    ),
                  ),
                ),
              if (onSettings != null)
                AppButton(
                  label: s.settings,
                  kind: AppButtonKind.quiet,
                  symbol: Symbol.settings,
                  focusNode: settingsFocus,
                  onPressed: onSettings,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A computer's home: the devices to send to with their ticks, **Send
/// file** and **Send text**, and room for Activity. From 680 of content
/// width the two stand side by side and scroll each on its own; below
/// that Activity is under the sending controls.
class DeskHome extends StatelessWidget {
  const DeskHome({
    super.key,
    required this.app,
    required this.send,
    required this.onSendFiles,
    required this.onSendText,
  });

  final AppController app;
  final SendController send;

  /// Null turns the action off.
  final VoidCallback? onSendFiles;
  final VoidCallback? onSendText;

  static const double _widest = 1300;
  static const double _twoColumns = 680;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = app.strings;
    // The design measures the window's whole width.
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < _twoColumns;
    final sending = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: RecipientList(send: send, s: s, desktop: true),
        ),
        SizedBox(height: deskActionsGap(compact)),
        SendActions(
          s: s,
          desktop: true,
          onFile: onSendFiles,
          onText: onSendText,
        ),
      ],
    );
    Widget activity() => ActivityPane(app: app, send: send, wide: !compact);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _widest),
        // The devices' room is measured from the list, so a change of it
        // lays the page out again.
        child: ListenableBuilder(
          listenable: send,
          builder: (context, _) => LayoutBuilder(
            builder: (context, box) {
              if (compact) {
                // Fills the window's height, 385 at least. The devices
                // take what the status leaves and scroll inside their card;
                // the status stands at the foot.
                final side = (width * 0.04).clamp(14.0, 22.0);
                // What the devices and the actions need, and what a short
                // status needs: when the window has less, the page scrolls,
                // as it does under 385.
                final scale = MediaQuery.textScalerOf(context)
                    .scale(1)
                    .clamp(1.0, 3.0);
                // The heading, two whole rows and the footer of the devices'
                // card, as measured at this text size, then the actions.
                final rowWidth = width - 2 * side;
                final sendNeeds =
                    desktopListMinimum(context, s, send.recipients, rowWidth) +
                    deskActionsGap(true) +
                    desktopActionsHeight(context, s, rowWidth);
                final height = math.max(
                  math.max(box.maxHeight, 385.0),
                  28 + 15 + sendNeeds + 90 * scale,
                );
                return _CompactPage(
                  child: SizedBox(
                    height: height,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(side, 16, side, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 128,
                                ),
                                child: sending,
                              ),
                            ),
                          ),
                          const SizedBox(height: 15),
                          ConstrainedBox(
                            // A long status scrolls in its own room, so that the
                            // heading, two rows and the actions keep theirs.
                            constraints: BoxConstraints(
                              maxHeight: math.max(
                                0,
                                height - 28 - 15 - sendNeeds,
                              ),
                            ),
                            child: SingleChildScrollView(child: activity()),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }
              final side = (width * 0.04).clamp(16.0, 42.0);
              return Padding(
                padding: EdgeInsets.fromLTRB(side, 24, side, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 116,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 30),
                        child: sending,
                      ),
                    ),
                    Container(
                      width: 1,
                      margin: const EdgeInsets.symmetric(horizontal: 28),
                      color: p.line,
                    ),
                    Expanded(
                      flex: 100,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 30),
                        child: activity(),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The compact home's page: it scrolls when the window is short. When
/// something inside a list on it is brought into view (a device taking the
/// keyboard's focus), Flutter asks the page to show that thing too, from
/// where it stood before the list scrolled, and the page overshoots: the
/// list ends up above the window. This page shows the list itself, as far
/// as it has to, and no further.
class _CompactPage extends StatefulWidget {
  const _CompactPage({required this.child});

  final Widget child;

  @override
  State<_CompactPage> createState() => _CompactPageState();
}

class _CompactPageState extends State<_CompactPage> {
  final _controller = _PageController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SingleChildScrollView(controller: _controller, child: widget.child);
}

class _PageController extends ScrollController {
  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _PageScrollPosition(
    physics: physics,
    context: context,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    oldPosition: oldPosition,
    debugLabel: debugLabel,
  );
}

class _PageScrollPosition extends ScrollPositionWithSingleContext {
  _PageScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  @override
  Future<void> ensureVisible(
    RenderObject object, {
    double alignment = 0.0,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
    ScrollPositionAlignmentPolicy alignmentPolicy =
        ScrollPositionAlignmentPolicy.explicit,
    RenderObject? targetRenderObject,
  }) async {
    if (targetRenderObject == null || targetRenderObject == object) {
      return super.ensureVisible(
        object,
        alignment: alignment,
        duration: duration,
        curve: curve,
        alignmentPolicy: alignmentPolicy,
      );
    }
    // Something in a list was asked for: show the list (`object`), going
    // down only if its end is below the window, then up only if its top is
    // above it, so the top stays in view.
    await super.ensureVisible(
      object,
      duration: duration,
      curve: curve,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
    await super.ensureVisible(
      object,
      duration: duration,
      curve: curve,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    );
  }
}

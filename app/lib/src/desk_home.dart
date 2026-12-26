import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'link_page.dart';
import 'shared_panel.dart';
import 'bar_area.dart';
import 'home_panels.dart';
import 'controller.dart';
import 'design.dart';
import 'fit_column.dart';
import 'l10n.dart';
import 'parts.dart';
import 'home_sync_line.dart';
import 'recipients.dart';
import 'send_controller.dart';
import 'symbols.dart';
import 'sync_parts.dart';

/// How high the bar at the top of a computer's window is, with the line
/// under it (the design's `.desktop .appbar`).
const double kDeskBarHeight = 53;

/// The bar at the top of a computer's window, [kDeskBarHeight] high with a
/// line under it. On every system it holds the app's icon and name, and
/// **Settings** at the end when [onSettings] is set. Before it stand the
/// button that changes the look (with [app]) and the clock that opens
/// **Activity** ([onActivity]): Home's three. The **?** that opens the
/// guide ([onHelp]) stands in the bar of Settings. All are white rounded
/// buttons ([BarButton]).
class DeskBar extends StatelessWidget {
  const DeskBar({
    super.key,
    required this.s,
    required this.windows,
    this.onSettings,
    this.onHelp,
    this.onActivity,
    this.activityFocus,
    this.settingsFocus,
    this.title,
    this.onBack,
    this.app,
    this.clear = false,
  });

  /// With it the bar has the button that changes the look of the app,
  /// before the others.
  final AppController? app;

  /// Opens Activity, the history of what was sent and received; without
  /// it the clock is not there. A wide window has the word beside it.
  final VoidCallback? onActivity;

  /// Lets the window put the focus on the clock when Activity is left.
  final FocusNode? activityFocus;

  /// Whether the bar lets what is under it show through: over Home, whose
  /// ground goes on under the bar.
  final bool clear;

  /// With [onBack], the bar of a page inside the window: the way back in
  /// its square button and [title] ("Settings") in place of the app's
  /// icon and name.
  final String? title;
  final VoidCallback? onBack;

  final Strings s;

  /// Whether this is Windows. The bar is the same there.
  final bool windows;

  /// Opens the Settings page; without it the button is not there.
  final VoidCallback? onSettings;

  /// Opens the tutorial; without it the **?** is not there.
  final VoidCallback? onHelp;

  /// Lets the window put the focus on the button when Settings is left.
  final FocusNode? settingsFocus;

  /// Whether the clock has its word beside it: in a wide window, while
  /// the bar has room for it with the app's name and the word of
  /// Settings (large letters, a long language). The word of the clock
  /// gives way first.
  bool _roomForActivity(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < kDeskWide) return false;
    double wide(String words) {
      final painter = TextPainter(
        text: TextSpan(
          text: words,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      // The sign, the space after it and the button's own sides.
      return width + 17 + 7 + 22 + 6;
    }

    // The sides of the bar, the app's icon and name, the look's button.
    const rest = 36.0 + 190 + 50;
    return rest + wide(s.activity) + wide(s.settings) <= width;
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      height: kDeskBarHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: clear ? null : p.bar,
          border: Border(bottom: BorderSide(color: p.line)),
        ),
        child: BarArea(
          child: Padding(
            padding: const EdgeInsets.only(left: 21, right: 15),
            child: Row(
              children: [
                if (onBack case final onBack?) ...[
                  BarButton(
                    key: const ValueKey('bar-back'),
                    symbol: Symbol.arrowLeft,
                    label: s.backToHome,
                    onPressed: onBack,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: IgnorePointer(
                      child: Semantics(
                        header: true,
                        child: Text(
                          title ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: barNameStyle(context),
                          textScaler: headingScaler(context),
                        ),
                      ),
                    ),
                  ),
                ] else
                  // On every system, Windows too: the app's icon and its name.
                  const Expanded(child: IgnorePointer(child: BarBrand())),
                if (app case final app?) ...[
                  AppearanceButton(app: app),
                  const SizedBox(width: 6),
                ],
                if (onActivity != null) ...[
                  BarButton(
                    key: const ValueKey('bar-activity'),
                    symbol: Symbol.history,
                    label: s.activity,
                    showLabel: _roomForActivity(context),
                    focusNode: activityFocus,
                    onPressed: onActivity,
                  ),
                  if (onHelp != null || onSettings != null)
                    const SizedBox(width: 6),
                ],
                if (onHelp != null)
                  BarButton(
                    symbol: Symbol.help,
                    label: s.tutorialTitle,
                    onPressed: onHelp,
                  ),
                if (onHelp != null && onSettings != null)
                  const SizedBox(width: 6),
                if (onSettings != null)
                  BarButton(
                    key: const ValueKey('bar-settings'),
                    symbol: Symbol.settings,
                    label: s.settings,
                    // A small window has the gear alone, as the design's:
                    // three buttons with a word would not fit in it.
                    showLabel: MediaQuery.sizeOf(context).width >= kDeskWide,
                    focusNode: settingsFocus,
                    onPressed: onSettings,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A computer's home, as the design "V03 Soft Colors" has it: what runs
/// or needs a look across the top, then the devices to send to with their
/// ticks and the cards of what can be sent: **Files**, **Text** and
/// **Folders**, three in a row, and **Recent files** over them (first in
/// the one row of a small window). A computer has no **Media**: its dialog
/// of files shows photos and videos too. From [kDeskWide] of window width
/// the cards stand beside the devices, a hairline between them; below
/// that under them, without their heading, at the window's foot.
///
/// The devices scroll inside their own grid, and the cards stay where
/// they are. In a small window the grid gives way first, showing fewer
/// rows; the page scrolls as a whole only where the window is too low
/// even for one row. The list and the panels are the same ones through a
/// change of the window's size: what is ticked, where the grid stands and
/// what runs stay.
class DeskHome extends StatefulWidget {
  const DeskHome({
    super.key,
    required this.app,
    required this.send,
    required this.onSendFiles,
    required this.onSendText,
    this.onSendFolder,
    this.onSendRecent,
    this.onShareLink,
    this.onAddDevice,
  });

  /// Opens **Share by link**; without it there is no such button.
  final VoidCallback? onShareLink;

  final AppController app;
  final SendController send;

  /// Null turns the action off.
  final VoidCallback? onSendFiles;
  final VoidCallback? onSendText;
  final VoidCallback? onSendFolder;
  final VoidCallback? onSendRecent;

  /// Opens **Add another device**, from the card that stands for no devices.
  final VoidCallback? onAddDevice;

  @override
  State<DeskHome> createState() => _DeskHomeState();
}

class _DeskHomeState extends State<DeskHome> {
  static const double _widest = 1100;

  /// The list and the panels keep their state when the window's width
  /// puts them somewhere else on the page.
  final _listKey = GlobalKey();
  final _panelsKey = GlobalKey();

  /// The cards, and the whole of Home: to find the room that is free.
  final _actionsKey = GlobalKey();
  final _rootKey = GlobalKey();

  /// Where the sign that files can be dragged here stands: the room
  /// that nothing else of Home uses. `null` while there is none.
  Rect? _zone;

  /// The least room the sign is shown in.
  static const double _zoneLeast = 44;

  /// In a wide window, the ground of the devices' side: from the
  /// window's edge to the line between the devices and the cards, from
  /// under the panels (when there are any) to the window's foot. `null`
  /// in a small window, and until the page is laid out.
  Rect? _rail;

  /// After this frame: where the free room is now. Beside the devices
  /// (a wide window) it is under the cards, as wide as they are, down
  /// to the window's foot; in one column it is between the devices and
  /// the cards.
  void _findZone(bool wide) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Rect? zone;
      Rect? rail;
      final root = _rootKey.currentContext?.findRenderObject();
      final cards = _actionsKey.currentContext?.findRenderObject();
      final list = _listKey.currentContext?.findRenderObject();
      if (wide &&
          root is RenderBox &&
          cards is RenderBox &&
          list is RenderBox &&
          root.hasSize &&
          cards.hasSize &&
          list.hasSize) {
        Rect of(RenderBox box) => MatrixUtils.transformRect(
          box.getTransformTo(root),
          Offset.zero & box.size,
        );
        final l = of(list);
        final c = of(cards);
        final panels = _panelsKey.currentContext?.findRenderObject();
        final top = panels is RenderBox && panels.hasSize
            ? math.max(0.0, of(panels).bottom + 9)
            : 0.0;
        // Its edge is the line half-way between the devices (without
        // the room of their scroll bar) and the cards.
        final edge = (l.right - RecipientList.lane + c.left) / 2;
        rail = Rect.fromLTRB(
          0,
          top.roundToDouble(),
          edge.roundToDouble(),
          root.size.height,
        );
      }
      // While a send runs the window takes no files: nothing invites.
      if (app.shell.drops != null &&
          !send.running &&
          root is RenderBox &&
          cards is RenderBox &&
          list is RenderBox &&
          root.hasSize &&
          cards.hasSize &&
          list.hasSize) {
        Rect of(RenderBox box) => MatrixUtils.transformRect(
          box.getTransformTo(root),
          Offset.zero & box.size,
        );
        final c = of(cards);
        final l = of(list);
        final free = wide
            ? Rect.fromLTRB(
                c.left,
                c.bottom + 16,
                c.right,
                root.size.height - 22,
              )
            : Rect.fromLTRB(l.left, l.bottom + 12, l.right, c.top - 12);
        if (free.width >= 160 && free.height >= _zoneLeast) {
          zone = Rect.fromLTRB(
            free.left.roundToDouble(),
            free.top.roundToDouble(),
            free.right.roundToDouble(),
            free.bottom.roundToDouble(),
          );
        }
      }
      if (zone != _zone || rail != _rail) {
        setState(() {
          _zone = zone;
          _rail = rail;
        });
      }
    });
  }

  AppController get app => widget.app;
  SendController get send => widget.send;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = app.strings;
    // The design measures the window's whole width.
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= kDeskWide;
    final broad = width >= kDeskBroad;
    return ListenableBuilder(
      listenable: Listenable.merge([
        app,
        send,
        ?app.links,
        ?AutoSyncScope.maybeOf(context)?.changes,
      ]),
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          final panelCount = homePanelCount(
            app,
            send,
            AutoSyncScope.maybeOf(context),
          );
          final strip = app.problem != null || app.hint != null;
          final panels = HomePanels(
            key: _panelsKey,
            app: app,
            send: send,
            compact: !wide,
            sideBySide: wide,
          );
          final list = RecipientList(
            key: _listKey,
            send: send,
            s: s,
            desktop: true,
            panels: panelCount,
            onAddDevice: widget.onAddDevice,
            under: HomeSyncLine.of(context, app, send, compact: !wide),
          );
          final why = SendActions.cardsOff(send, s);
          // Files shared from another program stand in place of the
          // cards until the user says where they go, as on a phone.
          final held = send.held;
          final links = app.links;
          final actions = _ActionsBox(
            key: _actionsKey,
            child: held != null
                ? SharedPanel(
                    s: s,
                    held: held,
                    tight: !wide,
                    hint: send.sendable.isEmpty
                        ? s.sharedChooseDesk
                        : (send.canReviewHeld ? null : s.sharedBusy),
                    onReview: send.canReviewHeld ? send.reviewHeld : null,
                    onCancel: send.dropHeld,
                    onLink: links == null || held.files.isEmpty
                        ? null
                        : () => giveToLink(context, app, send.takeHeld),
                  )
                : SendActions(
                    s: s,
                    desktop: true,
                    heading: wide,
                    folder: app.shell.sendsFolders,
                    recent: app.shell.listsRecent,
                    panels: panelCount,
                    onFile: widget.onSendFiles,
                    onFolder: widget.onSendFolder,
                    onText: widget.onSendText,
                    onRecent: widget.onSendRecent,
                    onLink: widget.onShareLink,
                    off: why,
                  ),
          );
          _findZone(wide);
          final zone = _zone;
          final rail = wide ? _rail : null;
          // Says when the devices take more room, or less.
          final listBox = SizeChangedLayoutNotifier(child: list);
          // The devices' scroll bar has its own room, outside the column
          // of the tiles.
          const lane = RecipientList.lane;
          final side = wide ? (broad ? 42.0 : 34.0) : 22.0;
          final Widget page;
          if (!wide) {
            // The cards stand at the foot of the window and stay there:
            // the grid of devices gives way first.
            final before = <Widget>[
              if (panelCount > 0 || strip) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(right: lane),
                  child: panels,
                ),
              ],
              SizedBox(height: panelCount > 0 ? 8 : 12),
            ];
            page = FitColumn(
              extent: box.maxHeight,
              flex: before.length,
              anchorLast: true,
              children: [
                ...before,
                listBox,
                Padding(
                  padding: EdgeInsets.only(
                    right: lane,
                    // The line that says why the cards are off takes its
                    // room from the air over them.
                    top: held != null
                        ? 7
                        : why == null
                        ? (panelCount > 0 ? 7 : 19)
                        : math.max(
                            2,
                            (panelCount > 0 ? 7 : 15) -
                                SendActions.offRoom(context),
                          ),
                    bottom: panelCount > 0 ? 8 : 12,
                  ),
                  child: actions,
                ),
              ],
            );
          } else {
            final gap = broad ? 76.0 : 46.0;
            final inner = math.min(box.maxWidth, _widest) - 2 * side;
            // The devices' side is the narrower one: a row of the list
            // needs less room than the four cards.
            // With the system's text much larger the two share
            // the window evenly: the words of a row need their room.
            final large = MediaQuery.textScalerOf(context).scale(10) >= 14;
            final left = large
                ? ((inner - gap) / 2).floorToDouble()
                : ((inner - gap) * 0.44).clamp(290.0, 420.0).floorToDouble();
            page = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (panelCount > 0 || strip) ...[
                  const SizedBox(height: 22),
                  panels,
                ],
                SizedBox(height: panelCount > 0 ? 19 : (broad ? 40 : 30)),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: panelCount > 0 ? 0 : (broad ? 470 : 410),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: left + lane, child: listBox),
                      SizedBox(width: gap - lane),
                      Expanded(child: actions),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
              ],
            );
          }
          final home = _HomePage(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _widest),
                  child: Padding(
                    // In the narrow window the lane is in the margin.
                    padding: EdgeInsets.only(
                      left: side,
                      right: wide ? side : side - lane,
                    ),
                    child: page,
                  ),
                ),
              ),
            ),
          );
          // The sign that files can be dragged here fills the room the
          // page leaves free; it is looked for again whenever something
          // of the page changes its size or the page moves.
          return NotificationListener<ScrollNotification>(
            onNotification: (_) {
              _findZone(wide);
              return false;
            },
            child: NotificationListener<SizeChangedLayoutNotification>(
              onNotification: (_) {
                _findZone(wide);
                return false;
              },
              child: Stack(
                key: _rootKey,
                fit: StackFit.expand,
                children: [
                  // The devices' side of a wide window has a ground of
                  // its own, a little deeper than the page, and a
                  // hairline at its edge from its top to its foot.
                  if (rail != null)
                    Positioned.fromRect(
                      rect: rail,
                      child: IgnorePointer(
                        child: ColoredBox(
                          key: const ValueKey('home-rail'),
                          color: p.rail,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Container(
                              key: const ValueKey('home-hairline'),
                              width: 1,
                              color: p.line,
                            ),
                          ),
                        ),
                      ),
                    ),
                  home,
                  if (zone != null)
                    Positioned.fromRect(
                      rect: zone,
                      child: IgnorePointer(child: DropInvite(s.dropInvite)),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The cards, as one box whose place can be asked, and which says when
/// its size changes.
class _ActionsBox extends StatelessWidget {
  const _ActionsBox({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SizeChangedLayoutNotifier(child: child);
}

/// Home's page: it scrolls when the window is low. When something inside
/// a list on it is brought into view (a device taking the keyboard's
/// focus), Flutter asks the page to show that thing too, from where it
/// stood before the list scrolled, and the page overshoots: the list ends
/// up above the window. This page shows the list itself, as far as it has
/// to, and no further.
class _HomePage extends StatefulWidget {
  const _HomePage({required this.child});

  final Widget child;

  @override
  State<_HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<_HomePage> {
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

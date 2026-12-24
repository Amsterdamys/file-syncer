import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'arrival_page.dart';
import 'controller.dart';
import 'design.dart';
import 'parts.dart' show HitSlack;
import 'popups.dart';
import 'send_controller.dart';
import 'send_page.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'tide_page.dart';
import 'transfer_detail.dart';
import 'transfer_parts.dart';

/// From how wide a computer's window shows a send and an arrival side by
/// side (`split` in the design's `views.js`); narrower, and on a phone,
/// they are two tabs.
const double kTransfersSplit = 780;

/// The page that follows what travels (`detail` in the design's
/// `views.js`): the send [SendController.shown] has, from Send on, and
/// the arrival [AppController.arrival] has; one of them, or both.
///
/// With both, a phone and a small window have two tabs at the top
/// ("Sending · iPad", "Receiving · Pixel 8"), and a roomier computer
/// window has them side by side, each over its own foot. Each direction
/// is put away by itself: its **Hide** (or **Done**) leaves the other
/// where it is, and home's panels open each again. Back and Escape do
/// what Hide does, for the direction that is in front.
///
/// Which device is looked at, which groups are open and how far each
/// column is scrolled are kept while the window changes its size and
/// while the other direction comes or goes.
class TransfersPage extends StatefulWidget {
  const TransfersPage({
    super.key,
    required this.app,
    required this.send,
    this.home = '',
  });

  final AppController app;
  final SendController send;

  /// The user's home folder on a computer, to write folders short.
  final String home;

  @override
  State<TransfersPage> createState() => _TransfersPageState();
}

class _TransfersPageState extends State<TransfersPage> {
  AppController get app => widget.app;
  SendController get send => widget.send;

  // Each direction keeps what it is looking at wherever it stands on the
  // page.
  final _sendKey = GlobalKey<SendDetailState>();
  final _arrivalKey = GlobalKey<ArrivalDetailState>();

  /// The direction in front: the tab that is chosen, and what Back and
  /// Escape put away.
  Way _front = Way.out;
  bool _hadSend = false;
  bool _hadArrival = false;

  bool get _hasSend {
    final view = send.shown;
    return view != null && view.phase != SendPhase.choosing;
  }

  bool get _hasArrival => app.arrival != null;

  /// A direction that comes new is in front; one that goes leaves the
  /// other there.
  void _follow() {
    final (out, incoming) = (_hasSend, _hasArrival);
    if (incoming && !_hadArrival) {
      _front = Way.incoming;
    } else if (out && !_hadSend) {
      _front = Way.out;
    }
    if (_front == Way.out && !out) _front = Way.incoming;
    if (_front == Way.incoming && !incoming) _front = Way.out;
    _hadSend = out;
    _hadArrival = incoming;
  }

  void _leave() => _front == Way.out ? send.closeShown() : app.closeArrival();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, send]),
    builder: (context, _) {
      _follow();
      final (out, incoming) = (_hasSend, _hasArrival);
      // Gone a moment before the page is taken away.
      if (!out && !incoming) return const SizedBox.shrink();
      final p = Palette.of(context);
      final phone = Device.phoneOf(context);
      final both = out && incoming;
      final split =
          both && !phone && MediaQuery.sizeOf(context).width >= kTransfersSplit;
      final tabs = both && !split;
      Widget sending() => SendDetail(
        key: _sendKey,
        app: app,
        send: send,
        tight: tabs && phone,
        dual: split,
      );
      Widget arriving() => ArrivalDetail(
        key: _arrivalKey,
        app: app,
        folderName: (path) =>
            folderShown(context, app, path, home: widget.home),
        tight: tabs && phone,
        dual: split,
      );
      final Widget body;
      if (split) {
        body = Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _Lane(way: Way.out, onFront: _toFront, child: sending()),
            ),
            VerticalDivider(width: 1, thickness: 1, color: p.line),
            Expanded(
              child: _Lane(
                way: Way.incoming,
                onFront: _toFront,
                child: arriving(),
              ),
            ),
          ],
        );
      } else {
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (tabs)
              _Tabs(
                label: app.strings.transfersTabs,
                front: _front,
                sending: _tabOfSend(),
                arriving: _tabOfArrival(),
                onChoose: (way) => setState(() => _front = way),
              ),
            Expanded(
              // Both stay in place, one of them out of sight: what each
              // looks at is not lost when the other is in front.
              child: IndexedStack(
                index: both && _front == Way.incoming ? 1 : 0,
                sizing: StackFit.expand,
                children: [if (out) sending(), if (incoming) arriving()],
              ),
            ),
          ],
        );
      }
      // Back and Escape do what Hide, or Done, does: not while the page
      // settles. With one direction on it the page goes by that, and the
      // system may take it away itself; with two, the other stays.
      return Steady(
        mark: (out, incoming),
        builder: (context, late) {
          final leave = late(_leave);
          return LeaveScope(
            leaves: !both,
            onLeave: leave,
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): leave,
              },
              child: Focus(
                autofocus: true,
                skipTraversal: true,
                child: Scaffold(
                  backgroundColor: p.paper,
                  body: SafeArea(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const TideBar(),
                        Expanded(child: body),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );

  void _toFront(Way way) {
    if (_front != way) setState(() => _front = way);
  }

  /// "Sending · MacBook Pro": what the send does, and the device it is
  /// at.
  String _tabOfSend() {
    final view = send.shown!;
    final name = currentDevice(view)?.name ?? view.target;
    return '${sendHeading(view, app.strings)} · $name';
  }

  String _tabOfArrival() {
    final arrival = app.arrival!;
    return '${arrivalHeading(arrival, app.strings)} · ${arrival.from}';
  }
}

/// One of the two columns of a window that shows both directions: what
/// is touched or focused in it makes it the direction in front, the one
/// Escape puts away.
class _Lane extends StatelessWidget {
  const _Lane({required this.way, required this.onFront, required this.child});

  final Way way;
  final void Function(Way way) onFront;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => onFront(way),
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        if (focused) onFront(way);
      },
      child: KeyedSubtree(key: ValueKey('lane-${way.name}'), child: child),
    ),
  );
}

/// The two tabs over a page that has both directions (`.jobTabs`): each
/// with its arrow and what it does. The chosen one is framed in its own
/// colour. Where both do not fit one line, the second stands under the
/// first.
class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.label,
    required this.front,
    required this.sending,
    required this.arriving,
    required this.onChoose,
  });

  final String label;
  final Way front;
  final String sending;
  final String arriving;
  final void Function(Way way) onChoose;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: label,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(kTidePagePad, 5, kTidePagePad, 4),
      // A tab is drawn 42 high; on a phone a finger gets 48: 3 of the
      // room over and under the tabs, and of the gap between two lines.
      child: HitSlack.onPhone(
        context,
        over: 3,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: kTidePageWidth - 2 * kTidePagePad,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final (way, words) in [
                    (Way.out, sending),
                    (Way.incoming, arriving),
                  ])
                    HitSlack.onPhone(
                      context,
                      over: 3,
                      child: _Tab(
                        key: ValueKey('tab-${way.name}'),
                        way: way,
                        words: words,
                        chosen: way == front,
                        onTap: () => onChoose(way),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Tab extends StatefulWidget {
  const _Tab({
    super.key,
    required this.way,
    required this.words,
    required this.chosen,
    required this.onTap,
  });

  final Way way;
  final String words;
  final bool chosen;
  final VoidCallback onTap;

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final out = widget.way == Way.out;
    final tone = out ? p.outgoing : p.incoming;
    final soft = out ? p.outgoingSoft : p.incomingSoft;
    final chosen = widget.chosen;
    final ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return Semantics(
      button: true,
      selected: chosen,
      label: widget.words,
      child: Material(
        color: chosen ? soft : p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: ring
              ? BorderSide(color: p.ink, width: 2)
              : BorderSide(
                  color: chosen ? tone : p.line,
                  width: chosen ? 1.4 : 1,
                ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (focused) => setState(() => _focused = focused),
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 42),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: chosen ? p.surface : soft,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: SymbolIcon(
                        out ? Symbol.arrowUp : Symbol.arrowDown,
                        size: 17,
                        color: tone,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        widget.words,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: chosen ? tone : p.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 3),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

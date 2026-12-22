import 'package:flutter/material.dart';

/// The room at the end of a list for its scroll bar, so that the bar
/// stands beside what the list shows and never over it. On a computer
/// Flutter's bar is 8 wide and stands 2 from the edge.
const double kBarLane = 12;

/// The one scroll bar of what [builder] makes, which scrolls by the
/// controller it is handed. On a computer Flutter gives everything that
/// scrolls a bar by itself: beside a [Scrollbar] of the app's own that is
/// a second one, over the first.
///
/// The bar lies at the end of what [builder] makes: whoever uses it keeps
/// [kBarLane] free there.
class OwnBar extends StatefulWidget {
  const OwnBar({super.key, this.controller, required this.builder});

  /// One that lives longer than this; else it has its own.
  final ScrollController? controller;
  final Widget Function(BuildContext context, ScrollController controller)
  builder;

  @override
  State<OwnBar> createState() => _OwnBarState();
}

class _OwnBarState extends State<OwnBar> {
  ScrollController? _own;

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller ?? (_own ??= ScrollController());
    return Scrollbar(
      controller: controller,
      child: ScrollConfiguration(
        behavior: const _NoBar(),
        child: Builder(
          builder: (context) => widget.builder(context, controller),
        ),
      ),
    );
  }
}

/// The app's way to scroll without the bar. A text field asks for its bar
/// whatever `copyWith(scrollbars: false)` said around it.
class _NoBar extends MaterialScrollBehavior {
  const _NoBar();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

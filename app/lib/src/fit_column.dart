import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A column in which one child gives way: the others are as high as they
/// want to be, and the child at [flex] gets what they leave, to be as
/// high as it likes up to that. Home is laid out with it: the list of
/// devices shrinks, and scrolls inside itself, before the cards under it
/// are pushed off the screen.
///
/// The giving child never gets less than [minFlex]. Where even that does
/// not fit, the column is higher than its place: in a page that scrolls
/// (a place of no set height, of which [extent] is what shows), the page
/// then scrolls; anywhere else it is cut. A [FitColumn] that is itself the
/// giving child of another, or stands alone inside it, is given by the
/// outer one what it is short by, so the outer one grows instead.
///
/// In a page that scrolls, the column is [extent] high at least, and
/// with [anchorLast] its last child stands at its foot. In a place of a
/// set height it is as high as its children.
///
/// Every child is as wide as the column. It measures nothing ahead of
/// laying out, so it may hold what cannot be measured so (a
/// `LayoutBuilder`).
class FitColumn extends MultiChildRenderObjectWidget {
  const FitColumn({
    super.key,
    this.flex,
    this.minFlex = 0,
    this.extent,
    this.anchorLast = false,
    super.children,
  });

  /// Which child gives way, counted from 0; `null` for none.
  final int? flex;

  /// The least height the giving child is given.
  final double minFlex;

  /// How much of a page that scrolls is in view.
  final double? extent;

  /// Whether the last child stands at the foot of the column.
  final bool anchorLast;

  @override
  RenderFitColumn createRenderObject(BuildContext context) => RenderFitColumn(
    flex: flex,
    minFlex: minFlex,
    extent: extent,
    anchorLast: anchorLast,
  );

  @override
  void updateRenderObject(BuildContext context, RenderFitColumn renderObject) {
    renderObject
      ..flex = flex
      ..minFlex = minFlex
      ..extent = extent
      ..anchorLast = anchorLast;
  }
}

class _FitParentData extends ContainerBoxParentData<RenderBox> {}

/// Lays out a [FitColumn].
class RenderFitColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FitParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FitParentData> {
  RenderFitColumn({
    this._flex,
    this._minFlex = 0,
    this._extent,
    this._anchorLast = false,
  });

  int? _flex;
  set flex(int? value) {
    if (value == _flex) return;
    _flex = value;
    markNeedsLayout();
  }

  double _minFlex;
  set minFlex(double value) {
    if (value == _minFlex) return;
    _minFlex = value;
    markNeedsLayout();
  }

  double? _extent;
  set extent(double? value) {
    if (value == _extent) return;
    _extent = value;
    markNeedsLayout();
  }

  bool _anchorLast;
  set anchorLast(bool value) {
    if (value == _anchorLast) return;
    _anchorLast = value;
    markNeedsLayout();
  }

  /// By how much the children were higher than the place when this was
  /// last laid out: what an outer [FitColumn] gives it on top.
  double get shortBy => _shortBy;
  double _shortBy = 0;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FitParentData) {
      child.parentData = _FitParentData();
    }
  }

  /// The [RenderFitColumn] that [box] is, or that stands alone in it.
  static RenderFitColumn? _columnIn(RenderObject? box) {
    var at = box;
    while (at != null) {
      if (at is RenderFitColumn) return at;
      if (at is! RenderObjectWithChildMixin) return null;
      at = at.child;
    }
    return null;
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final across = BoxConstraints(minWidth: width, maxWidth: width);
    final bounded = constraints.hasBoundedHeight;
    final limit = bounded
        ? constraints.maxHeight
        : (_extent ?? double.infinity);

    RenderBox? giving;
    var fixed = 0.0;
    var index = 0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (index++ == _flex) {
        giving = child;
      } else {
        child.layout(across, parentUsesSize: true);
        fixed += child.size.height;
      }
    }

    var total = fixed;
    if (giving != null) {
      final room = limit - fixed;
      var most = math.max(room, _minFlex);
      giving.layout(across.copyWith(maxHeight: most), parentUsesSize: true);
      // A column in there that could not fit either: it gets what it is
      // short by, and this one is higher by that.
      final short = _columnIn(giving)?.shortBy ?? 0;
      if (short > 0 && most.isFinite) {
        most += short;
        giving.layout(across.copyWith(maxHeight: most), parentUsesSize: true);
      }
      total += giving.size.height;
    }
    _shortBy = limit.isFinite ? math.max(0, total - limit) : 0;

    final height = bounded
        ? constraints.constrainHeight(total)
        : math.max(total, _extent ?? 0);
    size = Size(width, height);

    var y = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (_anchorLast && child == lastChild) {
        y = math.max(y, height - child.size.height);
      }
      (child.parentData! as _FitParentData).offset = Offset(0, y);
      y += child.size.height;
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

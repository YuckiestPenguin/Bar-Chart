import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

enum SwipeDir { up, down, left, right }

/// Raw-pointer gesture shell shared by the pad and by charted chords.
///
/// `GestureDetector` is deliberately avoided: its long-press callbacks stop
/// reporting movement once the press fires, and the radial needs every move for
/// the whole duration of the hold. `Listener` plus a manual [Timer] gives that,
/// and — because a `Listener` never enters the gesture arena — a chord inside a
/// scroll view still scrolls normally.
class GestureShell extends StatefulWidget {
  const GestureShell({
    super.key,
    required this.child,
    required this.holdMs,
    required this.swipePx,
    this.onTap,
    this.onSwipe,
    this.onHoldStart,
    this.onHoldMove,
    this.onHoldEnd,
    this.onHoldCancel,
    this.swipeAxes = const {
      SwipeDir.up,
      SwipeDir.down,
      SwipeDir.left,
      SwipeDir.right
    },
  });

  final Widget child;
  final int holdMs;
  final double swipePx;

  final VoidCallback? onTap;
  final void Function(SwipeDir dir)? onSwipe;

  /// Fired once the hold threshold elapses without the pointer straying.
  final void Function(Offset globalDown)? onHoldStart;
  final void Function(Offset global)? onHoldMove;
  final VoidCallback? onHoldEnd;
  final VoidCallback? onHoldCancel;

  /// Axes this target actually consumes. A charted chord opts out of the
  /// vertical axis so the surrounding list keeps it.
  final Set<SwipeDir> swipeAxes;

  @override
  State<GestureShell> createState() => _GestureShellState();
}

class _GestureShellState extends State<GestureShell> {
  Timer? _holdTimer;
  Offset _down = Offset.zero;
  bool _holding = false;
  bool _spent = false; // a swipe already fired, or the drag was disowned

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  void _reset() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _holding = false;
    _spent = false;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        _reset();
        _down = e.position;
        if (widget.onHoldStart == null) return;
        // Right-click is the desktop shortcut into the radial — more
        // discoverable than holding a key, and it skips the hold delay since
        // the intent is already unambiguous.
        if (e.buttons & kSecondaryButton != 0) {
          _holding = true;
          widget.onHoldStart!(_down);
          return;
        }
        _holdTimer = Timer(Duration(milliseconds: widget.holdMs), () {
          _holding = true;
          widget.onHoldStart!(_down);
        });
      },
      onPointerMove: (e) {
        if (_holding) {
          widget.onHoldMove?.call(e.position);
          return;
        }
        if (_spent) return;
        final d = e.position - _down;
        if (d.distance < widget.swipePx) return;
        _holdTimer?.cancel();
        final dir = d.dx.abs() > d.dy.abs()
            ? (d.dx > 0 ? SwipeDir.right : SwipeDir.left)
            : (d.dy > 0 ? SwipeDir.down : SwipeDir.up);
        _spent = true;
        if (widget.swipeAxes.contains(dir)) widget.onSwipe?.call(dir);
      },
      onPointerUp: (e) {
        _holdTimer?.cancel();
        if (_holding) {
          _holding = false;
          widget.onHoldEnd?.call();
          return;
        }
        if (!_spent && (e.position - _down).distance < widget.swipePx) {
          widget.onTap?.call();
        }
        _reset();
      },
      onPointerCancel: (_) {
        _holdTimer?.cancel();
        if (_holding) widget.onHoldCancel?.call();
        _reset();
      },
      child: widget.child,
    );
  }
}

import 'package:flutter/material.dart';

import 'ha_client.dart';
import 'info_strip_model.dart';

/// Dark, high-contrast colors for the strip. Card #4850's spec, verbatim:
/// "white text on dark, never gray-on-gray, big enough to read from the
/// couch." Kept as named constants (not inlined) so #4848 can reuse the
/// same palette elsewhere in the launcher for visual consistency.
class InfoStripColors {
  InfoStripColors._();
  static const background = Color(0xFF0B0E11);
  static const text = Colors.white;
  static const accent = Color(0xFFE63946); // Wild red, used for the score only
}

/// The one-line info strip: "72°F   3:45 PM   Wed, Dec 3" and, only while
/// a Wild game is live, "  •  MIN 2 - LAK 1" appended in the Wild's accent
/// color. Self-contained -- owns its own [InfoStripController] unless one
/// is passed in (tests pass a controller wired to a fake HaReader so no
/// network call ever happens in CI).
class HaInfoStrip extends StatefulWidget {
  const HaInfoStrip({super.key, this.reader, this.controller, this.fontSize = 28});

  /// Build a real network-backed strip from HA connection details.
  factory HaInfoStrip.fromConfig(HaConfig config, {Key? key, double fontSize = 28}) {
    return HaInfoStrip(key: key, reader: HaClient(config), fontSize: fontSize);
  }

  /// Supply either a [reader] (widget owns the controller) or a pre-built
  /// [controller] (caller owns it, e.g. to share one controller across
  /// screens) -- never both.
  final HaReader? reader;
  final InfoStripController? controller;
  final double fontSize;

  @override
  State<HaInfoStrip> createState() => _HaInfoStripState();
}

class _HaInfoStripState extends State<HaInfoStrip> {
  late InfoStripController _controller;
  late bool _ownsController;

  @override
  void initState() {
    super.initState();
    assert(
      (widget.reader == null) != (widget.controller == null),
      'HaInfoStrip needs exactly one of reader or controller',
    );
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      _controller = InfoStripController(widget.reader!);
      _ownsController = true;
    }
    _controller.start();
  }

  @override
  void dispose() {
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  String _formatTemp(double? f) => f == null ? '--°F' : '${f.round()}°F';

  String _formatTime(DateTime t) {
    final hour12 = ((t.hour + 11) % 12) + 1;
    final minute = t.minute.toString().padLeft(2, '0');
    final ampm = t.hour >= 12 ? 'PM' : 'AM';
    return '$hour12:$minute $ampm';
  }

  static const _weekday = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _month = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String _formatDate(DateTime t) =>
      '${_weekday[t.weekday - 1]}, ${_month[t.month - 1]} ${t.day}';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final baseStyle = TextStyle(
          color: InfoStripColors.text,
          fontSize: widget.fontSize,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
        );
        final children = <Widget>[
          Text(_formatTemp(_controller.tempF), key: const Key('infoStripTemp'), style: baseStyle),
          const SizedBox(width: 28),
          Text(_formatTime(_controller.now), key: const Key('infoStripTime'), style: baseStyle),
          const SizedBox(width: 28),
          Text(_formatDate(_controller.now), key: const Key('infoStripDate'), style: baseStyle),
        ];
        if (_controller.wildLive && _controller.wildScore != null) {
          children.addAll([
            const SizedBox(width: 28),
            Text(
              _controller.wildScore!,
              key: const Key('infoStripWildScore'),
              style: baseStyle.copyWith(color: InfoStripColors.accent),
            ),
          ]);
        }
        return Container(
          color: InfoStripColors.background,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          width: double.infinity,
          // SingleChildScrollView, not a bare Row: on a normal TV width
          // (1920px) the content never comes close to filling this, but
          // one line must never hard-overflow (a RenderFlex overflow is a
          // rendering EXCEPTION, not a layout nicety) -- caught live by
          // this package's own widget test at an ordinary 800px test
          // viewport with the wild score segment appended.
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            child: Row(mainAxisSize: MainAxisSize.min, children: children),
          ),
        );
      },
    );
  }
}

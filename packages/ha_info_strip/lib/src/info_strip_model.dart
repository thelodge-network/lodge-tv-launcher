import 'dart:async';

import 'package:flutter/foundation.dart';

import 'ha_client.dart';

/// Polling cadence, per card #4850's spec verbatim ("poll gently"):
/// outside temp (and the cheap game-live flag riding alongside it) every
/// 5 minutes; the Wild score only every 30s, and only while a game is
/// live. These are the two reverts_if numbers -- do not retune without
/// updating the card.
class InfoStripCadence {
  InfoStripCadence._();
  static const slow = Duration(minutes: 5);
  static const fast = Duration(seconds: 30);
  static const clock = Duration(seconds: 1);
}

/// Holds everything the widget renders, and owns the three timers that
/// keep it fresh. A ChangeNotifier so the widget just listens -- no
/// network code lives in the widget layer.
///
/// FAIL-SOFT CONTRACT (#4850 done_means / reverts_if): every fetch goes
/// through HaReader, whose own contract is "null/false on any trouble,
/// never throw". This controller never awaits a fetch without a timeout
/// already baked into the reader, and never lets one bad tick stop the
/// clock -- `now` is updated locally every second regardless of HA.
class InfoStripController extends ChangeNotifier {
  InfoStripController(this._reader, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final HaReader _reader;
  final DateTime Function() _clock;

  DateTime _now = DateTime.now();
  double? _tempF;
  bool _wildLive = false;
  String? _wildScore;

  Timer? _clockTimer;
  Timer? _slowTimer;
  Timer? _fastTimer;

  DateTime get now => _now;

  /// null means "don't know right now" -- the widget renders a dash for
  /// this, never a crash or a stale frozen value mislabelled as live.
  double? get tempF => _tempF;

  bool get wildLive => _wildLive;

  /// Only meaningful while [wildLive] is true; the widget hides this
  /// entirely otherwise, per spec ("otherwise nothing extra").
  String? get wildScore => _wildScore;

  /// Start all three timers and fire one immediate slow refresh so the
  /// strip doesn't sit on placeholder values for a full 5 minutes after
  /// the demo app (or the real launcher) first opens.
  void start() {
    _now = _clock();
    _clockTimer ??= Timer.periodic(InfoStripCadence.clock, (_) {
      _now = _clock();
      notifyListeners();
    });
    _slowTimer ??= Timer.periodic(InfoStripCadence.slow, (_) => refreshSlow());
    _fastTimer ??= Timer.periodic(InfoStripCadence.fast, (_) => refreshFast());
    unawaited(refreshSlow());
  }

  /// Outside temp + the game-live flag. Cheap (two state reads), run every
  /// 5 minutes, and ALSO run once on start() so the strip isn't blank.
  ///
  /// `HaReader`'s own contract is "never throw" (see ha_client.dart), but
  /// this is also the one place that stands between a misbehaving reader
  /// and the launcher crashing -- card #4850's reverts_if is explicit that
  /// a crash/hang on an unreachable HA sends this back, so the catch here
  /// is a second, defensive line, not a duplicate of HaClient's own.
  Future<void> refreshSlow() async {
    try {
      final temp = await _reader.fetchOutsideTempF();
      final live = await _reader.fetchWildGameLive();
      _tempF = temp; // null on failure -- renders as a dash, per spec.
      final wasLive = _wildLive;
      _wildLive = live;
      if (live && !wasLive) {
        // Just went live between slow ticks -- don't wait up to 30s for
        // the next fast tick to show a score.
        unawaited(refreshFast());
      }
      if (!live) {
        _wildScore = null;
      }
    } catch (_) {
      _tempF = null;
    }
    notifyListeners();
  }

  /// The score, only while live. Calling this while not live is a no-op
  /// (not an error) so start()'s eager refreshSlow() can call it blindly
  /// on a game-start transition without an extra branch at the call site.
  Future<void> refreshFast() async {
    if (!_wildLive) return;
    try {
      _wildScore = await _reader.fetchWildScore();
    } catch (_) {
      _wildScore = null; // null on failure -- widget just omits the segment.
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _slowTimer?.cancel();
    _fastTimer?.cancel();
    super.dispose();
  }
}

/// Small helper so `unawaited(refreshSlow())` reads as deliberate (a
/// fire-and-forget refresh kicked off from start()) rather than a missed
/// await -- avoids pulling in package:pedantic for one function.
void unawaited(Future<void> future) {}

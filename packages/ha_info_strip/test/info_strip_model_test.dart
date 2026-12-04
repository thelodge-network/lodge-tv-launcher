import 'package:flutter_test/flutter_test.dart';
import 'package:ha_info_strip/ha_info_strip.dart';

class _CountingReader implements HaReader {
  double? temp = 50;
  bool live = false;
  String? score;
  int tempCalls = 0;
  int liveCalls = 0;
  int scoreCalls = 0;

  @override
  Future<double?> fetchOutsideTempF() async {
    tempCalls++;
    return temp;
  }

  @override
  Future<bool> fetchWildGameLive() async {
    liveCalls++;
    return live;
  }

  @override
  Future<String?> fetchWildScore() async {
    scoreCalls++;
    return score;
  }
}

void main() {
  test('refreshFast is a no-op while no game is live (never calls HA)', () async {
    final reader = _CountingReader()..live = false;
    final controller = InfoStripController(reader);
    await controller.refreshFast();
    expect(reader.scoreCalls, 0);
  });

  test('going live during refreshSlow immediately kicks a fast refresh', () async {
    final reader = _CountingReader()
      ..live = true
      ..score = 'MIN 1 - LAK 0';
    final controller = InfoStripController(reader);
    await controller.refreshSlow();
    // Let the fire-and-forget refreshFast() kicked off inside refreshSlow
    // settle -- it's a real microtask, not a timer, so one more await is
    // enough.
    await Future<void>.delayed(Duration.zero);
    expect(controller.wildLive, isTrue);
    expect(controller.wildScore, 'MIN 1 - LAK 0');
    expect(reader.scoreCalls, greaterThanOrEqualTo(1));
  });

  test('score is cleared the moment the game goes off live', () async {
    final reader = _CountingReader()
      ..live = true
      ..score = 'MIN 3 - LAK 2';
    final controller = InfoStripController(reader);
    await controller.refreshSlow();
    await Future<void>.delayed(Duration.zero);
    expect(controller.wildScore, 'MIN 3 - LAK 2');

    reader.live = false;
    await controller.refreshSlow();
    expect(controller.wildLive, isFalse);
    expect(controller.wildScore, isNull);
  });

  test('cadence constants match the card spec (5 min slow, 30s fast)', () {
    expect(InfoStripCadence.slow, const Duration(minutes: 5));
    expect(InfoStripCadence.fast, const Duration(seconds: 30));
  });
}

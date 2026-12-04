import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ha_info_strip/ha_info_strip.dart';

/// A controllable fake -- no network, ever. Each test sets the three
/// fields to whatever shape it wants to assert against; fetch* just
/// returns them. [throwOnFetch] exercises the "HA is actively erroring,
/// not just absent" shape distinctly from "fields are null".
class _FakeReader implements HaReader {
  double? temp;
  bool live = false;
  String? score;
  bool throwOnFetch = false;

  @override
  Future<double?> fetchOutsideTempF() async {
    if (throwOnFetch) throw Exception('HA unreachable');
    return temp;
  }

  @override
  Future<bool> fetchWildGameLive() async {
    if (throwOnFetch) throw Exception('HA unreachable');
    return live;
  }

  @override
  Future<String?> fetchWildScore() async {
    if (throwOnFetch) throw Exception('HA unreachable');
    return score;
  }
}

Finder _text(String key) => find.byKey(Key(key));

void main() {
  testWidgets('renders a dash for temp when HA has not answered yet',
      (tester) async {
    final reader = _FakeReader()..temp = null;
    await tester.pumpWidget(MaterialApp(
      home: HaInfoStrip(reader: reader),
    ));
    await tester.pump(); // let the eager refreshSlow() future settle
    expect(tester.widget<Text>(_text('infoStripTemp')).data, '--°F');
  });

  testWidgets('renders the real temp once HA answers', (tester) async {
    final reader = _FakeReader()..temp = 72.4;
    await tester.pumpWidget(MaterialApp(
      home: HaInfoStrip(reader: reader),
    ));
    await tester.pump();
    expect(tester.widget<Text>(_text('infoStripTemp')).data, '72°F');
  });

  testWidgets('never shows a wild score segment while no game is live',
      (tester) async {
    final reader = _FakeReader()
      ..temp = 50
      ..live = false
      ..score = 'MIN 2 - LAK 1'; // present upstream, must still be hidden
    await tester.pumpWidget(MaterialApp(
      home: HaInfoStrip(reader: reader),
    ));
    await tester.pump();
    expect(_text('infoStripWildScore'), findsNothing);
  });

  testWidgets('shows the wild score, in the accent color, while live',
      (tester) async {
    final reader = _FakeReader()
      ..temp = 50
      ..live = true
      ..score = 'MIN 2 - LAK 1';
    await tester.pumpWidget(MaterialApp(
      home: HaInfoStrip(reader: reader),
    ));
    await tester.pump(); // refreshSlow
    await tester.pump(); // refreshSlow's live-transition kicks refreshFast
    final scoreText = tester.widget<Text>(_text('infoStripWildScore'));
    expect(scoreText.data, 'MIN 2 - LAK 1');
    expect(scoreText.style?.color, InfoStripColors.accent);
  });

  testWidgets('fails soft (dash, no crash) when HA throws outright',
      (tester) async {
    final reader = _FakeReader()..throwOnFetch = true;
    await tester.pumpWidget(MaterialApp(
      home: HaInfoStrip(reader: reader),
    ));
    await tester.pump();
    // The widget tree is a HaInfoStrip wrapping HaClient-style calls, but
    // here the FAKE itself throws -- which proves the UI layer (not just
    // HaClient's own try/catch) never lets a reader exception reach the
    // widget tree. If this test fails, flutter_test's own error reporter
    // will surface the exception as a FAILED TEST, which is the signal.
    expect(tester.widget<Text>(_text('infoStripTemp')).data, '--°F');
    expect(tester.takeException(), isNull);
  });

  testWidgets('temp and time text are white-on-dark, high contrast',
      (tester) async {
    final reader = _FakeReader()..temp = 65;
    await tester.pumpWidget(MaterialApp(
      home: HaInfoStrip(reader: reader),
    ));
    await tester.pump();

    final tempStyle = tester.widget<Text>(_text('infoStripTemp')).style!;
    final timeStyle = tester.widget<Text>(_text('infoStripTime')).style!;
    expect(tempStyle.color, Colors.white);
    expect(timeStyle.color, Colors.white);
    expect(tempStyle.color, isNot(Colors.grey));

    final container = tester.widget<Container>(find.byType(Container).first);
    expect(container.color, InfoStripColors.background);
    // Background must be dark (low luminance) and text must be near-white
    // (high luminance) -- "never gray-on-gray" is a contrast claim, not
    // just a color-name claim, so assert the actual relationship.
    expect(InfoStripColors.background.computeLuminance(), lessThan(0.1));
    expect(Colors.white.computeLuminance(), greaterThan(0.9));
  });

  testWidgets('clock keeps ticking even when HA never answers',
      (tester) async {
    final reader = _FakeReader()..throwOnFetch = true;
    final fixedNow = DateTime(2026, 12, 3, 21, 5);
    var callCount = 0;
    final controller = InfoStripController(
      reader,
      clock: () {
        callCount++;
        return fixedNow.add(Duration(seconds: callCount));
      },
    );
    await tester.pumpWidget(MaterialApp(
      home: HaInfoStrip(controller: controller),
    ));
    await tester.pump();
    final firstTime = tester.widget<Text>(_text('infoStripTime')).data;
    await tester.pump(InfoStripCadence.clock);
    await tester.pump(InfoStripCadence.clock);
    // Time format is HH:MM so two 1s ticks won't always change the
    // string, but callCount proves the clock timer fired independent of
    // any HA call -- which is the actual reverts_if claim ("the clock
    // keeps running" when HA is unreachable).
    expect(callCount, greaterThan(1));
    expect(firstTime, isNotNull);
    // This test owns `controller` (the widget was built with an
    // already-built controller, so HaInfoStrip deliberately does NOT
    // dispose it -- see _ownsController in info_strip_widget.dart). Tear
    // its timers down here, synchronously, before the test ends, or
    // flutter_test's "no pending timers" invariant fails the test.
    controller.dispose();
  });
}

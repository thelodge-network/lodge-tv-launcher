import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Where the outside-temperature and Wild-gameday facts live in Home
/// Assistant, looked up LIVE against the Lodge instance on 2026-12-03
/// (Directus #4850) -- never guessed. If a future HA reorg renames these,
/// re-look-up rather than hand-editing a guess back in.
class HaEntities {
  HaEntities._();

  /// Outside temperature, Lodge Tempest weather station (great-room
  /// kitchen sensor, °F). This is the one Tempest sensor that reads the
  /// OUTSIDE air -- the Tempest unit itself is an outdoor station.
  static const outsideTempF =
      'sensor.lodge_great_room_kitchen_sensor_tempest_temperature';

  /// Whether a Minnesota Wild game is currently live (on/off). Cheap to
  /// poll alongside the slow temp tick so the widget knows when to switch
  /// the score into its fast 30s cadence.
  static const wildGameLive = 'binary_sensor.wild_game_live';

  /// Human-readable score string, e.g. "MIN 2 - LAK 1". Already formatted
  /// by the existing wild-gameday automations -- do not re-derive it from
  /// the richer sensor.minnesota_wild attributes, that sensor's state is a
  /// game-phase code (PRE/LIVE/FINAL), not a score.
  static const wildScore = 'sensor.wild_score';
}

/// Connection details for one HA instance. Deliberately just a URL + a
/// bearer token -- no client_id/secret dance, because a long-lived access
/// token IS the whole credential once minted (see ha.py's
/// mint_long_lived_token(), lodge-lib).
class HaConfig {
  const HaConfig({required this.baseUrl, required this.token});

  final String baseUrl;
  final String token;
}

/// Everything the info strip needs to read from HA. An interface, not a
/// concrete class, so widget tests can swap in a fake reader and never
/// touch the network (see test/info_strip_widget_test.dart).
abstract class HaReader {
  /// Outside temperature in °F, or null if HA could not be reached / the
  /// entity was unavailable. Null is the FAIL-SOFT signal -- callers must
  /// render a dash, never throw or hang (card #4850's done_means).
  Future<double?> fetchOutsideTempF();

  /// Is a Wild game live right now? Defaults to false (not "unknown") on
  /// any read failure -- the safe direction is to NOT start the expensive
  /// 30s score poll when HA is flaky.
  Future<bool> fetchWildGameLive();

  /// The formatted score string (e.g. "MIN 2 - LAK 1"), or null if HA
  /// could not be reached. Only called while fetchWildGameLive() == true.
  Future<String?> fetchWildScore();
}

/// Real HaReader: read-only REST calls against `GET /api/states/<entity>`.
/// Every call is wrapped so a network error, a timeout, or an HA-side 401/
/// 404 all degrade to "I don't know" rather than an exception reaching the
/// widget -- see the module docstring on HaReader.fetchOutsideTempF.
class HaClient implements HaReader {
  HaClient(this.config, {http.Client? httpClient, this.timeout = const Duration(seconds: 8)})
      : _http = httpClient ?? http.Client();

  final HaConfig config;
  final http.Client _http;
  final Duration timeout;

  Future<Map<String, dynamic>?> _getState(String entityId) async {
    final uri = Uri.parse('${config.baseUrl}/api/states/$entityId');
    try {
      final resp = await _http
          .get(uri, headers: {
            'Authorization': 'Bearer ${config.token}',
            'Content-Type': 'application/json',
          })
          .timeout(timeout);
      if (resp.statusCode != 200) return null;
      final decoded = jsonDecode(resp.body);
      if (decoded is Map<String, dynamic>) return decoded;
      return null;
    } on Object {
      // Deliberately broad: TimeoutException, SocketException, FormatException,
      // HandshakeException (HA cert) all mean the same thing to this widget --
      // "could not get a trustworthy answer this tick" -- and all must fail
      // soft per card #4850's reverts_if (crash/hang on an unreachable HA is
      // the one thing that sends this card back).
      return null;
    }
  }

  @override
  Future<double?> fetchOutsideTempF() async {
    final state = await _getState(HaEntities.outsideTempF);
    final raw = state?['state'];
    if (raw == null) return null;
    return double.tryParse(raw.toString());
  }

  @override
  Future<bool> fetchWildGameLive() async {
    final state = await _getState(HaEntities.wildGameLive);
    return state?['state'] == 'on';
  }

  @override
  Future<String?> fetchWildScore() async {
    final state = await _getState(HaEntities.wildScore);
    final raw = state?['state'];
    if (raw == null) return null;
    final text = raw.toString();
    return text.isEmpty ? null : text;
  }

  void close() => _http.close();
}

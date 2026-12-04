import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ha_info_strip/ha_info_strip.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _stateResponse(String entityId, String state) {
  return http.Response(
    jsonEncode({'entity_id': entityId, 'state': state, 'attributes': {}}),
    200,
  );
}

void main() {
  const config = HaConfig(baseUrl: 'http://ha.example', token: 'tok');

  test('parses a numeric temperature state', () async {
    final mock = MockClient((req) async {
      expect(req.url.path, '/api/states/${HaEntities.outsideTempF}');
      expect(req.headers['Authorization'], 'Bearer tok');
      return _stateResponse(HaEntities.outsideTempF, '44.78');
    });
    final client = HaClient(config, httpClient: mock);
    expect(await client.fetchOutsideTempF(), 44.78);
  });

  test('fetchOutsideTempF fails soft (null) on a 401', () async {
    final mock = MockClient((req) async => http.Response('401: Unauthorized', 401));
    final client = HaClient(config, httpClient: mock);
    expect(await client.fetchOutsideTempF(), isNull);
  });

  test('fetchOutsideTempF fails soft (null) when the connection throws', () async {
    final mock = MockClient((req) async => throw Exception('connection refused'));
    final client = HaClient(config, httpClient: mock);
    expect(await client.fetchOutsideTempF(), isNull);
  });

  test('fetchOutsideTempF fails soft (null) on a malformed body', () async {
    final mock = MockClient((req) async => http.Response('not json', 200));
    final client = HaClient(config, httpClient: mock);
    expect(await client.fetchOutsideTempF(), isNull);
  });

  test('wild game live reads the on/off state as a bool', () async {
    final onClient = HaClient(
      config,
      httpClient: MockClient((req) async => _stateResponse(HaEntities.wildGameLive, 'on')),
    );
    expect(await onClient.fetchWildGameLive(), isTrue);

    final offClient = HaClient(
      config,
      httpClient: MockClient((req) async => _stateResponse(HaEntities.wildGameLive, 'off')),
    );
    expect(await offClient.fetchWildGameLive(), isFalse);
  });

  test('wild game live defaults to false (never unknown) on failure', () async {
    final client = HaClient(
      config,
      httpClient: MockClient((req) async => http.Response('', 500)),
    );
    expect(await client.fetchWildGameLive(), isFalse);
  });

  test('wild score passes through the formatted score string', () async {
    final client = HaClient(
      config,
      httpClient: MockClient((req) async => _stateResponse(HaEntities.wildScore, 'MIN 2 - LAK 1')),
    );
    expect(await client.fetchWildScore(), 'MIN 2 - LAK 1');
  });

  test('wild score fails soft (null) on failure', () async {
    final client = HaClient(
      config,
      httpClient: MockClient((req) async => throw Exception('boom')),
    );
    expect(await client.fetchWildScore(), isNull);
  });
}

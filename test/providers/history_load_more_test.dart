// 打了新場次後按「載入更多」：不重複列出舊場次，也補上新場次。
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:agent_t/providers/match_history_provider.dart';
import 'package:agent_t/providers/riot_provider.dart';
import 'package:agent_t/services/match_client.dart';
import 'package:agent_t/services/riot_client.dart';

import '../riot_fixtures.dart';

void main() {
  /// 新的在前。
  late List<String> ids;

  Future<MatchHistoryProvider> setup() async {
    ids = [for (var i = 0; i < 12; i++) 'g$i'];
    final inner = riotClient();
    final client = MockClient((req) async {
      if (req.url.path == '/match-history/v1/history/puuid-1') {
        final start = int.parse(req.url.queryParameters['startIndex'] ?? '0');
        final end = int.parse(req.url.queryParameters['endIndex'] ?? '5');
        return http.Response(
            jsonEncode({
              'Total': ids.length,
              'History': [
                for (final id in ids.skip(start).take(end - start))
                  {
                    'MatchID': id,
                    'GameStartTime': 1760900000000,
                    'QueueID': 'competitive',
                  },
              ],
            }),
            200);
      }
      final copy = http.Request(req.method, req.url)
        ..headers.addAll(req.headers)
        ..bodyBytes = req.bodyBytes;
      return inner.send(copy).then(http.Response.fromStream);
    });
    final rc = RiotClient(client: client, pvpTimeout: null);
    final riot = RiotProvider(rc);
    await riot.login(fakeRedirect);
    return MatchHistoryProvider(MatchClient(rc), riot,
        pageSize: 4, delay: (_) async {});
  }

  List<String> shown(MatchHistoryProvider h) =>
      [for (final e in h.entries) e.ref.matchId];

  for (final added in [2, 6]) {
    test('新增 $added 場後載入更多：不重複、新場次排在最前面', () async {
      final h = await setup();
      await h.loadFirstPage();
      expect(shown(h), ['g0', 'g1', 'g2', 'g3']);
      ids.insertAll(0, [for (var i = 0; i < added; i++) 'new$i']);
      await h.loadMore();
      expect(shown(h), [
        for (var i = 0; i < added; i++) 'new$i',
        for (var i = 0; i < 8; i++) 'g$i',
      ]);
      expect(h.entries.every((e) => e.detail != null), isTrue);
    });
  }
}

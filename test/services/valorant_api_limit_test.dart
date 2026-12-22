
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:agent_t/services/valorant_api_client.dart';

void main() {
  test('同時最多 2 個請求，全部都會完成（含失敗的）', () async {
    var active = 0;
    var peak = 0;
    final client = SharedGetClient(MockClient((req) async {
      active++;
      if (active > peak) peak = active;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      active--;
      if (req.url.path == '/1') throw http.ClientException('x');
      return http.Response('ok', 200);
    }));
    final results = await Future.wait([
      for (var i = 0; i < 6; i++)
        client
            .get(Uri.parse('https://valorant-api.com/$i'))
            .then((r) => r.body, onError: (_) => 'error'),
    ]);
    expect(peak, SharedGetClient.maxConcurrent);
    expect(results, ['ok', 'error', 'ok', 'ok', 'ok', 'ok']);
  });
}

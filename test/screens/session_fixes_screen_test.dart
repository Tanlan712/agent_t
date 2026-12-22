// 即時對局頁的輪詢、對戰紀錄的重新整理、遠端選角與背景續期。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:agent_t/providers/remote_actions.dart';
import 'package:agent_t/providers/riot_provider.dart';
import 'package:agent_t/providers/settings_provider.dart';
import 'package:agent_t/screens/live_page.dart';
import 'package:agent_t/screens/match_history_page.dart';
import 'package:agent_t/services/remote_client.dart';
import 'package:agent_t/services/riot_client.dart';
import 'package:agent_t/storage/session_storage.dart';
import 'package:agent_t/storage/settings_storage.dart';
import 'package:agent_t/widgets/riot_auto_renew.dart';

import '../app_harness.dart';
import '../riot_fixtures.dart';
import '../shell/app_shell_test.dart' show setWidth;

void main() {
  Future<void> drain(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
    }
  }

  testWidgets('即時對局：先開頁面再登入、401 後重新登入都會開始輪詢', (tester) async {
    setWidth(tester, 1400);
    final requests = <http.Request>[];
    final h =
        await Harness.create(tester, riotHttp: riotClient(requests: requests));
    int polls() =>
        requests.where((r) => r.url.path.startsWith('/session/')).length;
    await tester.pumpWidget(h.wrap(home: const LivePage()));
    await drain(tester);
    expect(polls(), 0);
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    await drain(tester);
    expect(find.text('隊伍・大廳'), findsOneWidget);
    expect(polls(), 1);

    h.riot.expire();
    await drain(tester);
    expect(find.text('登入 Riot 以查看即時對局'), findsOneWidget);
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    await drain(tester);
    expect(find.text('隊伍・大廳'), findsOneWidget);
    expect(polls(), 2);
    await tester.pumpWidget(h.wrap(home: const SizedBox()));
  });

  testWidgets('對戰紀錄：右上角可以重新整理', (tester) async {
    setWidth(tester, 1400);
    final requests = <http.Request>[];
    final h =
        await Harness.create(tester, riotHttp: riotClient(requests: requests));
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    await tester.pumpWidget(h.wrap(home: const MatchHistoryPage()));
    await drain(tester);
    int reads() => requests
        .where((r) => r.url.path == '/match-history/v1/history/puuid-1')
        .length;
    final before = reads();
    await tester.tap(find.byKey(const ValueKey('history-refresh')));
    await drain(tester);
    expect(reads(), before + 1);
  });

  test('遠端選角改選的特務記在 RemoteActions，只用於同一場', () {
    final rc = RiotClient(client: riotClient());
    final actions =
        RemoteActions(RemoteClient(rc, allowed: () => true), RiotProvider(rc));
    actions.pickAgent('m1', 'agent-a');
    expect(actions.pickedAgent('m1'), 'agent-a');
    expect(actions.pickedAgent('m2'), isNull);
  });

  testWidgets('背景續期中切換帳號：放棄舊的、為新帳號重開', (tester) async {
    var now = DateTime(2026, 10, 22, 12);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final inner = riotClient();
    final riot = RiotProvider(RiotClient(client: MockClient((req) async {
      final copy = http.Request(req.method, req.url)
        ..headers.addAll(req.headers)
        ..bodyBytes = req.bodyBytes;
      return inner.send(copy).then(http.Response.fromStream);
    })), now: () => now, storage: SessionStorage(prefs));
    final other =
        fakeRedirect.replaceAll(fakeAccessToken, fakeJwt({'sub': 'puuid-2'}));
    await tester.runAsync(() => riot.login(other, autoRenew: true));
    await tester.runAsync(() => riot.login(fakeRedirect, autoRenew: true));
    final redirects = <void Function(String)>[];
    final keys = <Key?>{};
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: riot),
        ChangeNotifierProvider(
            create: (_) => SettingsProvider(SettingsStorage(prefs))),
      ],
      child: MaterialApp(
        home: RiotAutoRenew(
          enabled: true,
          silentLogin: (onRedirect) {
            redirects.add(onRedirect);
            return Builder(builder: (context) {
              keys.add(
                  context.findAncestorWidgetOfExactType<KeyedSubtree>()?.key);
              return const SizedBox(key: ValueKey('silent-login'));
            });
          },
          child: const Text('home'),
        ),
      ),
    ));
    now = now.add(const Duration(hours: 2));
    await tester.pump(const Duration(minutes: 1));
    final first = redirects.first;
    await tester.runAsync(() => riot.switchAccount('puuid-2'));
    await tester.pump();
    await tester.pump();
    expect(keys.length, 2);
    // 舊內嵌頁晚到的跳轉不理會。
    first(fakeRedirect);
    await tester.pump();
    expect(riot.activePuuid, 'puuid-2');
    expect(find.byKey(const ValueKey('silent-login')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}

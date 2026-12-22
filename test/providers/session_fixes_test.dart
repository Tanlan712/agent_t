// 修正過的問題各一個回歸測試（登入狀態、換帳號、快取、限流）。
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:agent_t/providers/catalog_provider.dart';
import 'package:agent_t/providers/collection_provider.dart';
import 'package:agent_t/providers/live_party_provider.dart';
import 'package:agent_t/providers/loadout_provider.dart';
import 'package:agent_t/providers/match_detail_cache.dart';
import 'package:agent_t/providers/player_history_provider.dart';
import 'package:agent_t/providers/recent_form_loader.dart';
import 'package:agent_t/providers/riot_provider.dart';
import 'package:agent_t/providers/shop_provider.dart';
import 'package:agent_t/services/catalog_api.dart';
import 'package:agent_t/services/live_client.dart';
import 'package:agent_t/services/match_client.dart';
import 'package:agent_t/services/remote_client.dart';
import 'package:agent_t/services/riot_client.dart';
import 'package:agent_t/storage/catalog_cache.dart';
import 'package:agent_t/storage/session_storage.dart';
import 'package:agent_t/storage/shop_storage.dart';

import '../fixtures.dart';
import '../riot_fixtures.dart';

/// 第二個帳號的跳轉網址。
final otherRedirect =
    fakeRedirect.replaceAll(fakeAccessToken, fakeJwt({'sub': 'puuid-2'}));

/// [riotClient] 外面包一層：記錄請求，路徑含 [hold] 的請求要等 [release]。
class Gate {
  final List<http.Request> requests = [];
  final http.Client inner;
  String? hold;
  int? Function(http.Request)? status;
  final _release = Completer<void>();
  late final http.Client client = MockClient((req) async {
    requests.add(req);
    final code = status?.call(req);
    if (code != null) return http.Response('{}', code);
    final h = hold;
    if (h != null && '${req.url}'.contains(h)) await _release.future;
    final copy = http.Request(req.method, req.url)
      ..headers.addAll(req.headers)
      ..bodyBytes = req.bodyBytes;
    return inner.send(copy).then(http.Response.fromStream);
  });

  Gate([http.Client? inner]) : inner = inner ?? riotClient();

  void release() => _release.complete();

  int count(String fragment) =>
      requests.where((r) => '${r.url}'.contains(fragment)).length;
}

Future<void> pump([int ms = 30]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  RiotClient rcOf(Gate g, {bool cooldown = false}) =>
      RiotClient(client: g.client, pvpTimeout: null, pvpCooldown: cooldown);

  Future<CatalogProvider> catalog() async {
    final c = CatalogProvider(
        CatalogApi(client: MockClient(fixtureHandler)), CatalogCache(prefs));
    await c.init();
    return c;
  }

  test('token 到期：清掉凍結的即時畫面並提示重新登入', () async {
    var now = DateTime(2026, 10, 22, 12);
    final g = Gate(riotClient(pregameStatus: 200));
    final rc = rcOf(g);
    final riot =
        RiotProvider(rc, now: () => now, storage: SessionStorage(prefs));
    await riot.login(fakeRedirect);
    final live = LivePartyProvider(LiveClient(rc), MatchClient(rc), riot);
    await live.refresh();
    expect(live.pregame, isNotNull);
    var notified = 0;
    riot.addListener(() => notified++);
    now = now.add(const Duration(hours: 2));
    await live.refresh();
    expect(live.pregame, isNull);
    expect(live.status, LiveStatus.loggedOut);
    expect(riot.needsRelogin, isTrue);
    expect(notified, greaterThan(0));
  });

  test('另一個帳號登入被拒絕：目前的登入不受影響', () async {
    final g = Gate();
    final riot = RiotProvider(rcOf(g), storage: SessionStorage(prefs));
    await riot.login(fakeRedirect);
    g.status = (r) => r.url.host.startsWith('entitlements') ? 401 : null;
    expect(await riot.login(otherRedirect), RiotProvider.invalidLoginMessage);
    expect(riot.isLoggedIn, isTrue);
    expect(riot.session!.puuid, 'puuid-1');
  });

  test('續期途中登出：不會又登入回去', () async {
    final g = Gate();
    final riot = RiotProvider(rcOf(g), storage: SessionStorage(prefs));
    await riot.login(fakeRedirect, autoRenew: true);
    g.hold = 'entitlements.auth';
    final renewing = riot.renew(fakeRedirect);
    riot.logout();
    g.release();
    expect(await renewing, isNotNull);
    expect(riot.session, isNull);
    expect(prefs.containsKey(SessionStorage.key), isFalse);
  });

  test('同一個帳號再登入一次：保留錢包與已擁有', () async {
    final c = await catalog();
    final riot = RiotProvider(rcOf(Gate()));
    await riot.login(fakeRedirect);
    await riot.sync(shop: ShopProvider(ShopStorage(prefs)), catalog: c);
    await riot.login(fakeRedirect);
    expect(riot.wallet, isNotNull);
    expect(riot.ownedSkinUuids, isNotEmpty);
  });

  test('登出 A 再登入 B：看不到 A 的商店', () async {
    final c = await catalog();
    final shop = ShopProvider(ShopStorage(prefs));
    final riot = RiotProvider(rcOf(Gate()), storage: SessionStorage(prefs));
    riot.onAccountChanged = shop.switchAccount;
    await riot.login(fakeRedirect);
    await riot.sync(shop: shop, catalog: c);
    riot.logout();
    await pump();
    // 登出後畫面保留，但不再存在本機（重開頁面後換人登入也看不到）。
    expect(shop.shop.daily, isNotEmpty);
    expect(ShopStorage(prefs).load().daily, anyOf(isNull, isEmpty));
    await riot.login(otherRedirect);
    await pump();
    expect(shop.shop.daily, anyOf(isNull, isEmpty));
  });

  test('同步途中換帳號：舊帳號的結果丟棄', () async {
    final c = await catalog();
    final g = Gate();
    final shop = ShopProvider(ShopStorage(prefs));
    final riot = RiotProvider(rcOf(g), storage: SessionStorage(prefs));
    riot.onAccountChanged = shop.switchAccount;
    await riot.login(fakeRedirect);
    g.hold = '/storefront/puuid-1';
    final syncing = riot.sync(shop: shop, catalog: c);
    await pump();
    await riot.login(otherRedirect);
    g.release();
    expect(await syncing, RiotProvider.switchedMessage);
    expect(riot.wallet, isNull);
    expect(shop.shop.daily, anyOf(isNull, isEmpty));
    expect(riot.isBusy, isFalse);
  });

  test('第一次讀裝備途中換帳號：不套用舊帳號的裝備', () async {
    final g = Gate();
    final rc = rcOf(g);
    final riot = RiotProvider(rc);
    await riot.login(fakeRedirect);
    final loadout =
        LoadoutProvider(RemoteClient(rc, allowed: () => true), riot);
    g.hold = '/playerloadout';
    final loading = loadout.load();
    await pump();
    await riot.login(otherRedirect);
    g.release();
    await loading;
    expect(loadout.equipped('w-phantom'), isNull);
    expect(loadout.loading, isFalse);
  });

  test('玩家頁關閉後不再送請求', () async {
    final g = Gate();
    final rc = rcOf(g);
    final riot = RiotProvider(rc);
    await riot.login(fakeRedirect);
    final history = PlayerHistoryProvider(
        MatchClient(rc), riot, MatchDetailCache(),
        puuid: 'mate', delay: (_) async {});
    g.hold = '/match-details/';
    final loading = history.loadFirstPage();
    await pump();
    final sent = g.count('.a.pvp.net');
    history.dispose();
    g.release();
    await loading;
    await pump();
    expect(g.count('.a.pvp.net'), sent);
  });

  test('限流冷卻中：遠端寫入立刻失敗，不會晚點才送出', () async {
    final g = Gate();
    final rc = rcOf(g, cooldown: true);
    final riot = RiotProvider(rc);
    await riot.login(fakeRedirect);
    final remote = RemoteClient(rc, allowed: () => true);
    g.status = (r) => r.url.path.contains('wallet') ? 429 : null;
    await expectLater(
        rc.fetchWallet(riot.session!), throwsA(isA<RiotApiException>()));
    await expectLater(
        remote.lockAgent(riot.session!, 'm', 'a'),
        throwsA(isA<RiotApiException>().having((e) => e.message, 'message',
            contains(RiotClient.coolingDownMessage))));
    await expectLater(remote.fetchLoadout(riot.session!, failFast: true),
        throwsA(isA<RiotApiException>()));
    expect(g.count('/lock/'), 0);
    expect(g.count('/playerloadout'), 0);
  });

  test('同步讀過的造型等級，收藏不重抓；重新整理才重抓', () async {
    final c = await catalog();
    final g = Gate();
    final rc = rcOf(g);
    final riot = RiotProvider(rc);
    final collection = CollectionProvider(riot, rc, delay: (_) async {});
    await riot.login(fakeRedirect);
    await riot.sync(shop: ShopProvider(ShopStorage(prefs)), catalog: c);
    await collection.load();
    expect(g.count('/${ItemTypes.skinLevel}'), 1);
    expect(collection.owned[ItemTypes.skinLevel], contains('lvl-odin'));
    await collection.refresh();
    expect(g.count('/${ItemTypes.skinLevel}'), 2);
  });

  test('場次快取只留最近用到的幾場', () async {
    final g = Gate();
    final rc = rcOf(g);
    final riot = RiotProvider(rc);
    await riot.login(fakeRedirect);
    final cache = MatchDetailCache(capacity: 2);
    final client = MatchClient(rc);
    for (final id in ['a', 'b', 'a', 'c', 'a', 'b']) {
      await cache.json(riot.session!, id, client);
    }
    expect(g.count('/matches/a'), 1);
    expect(g.count('/matches/b'), 2);
  });

  group('最近戰績會更新', () {
    var now = DateTime(2026, 10, 22, 12);
    late Gate g;
    late RecentFormLoader loader;
    final mmrStatus = <String, int>{};

    Future<void> setUpLoader() async {
      now = DateTime(2026, 10, 22, 12);
      mmrStatus.clear();
      g = Gate(riotClient(otherMmrStatus: mmrStatus));
      final rc = rcOf(g);
      final riot = RiotProvider(rc);
      await riot.login(fakeRedirect);
      loader = RecentFormLoader(MatchClient(rc), riot, MatchDetailCache(),
          now: () => now, delay: (_) async {});
    }

    Future<void> request({bool profile = false}) async {
      loader.request(['mate'],
          seasonId: 'season-1',
          rankFor: {'mate'},
          profileFor: profile ? {'mate'} : const {});
      await pump(80);
    }

    test('超過期限重讀戰績與牌位，場次詳情仍走快取', () async {
      await setUpLoader();
      await request();
      final details = g.count('/match-details/');
      await request();
      expect(g.count('/history/mate'), 1);
      now = now.add(const Duration(minutes: 11));
      await request();
      expect(g.count('/history/mate'), 2);
      expect(g.count('/mmr/v1/players/mate'), 2);
      expect(g.count('/match-details/'), details);
    });

    test('新的一場清掉舊結果，同一場只清一次', () async {
      await setUpLoader();
      await request();
      loader.enterMatch('m-new', ['mate']);
      expect(loader.status('mate'), FormStatus.pending);
      await request();
      loader.enterMatch('m-new', ['mate']);
      expect(loader.status('mate'), FormStatus.done);
    });

    test('牌位讀取失敗下次會再試', () async {
      await setUpLoader();
      mmrStatus['mate'] = 500;
      await request();
      expect(loader.rank('mate', 'season-1').status, RankStatus.unavailable);
      mmrStatus.clear();
      await request();
      expect(loader.rank('mate', 'season-1').status, RankStatus.visible);
    });

    test('牌位與 MMR 共用同一個請求', () async {
      await setUpLoader();
      await request(profile: true);
      expect(g.count('/mmr/v1/players/mate'), 1);
      expect(loader.mmr('mate'), isNotNull);
      expect(loader.rank('mate', 'season-1').seasonTier, 21);
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agent_t/widgets/hud/hud.dart';
import 'package:agent_t/models/current_shop.dart';
import 'package:agent_t/models/skin_info.dart';
import 'package:agent_t/models/tier.dart';
import 'package:agent_t/screens/my_shop_page.dart';
import 'package:agent_t/shell/nav_items.dart' show wishlistEnabled;
import 'package:agent_t/widgets/skin_card.dart';
import 'package:agent_t/widgets/skin_tile.dart';

import '../app_harness.dart';
import '../catalog_helpers.dart';
import '../riot_fixtures.dart';
import '../shell/app_shell_test.dart' show setWidth;

void main() {
  group('Riot 連動', riotTests);
  group('響應式版面', layoutTests);
  final now = DateTime(2026, 10, 19, 10);
  final expires = DateTime(2026, 10, 20, 8);

  CurrentShop dailyShop(List<String> ids) => CurrentShop(
        daily: [for (final id in ids) ShopEntry(skinUuid: id, price: 1775)],
        dailyExpiresAt: expires,
      );

  testWidgets('願望清單造型上架時顯示計數與金框', (tester) async {
    final h = await Harness.create(tester,
        shop: dailyShop(['o', 'p', 'i', 'r']), wishlist: ['o', 'x']);
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('shop-wishlist-hits')),
            matching: find.text('今天有 1 個願望清單造型上架')),
        findsOneWidget);
    expect(find.text('★ 願望清單'), findsOneWidget);
    expect(find.text('剩餘 22 小時 0 分'), findsOneWidget);
  }, skip: !wishlistEnabled);

  testWidgets('願望清單暫時關閉：有上架也不顯示卡片與金框', (tester) async {
    final h = await Harness.create(tester,
        shop: dailyShop(['o', 'p', 'i', 'r']), wishlist: ['o', 'x']);
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shop-wishlist-hits')), findsNothing);
    expect(find.text('★ 願望清單'), findsNothing);
    expect(find.textContaining('願望清單'), findsNothing);
  }, skip: wishlistEnabled);

  testWidgets('配件商店：同步到時顯示類別與王國幣價格', (tester) async {
    setWidth(tester, 1400);
    final h = await Harness.create(tester,
        shop: CurrentShop(
          daily: dailyShop(['o', 'p', 'i', 'r']).daily,
          dailyExpiresAt: expires,
          accessories: const [
            AccessoryEntry(
                itemTypeId: 'dd3bf334-87f3-40bd-b043-682a57a8dc3a',
                itemId: 'buddy-1',
                price: 3000),
            AccessoryEntry(
                itemTypeId: 'de7caa6b-adf7-4588-bbd1-143831e786c6',
                itemId: 'title-1',
                price: 2000),
          ],
          accessoryEndsAt: now.add(const Duration(days: 3, hours: 2)),
        ));
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shop-accessories')), findsOneWidget);
    expect(find.textContaining('吊飾 · 3000 王國幣'), findsOneWidget);
    expect(find.textContaining('稱號 · 2000 王國幣'), findsOneWidget);
    expect(find.text('剩餘 3 天 2 小時'), findsOneWidget);
  });

  testWidgets('沒有配件商店資料時不顯示', (tester) async {
    final h =
        await Harness.create(tester, shop: dailyShop(['o', 'p', 'i', 'r']));
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shop-accessories')), findsNothing);
  });

  testWidgets('過期的每日商店標示且不計入', (tester) async {
    final h = await Harness.create(tester,
        shop: dailyShop(['o', 'p', 'i', 'r']), wishlist: ['o']);
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => expires)));
    await tester.pumpAndSettle();
    expect(find.text('已過期，請更新'), findsOneWidget);
    expect(find.textContaining('今天有'), findsNothing);
  });

  testWidgets('目錄裡找不到的造型顯示未知造型', (tester) async {
    setWidth(tester, 1440);
    final h =
        await Harness.create(tester, shop: dailyShop(['o', 'p', 'i', 'gone']));
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
    await tester.pumpAndSettle();
    expect(find.text('未知造型'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('空商店三區只顯示空狀態標題', (tester) async {
    final h = await Harness.create(tester);
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
    await tester.pumpAndSettle();
    // 夜市的空狀態是「尚未開放」，其他兩區是「還沒有資料」。
    expect(find.text('尚未輸入'), findsNothing);
    expect(find.text('尚未開放'), findsOneWidget);
    expect(find.text('還沒有資料'), findsNWidgets(2));
    expect(find.text('每日商店'), findsOneWidget);
    expect(find.text('夜市'), findsOneWidget);
    // 夜市只能由登入同步取得：沒有新增／編輯按鈕，說明也不提手動輸入。
    final night =
        find.ancestor(of: find.text('夜市'), matching: find.byType(PanelCard));
    expect(find.descendant(of: night.first, matching: find.text('新增')),
        findsNothing);
    expect(
        find.descendant(of: night.first, matching: find.textContaining('手動')),
        findsNothing);
    // 商店只能由登入同步取得（使用者決定 2026-10-22）：三區都沒有新增／編輯，
    // 也沒有「手動輸入」。
    expect(find.text('新增'), findsNothing);
    expect(find.text('編輯'), findsNothing);
    expect(find.textContaining('手動'), findsNothing);
    expect(find.text('精選組合包'), findsOneWidget);
    expect(find.byType(EmptyState), findsNWidgets(3));
    expect(find.text('今天沒有願望清單造型'),
        wishlistEnabled ? findsOneWidget : findsNothing);
  });

  testWidgets('有每日商店資料時也不能編輯', (tester) async {
    setWidth(tester, 1440);
    final h = await Harness.create(tester, shop: dailyShop(['o', 'p']));
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
    await tester.pumpAndSettle();
    expect(find.text('編輯'), findsNothing);
    expect(find.text('新增'), findsNothing);
  });

  testWidgets('關閉標示願望清單時不顯示金框', (tester) async {
    final h = await Harness.create(tester,
        shop: dailyShop(['o', 'p', 'i', 'r']), wishlist: ['o']);
    await h.settings.setHighlightWishlist(false);
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
    await tester.pumpAndSettle();
    expect(find.text('★ 願望清單'), findsNothing);
    expect(find.textContaining('今天有'), findsNothing);
    // 關閉標示時不能說「今天沒有」，改說明已關閉。
    expect(find.text('今天沒有願望清單造型'), findsNothing);
    expect(find.text('已關閉願望清單標示'), findsOneWidget);
  }, skip: !wishlistEnabled);

  testWidgets('目錄下載失敗時顯示重試', (tester) async {
    final h =
        await Harness.create(tester, catalog: await failedCatalog(tester));
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
    await tester.pump();
    expect(find.text('重試'), findsOneWidget);
  });
}

void riotTests() {
  final now = DateTime.now();

  testWidgets('未登入時顯示登入 Riot 入口', (tester) async {
    final h = await Harness.create(tester);
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
    await tester.pumpAndSettle();
    expect(find.text('登入 Riot 以自動同步'), findsOneWidget);
    expect(find.byKey(const ValueKey('shop-login-hero')), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '登入 Riot'), findsOneWidget);
  });

  for (final width in [1440.0, 800.0]) {
    testWidgets('${width.toInt()} 寬：右欄有 KPI 時，每日商店與夜市之間沒有空白', (tester) async {
      setWidth(tester, width);
      final h = await Harness.create(tester,
          catalog: await loadedCatalog(tester, skins: const [
            SkinInfo(
                uuid: 'skin-odin',
                name: '凌空之志 奧丁',
                weaponName: '奧丁',
                tier: Tier.deluxe,
                levelUuid: 'lvl-odin'),
          ]));
      await tester.runAsync(() => h.riot.login(fakeRedirect));
      await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('從 Riot 同步'));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      final daily = tester.getRect(find.byKey(const ValueKey('shop-daily')));
      final night = tester.getRect(find.byKey(const ValueKey('shop-night')));
      expect(find.byKey(const ValueKey('shop-kpi')), findsOneWidget);
      expect(night.top - daily.bottom, lessThanOrEqualTo(24));
      expect(tester.takeException(), isNull);
    });
  }

  Finder statIn(String key, String text) => find.descendant(
      of: find.byKey(ValueKey(key)), matching: find.textContaining(text));

  Future<void> loadStats(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (find
              .byKey(const ValueKey('stats-summary-puuid-1'))
              .evaluate()
              .isNotEmpty &&
          find.textContaining('讀取中').evaluate().isEmpty) {
        break;
      }
    }
  }

  for (final width in [1440.0, 375.0]) {
    testWidgets('${width.toInt()} 寬：帳號列顯示我的戰鬥數據', (tester) async {
      setWidth(tester, width);
      final h = await Harness.create(tester);
      await tester.runAsync(() => h.riot.login(fakeRedirect));
      await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
      await loadStats(tester);
      expect(statIn('stats-current-puuid-1', '未定級'), findsOneWidget);
      expect(statIn('stats-last-puuid-1', '競技'), findsOneWidget);
      expect(statIn('stats-last-puuid-1', '20 / 12 / 4'), findsOneWidget);
      expect(statIn('stats-last-puuid-1', '表現 265'), findsOneWidget);
      expect(statIn('stats-last-puuid-1', 'ACS 191'), findsOneWidget);
      expect(statIn('stats-summary-puuid-1', '最近 20 場'), findsOneWidget);
      expect(statIn('stats-summary-puuid-1', '勝率 100%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('已登入時顯示帳號、同步按鈕，同步後顯示錢包與已擁有', (tester) async {
    final h = await Harness.create(tester,
        catalog: await loadedCatalog(tester, skins: const [
          SkinInfo(
              uuid: 'skin-odin',
              name: '凌空之志 奧丁',
              weaponName: '奧丁',
              tier: Tier.deluxe,
              levelUuid: 'lvl-odin'),
        ]));
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
    await tester.pumpAndSettle();
    expect(find.text('已登入：Tester#TW1（ap）'), findsOneWidget);
    // 已登入時空區塊的提示改成同步，不再叫人登入。
    expect(find.textContaining('登入 Riot 自動同步'), findsNothing);
    expect(find.textContaining('從 Riot 同步'), findsWidgets);
    await tester.tap(find.text('從 Riot 同步'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    Finder kpi(String t) => find.descendant(
        of: find.byKey(const ValueKey('shop-kpi')), matching: find.text(t));
    expect(kpi('1500'), findsOneWidget);
    expect(kpi('120'), findsOneWidget);
    expect(kpi('3000'), findsOneWidget);
    // 刷新倒數在每日商店標題、已擁有造型數在我的收藏，KPI 只剩錢包。
    expect(kpi('商店刷新'), findsNothing);
    expect(kpi('已擁有造型'), findsNothing);
    expect(find.byKey(const ValueKey('shop-login-hero')), findsNothing);
    expect(find.text('已擁有'), findsWidgets);
    expect(h.shop.shop.daily.first.skinUuid, 'skin-odin');
  });

  testWidgets('360 寬、已登入有錢包：帳號列不溢出', (tester) async {
    setWidth(tester, 360);
    final h = await Harness.create(tester,
        catalog: await loadedCatalog(tester, skins: const [
          SkinInfo(
              uuid: 'skin-odin',
              name: '凌空之志 奧丁',
              weaponName: '奧丁',
              tier: Tier.deluxe,
              levelUuid: 'lvl-odin'),
        ]));
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    await tester.runAsync(() => h.riot.sync(shop: h.shop, catalog: h.catalog));
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
    await tester.pumpAndSettle();
    Finder kpi(String t) => find.descendant(
        of: find.byKey(const ValueKey('shop-kpi')), matching: find.text(t));
    expect(kpi('1500'), findsOneWidget);
    expect(kpi('120'), findsOneWidget);
    expect(kpi('3000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SkinTile owned 顯示已擁有', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: SkinTile(skin: odin, owned: true))));
    expect(find.text('已擁有'), findsOneWidget);
  });
}

void layoutTests() {
  final now = DateTime(2026, 10, 19, 10);
  final shop = CurrentShop(
    daily: [
      for (final id in ['o', 'p', 'i', 'r'])
        ShopEntry(skinUuid: id, price: 1775),
    ],
    dailyExpiresAt: DateTime(2026, 10, 20, 8),
  );

  List<double> cardTops(WidgetTester tester) => [
        for (final e in find.byType(SkinCard).evaluate())
          tester.getTopLeft(find.byWidget(e.widget)).dy,
      ];

  testWidgets('1440 寬、未登入：沒有右欄，每日商店佔滿整列', (tester) async {
    setWidth(tester, 1440);
    final h = await Harness.create(tester, shop: shop);
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shop-kpi')), findsNothing);
    final daily = tester.getRect(find.byKey(const ValueKey('shop-daily')));
    final night = tester.getRect(find.byKey(const ValueKey('shop-night')));
    expect(daily.width, night.width);
    expect(daily.width, greaterThan(1000));
  });

  testWidgets('帳號列與每日商店標題之間有間距', (tester) async {
    setWidth(tester, 1400);
    final h = await Harness.create(tester);
    await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
    await tester.pumpAndSettle();
    final barBottom = tester
        .getBottomLeft(find.ancestor(
            of: find.text('登入 Riot 以自動同步'),
            matching: find.byKey(const ValueKey('shop-login-hero'))))
        .dy;
    final headerTop = tester.getTopLeft(find.text('每日商店')).dy;
    expect(headerTop - barBottom, greaterThanOrEqualTo(16));
  });

  for (final width in [390.0, 768.0, 1280.0, 1440.0]) {
    final rows = width < 600 ? 2 : 1;
    testWidgets('${width.toInt()} 寬：每日 4 款全部看得到（$rows 列），卡片不會太大',
        (tester) async {
      setWidth(tester, width);
      final h = await Harness.create(tester, shop: shop);
      await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
      await tester.pumpAndSettle();
      final tops = cardTops(tester);
      expect(tops.length, 4);
      expect(tops.toSet().length, rows);
      for (final e in find.byType(SkinCard).evaluate()) {
        expect(tester.getSize(find.byWidget(e.widget)).width,
            lessThanOrEqualTo(260));
      }
      expect(tester.takeException(), isNull);
    });
  }

  group('精選組合包', () {
    final bundled = CurrentShop(
      daily: const [ShopEntry(skinUuid: 'o', price: 1275)],
      dailyExpiresAt: now.add(const Duration(hours: 5)),
      featuredBundles: [
        BundleEntry(
            bundleUuid: 'b',
            price: 7100,
            endsAt: now.add(const Duration(days: 3, hours: 4))),
        BundleEntry(
            bundleUuid: 'b2',
            price: 5000,
            endsAt: now.add(const Duration(hours: 2, minutes: 30))),
      ],
    );

    testWidgets('放在每日商店上方；多個都顯示；有剩餘時間；不能編輯', (tester) async {
      setWidth(tester, 1440);
      final h = await Harness.create(tester, shop: bundled);
      await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
      await tester.pumpAndSettle();
      final section = find.byKey(const ValueKey('shop-bundles'));
      expect(
          tester.getTopLeft(section).dy,
          lessThan(
              tester.getTopLeft(find.byKey(const ValueKey('shop-daily'))).dy));
      expect(find.byKey(const ValueKey('shop-bundle-b')), findsOneWidget);
      expect(find.byKey(const ValueKey('shop-bundle-b2')), findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('shop-bundle-b')),
              matching: find.text('剩餘 3 天 4 小時')),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('shop-bundle-b2')),
              matching: find.text('剩餘 2 小時 30 分')),
          findsOneWidget);
      expect(find.descendant(of: section, matching: find.text('編輯')),
          findsNothing);
      expect(find.descendant(of: section, matching: find.text('新增')),
          findsNothing);
    });

    testWidgets('目錄沒有的組合包：用內含造型湊名稱，不顯示「未知組合包」', (tester) async {
      setWidth(tester, 1440);
      final h = await Harness.create(tester,
          shop: CurrentShop(
            daily: const [ShopEntry(skinUuid: 'o', price: 1275)],
            dailyExpiresAt: now.add(const Duration(hours: 5)),
            featuredBundles: [
              BundleEntry(
                  bundleUuid: 'b',
                  price: 7100,
                  endsAt: now.add(const Duration(days: 3))),
              BundleEntry(
                  bundleUuid: 'new',
                  price: 1375,
                  endsAt: now.add(const Duration(days: 22)),
                  skinUuids: const ['r']),
              BundleEntry(
                  bundleUuid: 'b3',
                  price: 2320,
                  endsAt: now.add(const Duration(hours: 9, minutes: 5))),
            ],
          ));
      await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('shop-bundle-new')),
              matching: find.text('掠奪者')),
          findsOneWidget);
      // 最後一張卡下面的剩餘時間完整顯示在區塊內。
      final last = find.descendant(
          of: find.byKey(const ValueKey('shop-bundle-b3')),
          matching: find.text('剩餘 9 小時 5 分'));
      expect(last, findsOneWidget);
      expect(
          tester.getBottomLeft(last).dy,
          lessThanOrEqualTo(tester
              .getBottomLeft(find.byKey(const ValueKey('shop-bundles')))
              .dy));
      expect(tester.takeException(), isNull);
    });

    testWidgets('375 寬：多個組合包不溢出', (tester) async {
      setWidth(tester, 375);
      final h = await Harness.create(tester, shop: bundled);
      await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('shop-bundle-b')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('戰術 HUD', () {
    testWidgets('未登入時沒有 KPI，刷新倒數在每日商店標題', (tester) async {
      final h = await Harness.create(tester,
          shop: CurrentShop(
            daily: const [ShopEntry(skinUuid: 'o', price: 1275)],
            dailyExpiresAt: now.add(const Duration(hours: 22)),
          ));
      await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
      await tester.pumpAndSettle();
      Finder kpi(String t) => find.descendant(
          of: find.byKey(const ValueKey('shop-kpi')), matching: find.text(t));
      expect(find.byKey(const ValueKey('shop-kpi')), findsNothing);
      expect(kpi('VP'), findsNothing);
      expect(find.text('商店刷新'), findsNothing);
      expect(find.text('剩餘 22 小時 0 分'), findsOneWidget);
    });

    testWidgets('夜市有資料時也沒有編輯按鈕', (tester) async {
      final h = await Harness.create(tester,
          shop: CurrentShop(nightMarket: const [
            NightMarketEntry(
                skinUuid: 'o', originalPrice: 1775, discountedPrice: 1065),
          ], nightMarketEndsAt: now.add(const Duration(days: 3))));
      await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
      await tester.pumpAndSettle();
      final night =
          find.ancestor(of: find.text('夜市'), matching: find.byType(PanelCard));
      expect(find.descendant(of: night.first, matching: find.text('編輯')),
          findsNothing);
    });

    testWidgets('夜市折扣用 StatusChip 顯示百分比', (tester) async {
      final h = await Harness.create(tester,
          shop: CurrentShop(
            nightMarket: const [
              NightMarketEntry(
                  skinUuid: 'o', originalPrice: 1000, discountedPrice: 700),
            ],
            nightMarketEndsAt: now.add(const Duration(days: 3)),
          ));
      await tester.pumpWidget(h.wrap(home: MyShopPage(now: () => now)));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(StatusChip, '-30%'), findsOneWidget);
    });
  });
}

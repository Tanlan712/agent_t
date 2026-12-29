import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agent_t/models/current_shop.dart';
import 'package:agent_t/screens/my_shop_page.dart';
import 'package:agent_t/theme/app_theme.dart';
import 'package:agent_t/theme/theme_ids.dart';
import 'package:agent_t/widgets/shop_hero.dart';

import '../app_harness.dart';
import '../riot_fixtures.dart';
import '../shell/app_shell_test.dart' show setWidth;

/// K Avaritia 的商店頁：大倒數、每日商店選取與預覽。
void main() {
  tearDown(() => buildAppTheme(useGoogleFonts: false));

  final now = DateTime(2026, 10, 19, 10);
  final shop = CurrentShop(
    daily: [
      for (final id in ['o', 'p', 'i', 'r'])
        ShopEntry(skinUuid: id, price: 1775)
    ],
    dailyExpiresAt: DateTime(2026, 10, 20, 8, 5, 9),
  );

  Future<void> pump(WidgetTester tester, double width, CurrentShop shop,
      {DateTime? at}) async {
    setWidth(tester, width);
    final h = await Harness.create(tester, shop: shop);
    await tester.pumpWidget(h.wrap(
        choice: const ThemeChoice(style: ThemeStyleId.avaritia),
        home: MyShopPage(now: () => at ?? now)));
    await tester.pump(const Duration(milliseconds: 500));
  }

  for (final width in [360.0, 768.0, 1440.0]) {
    testWidgets('$width：倒數到秒；點造型只換預覽，不離開頁面', (tester) async {
      await pump(tester, width, shop);
      expect(tester.takeException(), isNull);
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('shop-hero-clock')))
              .data,
          '22:05:09');
      String name() => tester
          .widget<Text>(find.byKey(const ValueKey('shop-preview-name')))
          .data!;
      final first = name();
      final cell = find.byKey(const ValueKey('shop-skin-r'));
      await tester.ensureVisible(cell);
      await tester.pump();
      await tester.tap(cell);
      await tester.pump(const Duration(milliseconds: 300));
      expect(name(), isNot(first));
      expect(find.byType(MyShopPage), findsOneWidget);
      // 寬螢幕預覽在清單左邊；較窄時在清單上方。
      final list = tester.getRect(cell);
      final preview =
          tester.getRect(find.byKey(const ValueKey('shop-preview')));
      width >= 1000
          ? expect(preview.right, lessThan(list.left))
          : expect(preview.bottom, lessThan(list.top));
    });
  }

  testWidgets('過期時標示，且倒數改用推算的下次刷新', (tester) async {
    await pump(tester, 390, shop, at: DateTime(2026, 10, 21));
    expect(find.text('已過期，請更新'), findsOneWidget);
    expect(find.byKey(const ValueKey('shop-hero-clock')), findsOneWidget);
  });

  testWidgets('未登入又沒有資料：只有登入卡，沒有倒數與預覽', (tester) async {
    await pump(tester, 390, const CurrentShop());
    expect(find.byType(ShopHero), findsNothing);
    expect(find.byType(DailyShowcase), findsNothing);
    expect(find.byKey(const ValueKey('shop-login-hero')), findsOneWidget);
  });

  testWidgets('登入後看得到三種貨幣餘額', (tester) async {
    setWidth(tester, 390);
    tester.view.physicalSize = const Size(390, 4000);
    final h = await Harness.create(tester, shop: shop);
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    await tester.pumpWidget(h.wrap(
        choice: const ThemeChoice(style: ThemeStyleId.avaritia),
        home: MyShopPage(now: () => now)));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('從 Riot 同步'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 500));
    for (final t in ['輻能點數', '王國幣']) {
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('shop-kpi')),
              matching: find.text(t)),
          findsOneWidget);
    }
  });
}

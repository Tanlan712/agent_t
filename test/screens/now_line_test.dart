import 'package:agent_t/models/current_shop.dart';
import 'package:agent_t/screens/my_shop_page.dart';
import 'package:agent_t/theme/app_palette.dart';
import 'package:agent_t/theme/app_theme.dart';
import 'package:agent_t/theme/theme_ids.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../app_harness.dart';
import '../shell/app_shell_test.dart' show setWidth;

/// L 現在線的首頁。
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
        choice: const ThemeChoice(style: ThemeStyleId.nowline),
        home: MyShopPage(now: () => at ?? now)));
    await tester.pump(const Duration(milliseconds: 500));
  }

  for (final width in [360.0, 768.0, 1440.0]) {
    testWidgets('$width：倒數、今日合計與四款造型', (tester) async {
      await pump(tester, width, shop);
      expect(tester.takeException(), isNull);
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('now-line-clock')))
              .data,
          '22:05:09');
      expect(find.text('合計 7,100'), findsOneWidget);
      for (final id in ['o', 'p', 'i', 'r']) {
        expect(find.byKey(ValueKey('now-skin-$id'), skipOffstage: false),
            findsOneWidget);
      }
      final clock =
          tester.getRect(find.byKey(const ValueKey('now-line-clock')));
      final band = tester.getRect(find.byKey(const ValueKey('now-line-band')));
      // 手機：接下來在現在之上；寬螢幕：接下來在現在右邊。
      width >= 1000
          ? expect(clock.left, greaterThan(band.right))
          : expect(clock.bottom, lessThan(band.top));
    });
  }

  testWidgets('過期時標示', (tester) async {
    await pump(tester, 390, shop, at: DateTime(2026, 10, 21));
    expect(find.text('已過期，請更新'), findsOneWidget);
  });

  testWidgets('未登入又沒有資料', (tester) async {
    await pump(tester, 390, const CurrentShop());
    expect(find.text('還沒有同步商店'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('色帶用主題的按鈕底色與字色（對比成對）', (tester) async {
    await pump(tester, 390, shop);
    final band =
        tester.widget<Container>(find.byKey(const ValueKey('now-line-band')));
    expect(band.color, AppPalette.current.buttonFill);
    final title = tester.widget<Text>(find.text('現在・今日商店'));
    expect(title.style!.color, AppPalette.current.onButton);
  });
}

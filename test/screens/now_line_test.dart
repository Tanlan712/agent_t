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
      expect(find.textContaining('合計 7,100'), findsOneWidget);
      for (final id in ['o', 'p', 'i', 'r']) {
        expect(find.byKey(ValueKey('now-skin-$id'), skipOffstage: false),
            findsOneWidget);
      }
      final clock =
          tester.getRect(find.byKey(const ValueKey('now-line-clock')));
      final band = tester.getRect(find.byKey(const ValueKey('now-line-band')));
      // 時間軸在今日商店之上。
      expect(clock.bottom, lessThan(band.top));
    });
  }

  testWidgets('未登入且過期：一顆登入鍵、標示舊資料、沒有空的對戰段落', (tester) async {
    await pump(tester, 1440, shop, at: DateTime(2026, 10, 21));
    expect(find.textContaining('已過期，請更新'), findsOneWidget);
    expect(find.text('上次同步的商店'), findsOneWidget);
    expect(find.byKey(const ValueKey('now-line-login')), findsOneWidget);
    expect(find.byKey(const ValueKey('shop-login-hero')), findsNothing);
    expect(find.text('打過的'), findsNothing);
    // 寬螢幕兩欄。
    final a = tester.getRect(find.byKey(const ValueKey('now-skin-o')));
    final b = tester.getRect(find.byKey(const ValueKey('now-skin-p')));
    expect(a.top, b.top);
    expect(a.width, greaterThan(400));
  });

  testWidgets('未登入又沒有資料', (tester) async {
    await pump(tester, 390, const CurrentShop());
    expect(find.text('還沒有同步商店'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('「現在」標記用主題的按鈕底色與字色（對比成對）', (tester) async {
    await pump(tester, 390, shop);
    final marker =
        tester.widget<Container>(find.byKey(const ValueKey('now-line-marker')));
    expect(marker.color, AppPalette.current.buttonFill);
    expect(tester.widget<Text>(find.text('現在')).style!.color,
        AppPalette.current.onButton);
  });
}

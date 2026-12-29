import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agent_t/theme/app_theme.dart';
import 'package:agent_t/theme/theme_ids.dart';
import 'package:agent_t/widgets/night_market_table.dart';

void main() {
  tearDown(() => buildAppTheme(useGoogleFonts: false));

  const rows = [
    NightRow(uuid: 'cheap', skin: null, price: 500, originalPrice: 625),
    NightRow(uuid: 'deal', skin: null, price: 900, originalPrice: 1800),
  ];

  Future<void> pump(WidgetTester tester, double width,
      {ValueChanged<String>? onOpen}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(
            choice: const ThemeChoice(style: ThemeStyleId.avaritia),
            useGoogleFonts: false),
        home: Scaffold(
            body: NightMarketTable(rows: rows, onOpen: onOpen ?? (_) {}))));
  }

  double top(WidgetTester tester, String id) =>
      tester.getRect(find.byKey(ValueKey('shop-night-$id'))).top;

  testWidgets('預設折扣大的在前；點欄名排序與反向；欄名可點區域 44 高', (tester) async {
    await pump(tester, 800);
    expect(top(tester, 'deal'), lessThan(top(tester, 'cheap')));
    final price = find.byKey(const ValueKey('night-sort-price'));
    expect(tester.getSize(price).height, 44);
    await tester.tap(price);
    await tester.pump();
    expect(top(tester, 'deal'), lessThan(top(tester, 'cheap')));
    await tester.tap(price);
    await tester.pump();
    expect(top(tester, 'cheap'), lessThan(top(tester, 'deal')));
  });

  testWidgets('手機不顯示原價欄；點一列回傳造型', (tester) async {
    String? opened;
    await pump(tester, 360, onOpen: (id) => opened = id);
    expect(find.text('原價'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('shop-night-deal')));
    expect(opened, 'deal');
    expect(tester.takeException(), isNull);
  });
}

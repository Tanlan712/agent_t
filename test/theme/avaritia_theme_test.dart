import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agent_t/shell/app_shell.dart';
import 'package:agent_t/shell/nav/hub_nav.dart';
import 'package:agent_t/shell/nav_hubs.dart';
import 'package:agent_t/shell/nav_items.dart';
import 'package:agent_t/theme/app_palette.dart';
import 'package:agent_t/theme/app_theme.dart';
import 'package:agent_t/theme/theme_ids.dart';
import 'package:agent_t/widgets/hud/hud_card.dart';

import '../app_harness.dart';
import '../shell/app_shell_test.dart' show setWidth;
import 'contrast.dart';

/// K Avaritia：五個主分頁、次分頁、方角細邊框。
void main() {
  tearDown(() => buildAppTheme(useGoogleFonts: false));

  const choice = ThemeChoice(style: ThemeStyleId.avaritia);

  Future<void> pump(WidgetTester tester, double width, String route,
      {bool routes = false}) async {
    setWidth(tester, width);
    final h = await Harness.create(tester);
    await tester.pumpWidget(h.wrap(
        choice: choice,
        home: routes
            ? null
            : AppShell(
                currentRoute: route, title: '標題', child: const Text('內容')),
        useAppRoutes: routes));
    await tester.pumpAndSettle();
  }

  test('除了錢包與設定，每個頁面都屬於剛好一個分頁', () {
    for (final n in navItems) {
      final count = navHubs.where((h) => h.routes.contains(n.route)).length;
      expect(count, {'/wallet', '/settings'}.contains(n.route) ? 0 : 1,
          reason: n.route);
    }
    for (final h in navHubs) {
      expect(hubItems(h, navItems), isNotEmpty, reason: h.id);
    }
  });

  test('千分位', () {
    expect(groupDigits(0), '0');
    expect(groupDigits(975), '975');
    expect(groupDigits(7100), '7,100');
    expect(groupDigits(1234567), '1,234,567');
  });

  test('配色：按鈕深色 #D7263D、淺色 #C8102E，預設深色，按鈕文字對比 ≥ 4.5', () {
    expect(choice.brightness, Brightness.dark);
    for (final mode in [BrightnessMode.dark, BrightnessMode.light]) {
      final p = AppPalette.resolve(
          ThemeChoice(style: ThemeStyleId.avaritia, mode: mode));
      expect(
          p.buttonFill,
          mode == BrightnessMode.dark
              ? const Color(0xFFD7263D)
              : const Color(0xFFC8102E));
      expect(contrast(p.onButton, p.buttonFill), greaterThanOrEqualTo(4.5));
    }
  });

  test('方角只在 K 生效，換回其他風格會恢復圓角', () {
    buildAppTheme(choice: choice, useGoogleFonts: false);
    expect(AppRadius.box(8), BorderRadius.zero);
    buildAppTheme(useGoogleFonts: false);
    expect(AppRadius.box(8), BorderRadius.circular(8));
  });

  for (final style in [
    ThemeStyleId.avaritia,
    ThemeStyleId.dashboard,
    ThemeStyleId.console,
  ]) {
    testWidgets('${style.name}：選取的 FilterChip 字色與底色對比 ≥ 4.5', (tester) async {
      final theme = buildAppTheme(
          choice: ThemeChoice(style: style, mode: BrightnessMode.light),
          useGoogleFonts: false);
      await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Scaffold(
              body: FilterChip(
                  label: const Text('稀有'),
                  selected: true,
                  onSelected: (_) {}))));
      await tester.pumpAndSettle();
      final text = tester
          .renderObject<RenderParagraph>(find.text('稀有'))
          .text
          .style!
          .color!;
      expect(contrast(text, theme.chipTheme.selectedColor!),
          greaterThanOrEqualTo(4.5));
    });
  }

  testWidgets('卡片：方角、細邊、沒有陰影', (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(choice: choice, useGoogleFonts: false),
        home: const Scaffold(body: PanelCard(child: Text('x')))));
    final d = tester
        .widget<AnimatedContainer>(find.descendant(
            of: find.byType(PanelCard),
            matching: find.byType(AnimatedContainer)))
        .decoration! as BoxDecoration;
    expect(d.borderRadius, BorderRadius.zero);
    expect(d.border, isNotNull);
    expect(d.boxShadow, isNull);
  });

  for (final width in [375.0, 768.0, 1440.0]) {
    testWidgets('$width：五個分頁，戰績有兩個次分頁且取代標題', (tester) async {
      await pump(tester, width, '/players');
      for (final h in navHubs) {
        expect(find.byKey(ValueKey('hub-${h.id}')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('nav-/matches')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-/players')), findsOneWidget);
      expect(find.text('標題'), findsNothing);
      expect(find.byType(HubBottomNav),
          width < 600 ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('手機：可到圖鑑的武器、錢包、設定；只有錢包與設定有返回鍵', (tester) async {
    await pump(tester, 375, '/', routes: true);
    expect(find.byKey(const ValueKey('shell-home')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('hub-database')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-/weapons')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('hub-subtabs')), findsOneWidget);
    expect(find.byKey(const ValueKey('shell-home')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('hub-wallet')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('header-title')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('shell-home')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shell-home')), findsNothing);
  });
}

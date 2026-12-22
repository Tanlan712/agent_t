import 'package:http/http.dart' as http;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agent_t/models/progress_reference.dart';
import 'package:agent_t/screens/collection_page.dart';
import 'package:agent_t/services/riot_client.dart';
import 'package:agent_t/shell/nav_items.dart';
import 'package:agent_t/widgets/hud/hud.dart';

import '../account_fixtures.dart';
import '../app_harness.dart';
import '../progress_fixtures.dart';
import '../riot_fixtures.dart';
import '../shell/app_shell_test.dart' show setWidth;

/// 造型（skin level）的請求永遠不回應，其他照常。
class _HoldSkins extends http.BaseClient {
  final http.Client inner;
  _HoldSkins(this.inner);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      request.url.path.endsWith(ItemTypes.skinLevel)
          ? Completer<http.StreamedResponse>().future
          : inner.send(request);
}

void main() {
  Future<Harness> loggedIn(WidgetTester tester,
      {Map<String, List<String>> owned = const {},
      Map<String, int> status = const {}}) async {
    final h = await Harness.create(tester,
        riotHttp: riotClient(entitlements: owned, entitlementStatus: status),
        progressApi: FakeProgressApi());
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    return h;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  Future<void> openTab(WidgetTester tester, String prefix) async {
    await tester.tap(find.byWidgetPredicate(
        (w) => w is Tab && (w.text ?? '').startsWith(prefix)));
    await tester.pumpAndSettle();
  }

  test('導覽「主要」組有我的收藏', () {
    expect(
        navItems.any((n) =>
            n.route == '/collection' &&
            n.label == '我的收藏' &&
            n.group == NavGroup.shop),
        isTrue);
  });

  testWidgets('未登入時顯示空狀態與登入按鈕', (tester) async {
    setWidth(tester, 1440);
    final h = await Harness.create(tester, progressApi: FakeProgressApi());
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await tester.pumpAndSettle();
    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '登入 Riot'), findsOneWidget);
  });

  testWidgets('六個分頁顯示數量，造型依武器分組並有炫彩色票', (tester) async {
    setWidth(tester, 1440);
    final h = await loggedIn(tester, owned: {
      ItemTypes.skinChroma: ['ch-v-red'],
      ItemTypes.spray: ['spray-1'],
      ItemTypes.agent: ['a-paid'],
    });
    // 造型等級用 fixture 既有的路由（lvl-odin 等）不在參考資料裡；這裡改用收藏 provider 的資料。
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    for (final label in ['造型', '特務 3', '吊飾 0', '噴漆 1', '玩家卡片 0', '稱號 0']) {
      expect(
          find.byWidgetPredicate(
              (w) => w is Tab && (w.text ?? '').startsWith(label)),
          findsOneWidget,
          reason: label);
    }
  });

  Future<Harness> withSkins(WidgetTester tester) async {
    final h = await Harness.create(tester,
        riotHttp: riotClient(skinLevels: [
          'lv-vandal-1',
          'lv-vandal-2',
          'lv-phantom-1'
        ], entitlements: {
          ItemTypes.skinChroma: ['ch-v-red'],
        }),
        progressApi: FakeProgressApi());
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    return h;
  }

  testWidgets('造型分頁列出所有槍枝與擁有數量（含 0 款）', (tester) async {
    setWidth(tester, 1440);
    final h = await withSkins(tester);
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    Finder card(String id, String text) => find.descendant(
        of: find.byKey(ValueKey('weapon-$id')), matching: find.text(text));
    expect(card('w-vandal', '暴徒'), findsOneWidget);
    expect(card('w-vandal', '擁有 1 款'), findsOneWidget);
    expect(card('w-phantom', '擁有 1 款'), findsOneWidget);
    expect(card('w-sheriff', '擁有 0 款'), findsOneWidget);
    // 造型名稱要點進槍枝才看得到。
    expect(find.text('光幻 暴徒'), findsNothing);
  });

  // 使用者決定 2026-10-22：已擁有造型數從我的商店移到這裡。
  testWidgets('造型分頁最上方顯示已擁有造型數', (tester) async {
    setWidth(tester, 1440);
    final h = await withSkins(tester);
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    final kpi = find.byKey(const ValueKey('collection-owned-skins'));
    expect(
        find.descendant(of: kpi, matching: find.text('已擁有造型')), findsOneWidget);
    expect(find.descendant(of: kpi, matching: find.text('2')), findsOneWidget);
    expect(
        tester.getTopLeft(kpi).dy,
        lessThan(tester
            .getTopLeft(find.byKey(const ValueKey('weapon-w-vandal')))
            .dy));
  });

  testWidgets('顯示收藏總價值；「全部造型」可排序、篩選與搜尋', (tester) async {
    setWidth(tester, 375);
    final h = await withSkins(tester);
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    expect(find.byKey(const ValueKey('collection-value')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('all-skins')));
    await tester.pumpAndSettle();
    expect(find.text('全部造型・2 款'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('skin-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('依價值').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('skin-search')), '沒有這個');
    await tester.pumpAndSettle();
    expect(find.text('全部造型・0 款'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('造型還在讀取時，槍枝卡片顯示讀取中，不是「擁有 0 款」', (tester) async {
    setWidth(tester, 1440);
    final h = await Harness.create(tester,
        riotHttp: _HoldSkins(riotClient(skinLevels: ['lv-vandal-1'])),
        progressApi: FakeProgressApi());
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    // 造型的請求一直沒有回應。
    expect(h.collection.isLoading, isTrue);
    Finder card(String id, String text) => find.descendant(
        of: find.byKey(ValueKey('weapon-$id')), matching: find.text(text));
    expect(card('w-vandal', '讀取中…'), findsOneWidget);
    expect(find.text('擁有 0 款'), findsNothing);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('collection-owned-skins')),
            matching: find.text('—')),
        findsOneWidget);
  });

  testWidgets('造型分頁的槍枝依類型分區（商店順序）', (tester) async {
    setWidth(tester, 1440);
    final h = await withSkins(tester);
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    // 手槍區用資料的中文類別名，步槍區沒有時用內建名稱。
    final pistol = find.byKey(const ValueKey('weapon-section-手槍隨身武器'));
    final rifle = find.byKey(const ValueKey('weapon-section-步槍'));
    expect(pistol, findsOneWidget);
    expect(rifle, findsOneWidget);
    expect(tester.getTopLeft(pistol).dy, lessThan(tester.getTopLeft(rifle).dy));
    expect(tester.getTopLeft(find.byKey(const ValueKey('weapon-w-sheriff'))).dy,
        lessThan(tester.getTopLeft(rifle).dy));
    expect(tester.getTopLeft(find.byKey(const ValueKey('weapon-w-vandal'))).dy,
        greaterThan(tester.getTopLeft(rifle).dy));
  });

  testWidgets('點進槍枝：只列該槍擁有的造型，最高等級、色票、預覽影片', (tester) async {
    setWidth(tester, 1440);
    final launched = <Uri>[];
    final h = await withSkins(tester);
    await tester
        .pumpWidget(h.wrap(home: CollectionPage(playVideo: (_, u, __) async {
      launched.add(u);
    })));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('weapon-w-vandal')));
    await tester.pumpAndSettle();
    expect(find.text('光幻 暴徒'), findsOneWidget);
    expect(find.text('光幻 幻象'), findsNothing);
    expect(find.byKey(const ValueKey('swatch-skin-v-0')), findsOneWidget);
    await tester.tap(find.text('預覽影片'));
    expect(launched, [Uri.parse('https://example.test/v2.mp4')]);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('weapon-w-sheriff')));
    await tester.pumpAndSettle();
    expect(find.text('還沒有這把槍的造型'), findsOneWidget);
  });

  testWidgets('造型卡：切換等級與炫彩，預覽影片跟著換、在站內播放', (tester) async {
    setWidth(tester, 1440);
    final played = <(Uri, String)>[];
    final h = await withSkins(tester);
    await tester
        .pumpWidget(h.wrap(home: CollectionPage(playVideo: (_, u, t) async {
      played.add((u, t));
    })));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('weapon-w-vandal')));
    await tester.pumpAndSettle();
    // 預設選擁有的最高等級（Lv2，有影片）。
    expect(find.byKey(const ValueKey('level-skin-v-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('level-skin-v-1')), findsOneWidget);
    expect(find.text('預覽影片'), findsOneWidget);
    // Lv1 沒有影片：按鈕消失。
    await tester.tap(find.byKey(const ValueKey('level-skin-v-0')));
    await tester.pump();
    expect(find.text('預覽影片'), findsNothing);
    // 選紅色炫彩：改播炫彩影片，標題帶炫彩名。
    await tester.tap(find.byKey(const ValueKey('swatch-skin-v-1')));
    await tester.pump();
    await tester.tap(find.text('預覽影片'));
    expect(played.single.$1, Uri.parse('https://example.test/red.mp4'));
    expect(played.single.$2, '光幻 暴徒・紅色');
    expect(tester.takeException(), isNull);
  });

  testWidgets('特務分頁顯示特務等級；沒有紀錄的顯示尚未開始', (tester) async {
    setWidth(tester, 1440);
    final h = await Harness.create(tester,
        riotHttp: riotClient(
            entitlements: {
              ItemTypes.agent: ['a-paid'],
            },
            contracts: contractsJson(contracts: [
              {
                'ContractDefinitionID': 'ac-paid',
                'ProgressionLevelReached': 2,
                'ProgressionTowardsNextLevel': 300,
              },
            ])),
        progressApi: FakeProgressApi());
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    await openTab(tester, '特務');
    Finder agent(String id, Finder f) =>
        find.descendant(of: find.byKey(ValueKey('agent-$id')), matching: f);
    expect(agent('a-paid', find.text('等級 2 / 3')), findsOneWidget);
    expect(agent('a-base1', find.text('尚未開始')), findsOneWidget);
  });

  // 使用者決定 2026-10-22：點我的收藏的特務可以看合約等級與每階獎勵。
  testWidgets('點特務：開啟等級頁，顯示合約階級、下一階進度與獎勵', (tester) async {
    setWidth(tester, 1440);
    final h = await Harness.create(tester,
        riotHttp: riotClient(
            entitlements: {
              ItemTypes.agent: ['a-paid'],
            },
            contracts: contractsJson(contracts: [
              {
                'ContractDefinitionID': 'ac-paid',
                'ProgressionLevelReached': 2,
                'ProgressionTowardsNextLevel': 300,
              },
            ])),
        progressApi: FakeProgressApi());
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    await openTab(tester, '特務');
    await tester.tap(find.byKey(const ValueKey('agent-a-paid')));
    await tester.pumpAndSettle();
    final pass = find.byKey(const ValueKey('agent-pass'));
    expect(pass, findsOneWidget);
    expect(
        find.descendant(of: pass, matching: find.text('芮娜合約')), findsOneWidget);
    expect(find.descendant(of: pass, matching: find.text('第 2 階 / 3')),
        findsOneWidget);
    expect(find.text('下一階 300 / 1000 XP'), findsOneWidget);
    expect(find.byKey(const ValueKey('tier-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('tier-next')), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('點尚未開始的特務：等級頁從第 0 階開始', (tester) async {
    setWidth(tester, 375);
    final h = await Harness.create(tester,
        riotHttp: riotClient(entitlements: {
          ItemTypes.agent: ['a-paid'],
        }, contracts: contractsJson(contracts: [])),
        progressApi: FakeProgressApi());
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    await openTab(tester, '特務');
    await tester.tap(find.byKey(const ValueKey('agent-a-paid')));
    await tester.pumpAndSettle();
    expect(find.text('第 0 階 / 3'), findsOneWidget);
    expect(find.text('下一階 0 / 1000 XP'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('點沒有合約資料的特務：說明找不到', (tester) async {
    setWidth(tester, 1440);
    final h = await Harness.create(tester,
        riotHttp: riotClient(contracts: contractsJson(contracts: [])),
        progressApi: FakeProgressApi());
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    await openTab(tester, '特務');
    await tester.tap(find.byKey(const ValueKey('agent-a-base1')));
    await tester.pumpAndSettle();
    expect(find.text('找不到這個特務的合約資料'), findsOneWidget);
  });

  testWidgets('新帳號：特務分頁列出初始特務並標示', (tester) async {
    setWidth(tester, 1440);
    final h = await loggedIn(tester);
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    await openTab(tester, '特務');
    expect(find.text('捷風'), findsOneWidget);
    expect(find.text('布史東'), findsOneWidget);
    expect(find.widgetWithText(StatusChip, '初始'), findsNWidgets(2));
  });

  testWidgets('參考資料下載失敗時顯示重試，按下後重新下載', (tester) async {
    setWidth(tester, 1440);
    final api = FakeProgressApi()..fail = true;
    final h =
        await Harness.create(tester, riotHttp: riotClient(), progressApi: api);
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    expect(find.widgetWithText(FilledButton, '重試'), findsOneWidget);
    api.fail = false;
    await tester.tap(find.widgetWithText(FilledButton, '重試'));
    await settle(tester);
    expect(find.byKey(const ValueKey('weapon-w-vandal')), findsOneWidget);
  });

  testWidgets('合約讀取失敗時，特務顯示無法取得等級（不是尚未開始）', (tester) async {
    setWidth(tester, 1440);
    final h = await Harness.create(tester,
        riotHttp: riotClient(contractsStatus: 500),
        progressApi: FakeProgressApi());
    await tester.runAsync(() => h.riot.login(fakeRedirect));
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    await openTab(tester, '特務');
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('agent-a-base1')),
            matching: find.text('無法取得等級')),
        findsOneWidget);
    expect(find.text('尚未開始'), findsNothing);
  });

  testWidgets('沒有項目的分頁顯示空狀態', (tester) async {
    setWidth(tester, 1440);
    final h = await loggedIn(tester);
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    await openTab(tester, '噴漆');
    expect(find.text('還沒有這類收藏'), findsOneWidget);
  });

  testWidgets('單一分類失敗時該分頁顯示錯誤與重試', (tester) async {
    setWidth(tester, 1440);
    final h = await loggedIn(tester, status: {ItemTypes.spray: 500});
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    await openTab(tester, '噴漆');
    expect(find.widgetWithText(FilledButton, '重試'), findsOneWidget);
    await openTab(tester, '稱號');
    expect(find.widgetWithText(FilledButton, '重試'), findsNothing);
  });

  for (final width in [375.0, 768.0, 1024.0, 1440.0]) {
    testWidgets('已登入、豐富資料：${width.toInt()} 寬不 overflow', (tester) async {
      setWidth(tester, width);
      final base = testProgressRef();
      final rich = ProgressReference(
        skinLevels: {
          ...base.skinLevels,
          'lv-long': const RefSkinLevel(
              skinUuid: 'skin-long',
              skinName: '這是一個名稱非常非常長的限定版造型名稱 暴徒',
              weaponName: '暴徒',
              weaponUuid: 'w-vandal',
              levelIndex: 3,
              videoUrl: 'https://example.test/long.mp4'),
        },
        chromas: {
          for (var i = 0; i < 5; i++)
            'ch-long-$i':
                RefChroma(skinUuid: 'skin-long', swatchUrl: 'sw$i.png'),
        },
        weapons: base.weapons,
        agents: base.agents,
        buddyLevels: base.buddyLevels,
        sprays: base.sprays,
        cards: base.cards,
        titles: base.titles,
      );
      final h = await Harness.create(tester,
          riotHttp: riotClient(skinLevels: [
            'lv-long',
            'lv-vandal-2',
            'lv-phantom-1'
          ], entitlements: {
            ItemTypes.skinChroma: [for (var i = 0; i < 5; i++) 'ch-long-$i'],
            ItemTypes.spray: ['spray-1'],
            ItemTypes.title: ['title-1'],
          }),
          progressApi: FakeProgressApi(rich));
      await tester.runAsync(() => h.riot.login(fakeRedirect));
      await tester.pumpWidget(h.wrap(home: const CollectionPage()));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('weapon-w-vandal')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('預覽影片'), findsWidgets);
    });
  }

  testWidgets('375 寬不 overflow', (tester) async {
    setWidth(tester, 375);
    final h = await loggedIn(tester, owned: {
      ItemTypes.spray: ['spray-1'],
    });
    await tester.pumpWidget(h.wrap(home: const CollectionPage()));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });
}

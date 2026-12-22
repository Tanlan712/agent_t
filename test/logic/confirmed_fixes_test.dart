import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agent_t/logic/match_highlights.dart';
import 'package:agent_t/logic/match_mapper.dart';
import 'package:agent_t/logic/match_overview.dart';
import 'package:agent_t/logic/match_stats.dart';
import 'package:agent_t/logic/progress_logic.dart';
import 'package:agent_t/logic/shop_history.dart';
import 'package:agent_t/logic/today_summary.dart';
import 'package:agent_t/models/current_shop.dart';
import 'package:agent_t/models/encounter.dart';
import 'package:agent_t/services/home_widget.dart';
import 'package:agent_t/storage/encounter_storage.dart';
import 'package:agent_t/storage/prefs_json.dart';

import '../match_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('超凡以上的 RR 是累積值，直接相減', () {
    Map<String, dynamic> m(String id, int t0, int t1, int r0, int r1) => {
          'MatchID': id,
          'QueueID': 'competitive',
          'TierBeforeUpdate': t0,
          'TierAfterUpdate': t1,
          'RankedRatingBeforeUpdate': r0,
          'RankedRatingAfterUpdate': r1,
        };
    expect(
        rrByMatch({
          'Matches': [
            m('imm', 24, 25, 90, 110),
            m('down', 25, 24, 105, 85),
            m('asc', 23, 24, 90, 10),
          ]
        }),
        {'imm': 20, 'down': -20, 'asc': 20});
  });

  for (final (queue, mode) in [
    ('deathmatch', ''),
    ('hurm', ''),
    ('', '/Game/GameModes/Deathmatch/DeathmatchGameMode.DeathmatchGameMode_C'),
  ]) {
    test('沒有回合的模式（$queue$mode）不算 Ace、ACS、ADR，K/D 與勝負照算', () {
      final json = matchDetailsJson();
      final info = json['matchInfo'] as Map<String, dynamic>;
      info['queueID'] = queue;
      info['gameMode'] = mode;
      json['roundResults'] = [
        {
          'roundNum': 0,
          'winningTeam': 'Blue',
          'playerStats': [
            {
              'subject': myPuuid,
              'kills': [
                for (var i = 1; i <= 5; i++)
                  {'killer': myPuuid, 'victim': 'r$i', 'roundTime': i},
              ],
            },
          ],
        },
      ];
      final d = mapMatchDetail(json, myPuuid);
      expect(d.summary.roundBased, isFalse);
      expect(d.summary.withRr(1).roundBased, isFalse);
      expect(matchHighlights(d, myPuuid).isEmpty, isTrue);
      final o = summarizeHistory([d]);
      expect(o.acs, isNull);
      expect(o.adr, isNull);
      expect(o.wins, 1);
      expect(o.kd, isNotNull);
      expect(acsSeries([d.summary]), isEmpty);
      expect(statsBy([d.summary], (s) => s.queueId).single.avgAcs, 0);
      expect(todaySummary([d.summary], d.summary.startTime)!.avgAcs, 0);
    });
  }

  test('商店歷史讀回後以本地日曆日計算', () {
    final local = DateTime(2026, 10, 20, 0, 30);
    final day = ShopDay.fromJson({
      'e': local.add(const Duration(days: 1)).toUtc().toIso8601String(),
      's': ['a'],
    });
    expect(day.startsAt.isUtc, isFalse);
    expect(daysAgoLabel(local.toUtc(), DateTime(2026, 10, 20, 23)), '今天');
    expect(daysAgoLabel(local.toUtc(), DateTime(2026, 10, 21, 1)), '昨天');
  });

  test('中間缺好幾天時，不把累積的經驗當成一天拿的', () {
    expect(
        dailyXpGains(
            {'2026-10-01': 100, '2026-10-05': 9000, '2026-10-06': 9500}),
        [('2026-10-06', 500)]);
  });

  test('同場紀錄跨帳號有總量上限，丟掉最久沒遇到的', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    Encounter e(int t) => Encounter(
        matchId: 'm$t',
        startTime: DateTime.fromMillisecondsSinceEpoch(t),
        mapId: '',
        queueId: '',
        ally: true,
        won: true);
    const n = EncounterStorage.maxRecords;
    final book = {
      'a': {
        for (var i = 0; i < n; i++) 'p$i': [e(1000 + i)]
      },
      'b': {
        'new': [e(999999), e(1)]
      },
    };
    await EncounterStorage(prefs).save(book);
    final loaded = EncounterStorage(prefs).load();
    expect(loaded.values.expand((m) => m.values).expand((l) => l).length, n);
    expect(loaded['b'], contains('new'));
    expect(loaded['a'], isNot(contains('p0')));
    expect(loaded['a'], isNot(contains('p1')));
  });

  test('寫入失敗不丟例外；還原備份後不再寫回', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    expect(await writePrefsJson(_FullPrefs(), 'k', 1), isFalse);
    await writePrefsJson(prefs, 'k', 1);
    freezePrefsWrites(prefs);
    expect(await writePrefsJson(prefs, 'k', 2), isFalse);
    expect(prefs.getString('k'), '1');
  });

  test('換到沒有商店的帳號時，小工具收到空內容', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final sent = <Object?>[];
    const channel = MethodChannel('agent_t/home_widget');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await HomeWidgetSync().push(const CurrentShop(), (_) => null);
    expect(sent, ['{"lines":[]}']);
    debugDefaultTargetPlatformOverride = null;
  });

  test('Android 不備份任何資料、ssid cookie 有期限、SW 快取失敗不丟回應、只有 master 發布', () {
    String read(String p) => File(p).readAsStringSync();
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('@xml/data_extraction_rules'));
    expect(
        read('android/app/src/main/kotlin/io/github/tanlan712/agent_t/'
            'MainActivity.kt'),
        contains('Max-Age=2592000'));
    final sw = read('web/share_login_sw.js');
    expect('cache.put(key'.allMatches(sw).length, 1);
    expect(sw, isNot(contains('await cache.put(request')));
    final yml = read('.github/workflows/mobile.yml');
    expect(yml, contains("github.ref == 'refs/heads/master'"));
    expect(yml, contains(r'-lt "$CURRENT"'));
    expect(
        yml,
        contains(
            r"cancel-in-progress: ${{ github.event_name == 'pull_request' }}"));
  });
}

class _FullPrefs extends Fake implements SharedPreferences {
  @override
  Future<bool> setString(String key, String value) =>
      throw Exception('QuotaExceededError');
}

import 'package:agent_t/models/match_models.dart';
import 'package:agent_t/theme/app_theme.dart';
import 'package:agent_t/theme/theme_ids.dart';
import 'package:agent_t/widgets/now_line/match_lines.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// L 現在線的回合線。
void main() {
  tearDown(() => buildAppTheme(useGoogleFonts: false));

  MatchDetail detail(String queue) => MatchDetail(
        summary: MatchSummary(
            matchId: 'm',
            startTime: DateTime(2026, 10, 19),
            queueId: queue,
            mapId: '',
            durationMs: 0,
            isRanked: true,
            myTeamId: 'Blue',
            myScore: 13,
            enemyScore: 1,
            myAgentId: '',
            kills: 0,
            deaths: 0,
            assists: 0),
        teams: const {},
        rounds: [
          for (var i = 0; i < 14; i++)
            RoundInfo(number: i, winningTeam: i == 1 ? 'Red' : 'Blue'),
        ],
      );

  for (final (queue, swaps) in [('competitive', 1), ('swiftplay', 0)]) {
    testWidgets('$queue：一回合一列、累計比分，換邊 $swaps 次', (tester) async {
      await tester.pumpWidget(MaterialApp(
          theme: buildAppTheme(
              choice: const ThemeChoice(style: ThemeStyleId.nowline),
              useGoogleFonts: false),
          home: Scaffold(
              body: ListView(children: [RoundLine(detail: detail(queue))]))));
      expect(find.byKey(const ValueKey('round-line-0')), findsOneWidget);
      expect(find.text('1 : 1'), findsOneWidget);
      expect(find.text('✕ 丟掉'), findsOneWidget);
      expect(find.text('換邊'), findsNWidgets(swaps));
      expect(tester.takeException(), isNull);
    });
  }
}

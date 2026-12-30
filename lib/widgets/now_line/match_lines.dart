import 'package:flutter/material.dart';

import '../../logic/match_mapper.dart' show queueName;
import '../../models/match_models.dart';
import '../../providers/match_history_provider.dart';
import '../../providers/match_reference_provider.dart';
import '../../screens/match_history_page.dart'
    show formatMatchTime, formatRr, resultColor, resultLabel;
import '../../theme/app_fonts.dart';
import '../../theme/app_palette.dart';

String _resultText(bool? won) =>
    '${won == null ? '＝' : (won ? '✓' : '✕')} ${resultLabel(won)}';

/// L 現在線的一場對戰：左邊文字，右邊以中線分開的 RR 條（左扣分、右加分）。
class RrLineRow extends StatelessWidget {
  final MatchEntry entry;
  final MatchReferenceProvider ref;

  /// 玩家頁（別人的紀錄）打開詳情時要帶整份資料。
  final bool otherPlayer;

  const RrLineRow(
      {super.key,
      required this.entry,
      required this.ref,
      this.otherPlayer = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = entry.detail;
    final s = d?.summary;
    final rr = s?.rrChange;
    final color = resultColor(s?.won);
    final width = rr == null ? 0.0 : (rr.abs() * 3.0).clamp(2.0, 64.0);
    final bar = Container(
        width: width,
        height: 16,
        // 條的顏色跟著 RR 加減（勝場也可能扣分）。
        color: resultColor(rr == null ? null : rr > 0));
    final title = s == null
        ? (entry.failed ? '讀取失敗' : '讀取中…')
        : '${ref.map(s.mapId).name}　${s.myScore} : ${s.enemyScore}';
    final sub = [
      formatMatchTime(entry.ref.startTime),
      if (s != null) queueName(s.queueId),
    ].join('　');
    return InkWell(
      key: ValueKey('rr-line-${entry.ref.matchId}'),
      onTap: d == null
          ? null
          : () => Navigator.pushNamed(context, '/matches/detail',
              arguments: otherPlayer ? d : entry.ref.matchId),
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration:
            BoxDecoration(border: Border(bottom: BorderSide(color: p.outline))),
        child: Row(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: TextStyle(color: p.text)),
                  Text(sub, style: TextStyle(color: p.muted, fontSize: 12)),
                  if (s != null)
                    Text(
                        '${_resultText(s.won)}${rr == null ? '' : '　${formatRr(rr)} RR'}　'
                        '${s.kills}/${s.deaths}/${s.assists}',
                        style: TextStyle(color: color, fontSize: 12)),
                ],
              ),
            ),
          ),
          SizedBox(
              width: 68,
              child: Align(
                  alignment: Alignment.centerRight,
                  child: rr != null && rr < 0 ? bar : null)),
          Container(width: 1, height: 60, color: p.muted),
          SizedBox(
              width: 68,
              child: Align(
                  alignment: Alignment.centerLeft,
                  child: rr != null && rr > 0 ? bar : null)),
        ]),
      ),
    );
  }
}

/// 單場的回合線：一回合一列，拿下的畫在左邊、丟掉的畫在右邊，中間是累計比分。
class RoundLine extends StatelessWidget {
  final MatchDetail detail;

  const RoundLine({super.key, required this.detail});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = detail.summary;
    // 12 回合換邊只適用一般與競技（超速衝點等模式回合數不同）。
    final swaps = s.queueId == 'competitive' || s.queueId == 'unrated';
    var mine = 0, theirs = 0;
    final rows = <Widget>[];
    for (final (i, r) in detail.rounds.indexed) {
      final won = r.winningTeam == s.myTeamId;
      won ? mine++ : theirs++;
      final color = won ? p.win : p.loss;
      final label = Text(won ? '✓ 拿下' : '✕ 丟掉',
          style: TextStyle(fontSize: 12, color: p.text));
      final bar = Container(width: 56, height: 12, color: color);
      rows.add(SizedBox(
        key: ValueKey('round-line-$i'),
        height: 28,
        child: Row(children: [
          Expanded(
              child: won
                  ? Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      label,
                      const SizedBox(width: 8),
                      bar,
                    ])
                  : const SizedBox()),
          SizedBox(
              width: 72,
              child: Text('$mine : $theirs',
                  textAlign: TextAlign.center,
                  style: AppFonts.numerals(
                      TextStyle(fontSize: 14, color: p.muted)))),
          Expanded(
              child: won
                  ? const SizedBox()
                  : Row(children: [bar, const SizedBox(width: 8), label])),
        ]),
      ));
      if (swaps && i == 11 && detail.rounds.length > 12) {
        rows.add(Container(
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
              border:
                  Border.symmetric(horizontal: BorderSide(color: p.outline))),
          child: Text('換邊',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: p.muted)),
        ));
      }
    }
    return Column(
        key: const ValueKey('round-line'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows);
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic/combat_stats.dart';
import '../logic/match_highlights.dart';
import '../logic/match_mapper.dart';
import '../logic/match_overview.dart';
import '../logic/match_stats.dart';
import '../logic/today_summary.dart';
import '../models/match_models.dart';
import '../providers/match_history_provider.dart';
import '../providers/match_reference_provider.dart';
import '../providers/riot_provider.dart';
import '../shell/app_shell.dart';
import '../theme/app_fonts.dart';
import '../theme/app_palette.dart';
import '../theme/app_style.dart';
import '../theme/app_theme.dart';
import '../widgets/hud/hud.dart';
import '../widgets/line_chart.dart';
import '../widgets/match_extras.dart';
import '../widgets/now_line/match_lines.dart';
import '../widgets/today_summary_card.dart';
import '../widgets/skin_tile.dart' show SkinIcon;

String _two(int n) => n.toString().padLeft(2, '0');

String formatMatchTime(DateTime t) =>
    '${t.month}/${t.day} ${_two(t.hour)}:${_two(t.minute)}';

String formatRr(int rr) => rr > 0 ? '+$rr' : '$rr';

/// 近幾場 RR 合計的方向：正數上升、負數下降、0 或沒有資料為 null。
bool? rrUp(List<int> rr) {
  final sum = rr.fold<int>(0, (a, b) => a + b);
  return sum == 0 ? null : sum > 0;
}

String resultLabel(bool? won) => won == null ? '平' : (won ? '勝' : '敗');

Color resultColor(bool? won) =>
    won == null ? AppColors.muted : (won ? AppColors.owned : AppColors.error);

/// 自己的對戰紀錄列表；登入 Riot 後才有資料。
class MatchHistoryPage extends StatefulWidget {
  final DateTime Function() now;

  const MatchHistoryPage({super.key, this.now = DateTime.now});

  @override
  State<MatchHistoryPage> createState() => _MatchHistoryPageState();
}

class _MatchHistoryPageState extends State<MatchHistoryPage> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final riot = context.watch<RiotProvider>();
    final history = context.read<MatchHistoryProvider>();
    final puuid = riot.isLoggedIn ? riot.session?.puuid : null;
    // 第一次進入或換帳號時重新載入；舊帳號的資料不能留在畫面上。
    if (puuid != null && history.loadedFor != puuid && !history.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) history.loadFirstPage();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final riot = context.watch<RiotProvider>();
    final history = context.watch<MatchHistoryProvider>();

    final Widget body;
    if (!riot.isLoggedIn) {
      // 放在 ListView 裡：高度不受限，空狀態卡依內容高度、不撐滿整頁。
      body = ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        children: [
          PanelCard(
            padding: const EdgeInsets.all(32),
            child: EmptyState(
              icon: Icons.history,
              title: '登入 Riot 以查看對戰紀錄',
              actionLabel: '登入 Riot',
              onAction: () => Navigator.pushNamed(context, '/riot-login'),
            ),
          ),
        ],
      );
    } else {
      // 換帳號時 key 不同，篩選與分頁狀態跟著重設（另一個帳號可能沒玩過選的特務或地圖）。
      body = MatchHistoryBody(
        key: ValueKey('history-body-${riot.session?.puuid}'),
        history: history,
        playerName: riot.session?.displayName ?? '',
        now: widget.now,
        padding: const EdgeInsets.symmetric(vertical: 16),
      );
    }

    return AppShell(currentRoute: '/matches', title: '對戰紀錄', child: body);
  }
}

/// 對戰紀錄的內容：頁首 KPI、篩選、走勢、列表或統計。
/// 自己的對戰紀錄頁與其他玩家的玩家頁共用；[otherPlayer] 時數據都是那位玩家的。
class MatchHistoryBody extends StatefulWidget {
  final MatchHistoryProvider history;
  final bool otherPlayer;

  /// 今日小結分享圖用的名稱（只有自己的頁面會顯示今日小結）。
  final String playerName;
  final DateTime Function() now;
  final EdgeInsets padding;

  const MatchHistoryBody({
    super.key,
    required this.history,
    this.otherPlayer = false,
    this.playerName = '',
    this.now = DateTime.now,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  State<MatchHistoryBody> createState() => _MatchHistoryBodyState();
}

class _MatchHistoryBodyState extends State<MatchHistoryBody> {
  MatchFilter _filter = const MatchFilter();

  /// false：對戰列表與走勢圖；true：模式／特務／地圖統計。
  bool _stats = false;

  @override
  Widget build(BuildContext context) {
    final history = widget.history;
    final ref = context.watch<MatchReferenceProvider>();
    if (history.entries.isEmpty && history.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    // 篩選只作用在已有詳細資料的場次；沒有篩選時列出全部（含讀取失敗的）。
    final summaries = [
      for (final e in history.entries)
        if (e.detail case final d?) d.summary,
    ];
    final filtered = summaries.where(_filter.accepts).toList();
    final shown = _filter.isEmpty
        ? history.entries
        : [
            for (final e in history.entries)
              if (e.detail case final d? when _filter.accepts(d.summary)) e,
          ];
    // L 現在線：先回答「RR 是升是降」，列表沿時間往下；KPI、今日小結、走勢放在列表後面。
    final line = context.appStyle.nav == NavLayout.nowLine;
    final rr = history.recentRr;
    final rrSum = rr.fold<int>(0, (a, b) => a + b);
    final overview = <Widget>[
      _HistoryKpi(history: history, ref: ref, now: widget.now),
      if (!widget.otherPlayer)
        if (todaySummary(summaries, widget.now(), hasMore: history.hasMore)
            case final today?) ...[
          const SizedBox(height: 16),
          TodaySummaryCard(
            summary: today,
            ref: ref,
            playerName: widget.playerName,
            rank: history.rank,
            now: widget.now(),
          ),
        ],
    ];
    return ListView(
      padding: widget.padding,
      children: [
        if (line)
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Text(rr.isEmpty ? '—' : formatRr(rrSum),
                  key: const ValueKey('line-rr-sum'),
                  style: AppFonts.numerals(TextStyle(
                      fontSize: 56,
                      height: 1.1,
                      color:
                          rrSum == 0 ? AppColors.text : resultColor(rrSum > 0),
                      fontWeight: FontWeight.w500))),
            ),
            Text(rr.isEmpty ? '近期 RR' : '近 ${rr.length} 場 RR',
                style: TextStyle(color: AppColors.muted)),
          ])
        else
          ...overview,
        if (history.error case final e?)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(e, style: TextStyle(color: AppColors.error)),
                // 第一頁失敗時頁面不會自動重試，給使用者手動重試的入口。
                if (history.entries.isEmpty && !history.isLoading)
                  OutlinedButton(
                    onPressed: history.loadFirstPage,
                    child: const Text('重試'),
                  ),
              ],
            ),
          ),
        if (history.failedCount > 0 && !history.isLoading)
          Padding(
            key: const ValueKey('history-failed'),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${history.failedCount} 場讀取失敗（Riot 可能暫時限制查詢）',
                    style: TextStyle(color: AppColors.error)),
                OutlinedButton(
                  onPressed: history.retryFailed,
                  child: const Text('重試'),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        _HistoryControls(
          filter: _filter,
          stats: _stats,
          summaries: summaries,
          ref: ref,
          onFilter: (f) => setState(() => _filter = f),
          onStats: (v) => setState(() => _stats = v),
        ),
        const SizedBox(height: 16),
        if (_stats)
          _StatsView(
              games: filtered,
              details: [
                for (final e in history.entries)
                  if (e.detail case final d? when _filter.accepts(d.summary)) d,
              ],
              mapId: _filter.mapId,
              ref: ref)
        else ...[
          if (!line) ...[
            _Charts(games: filtered),
            const SizedBox(height: 16),
          ],
          if (shown.isEmpty && !history.isLoading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                  child: Text('沒有符合的場次',
                      style: TextStyle(color: AppColors.muted))),
            ),
          // 列表：依日期分組，每場一張卡片（地圖背景＋左側勝負色條）。
          if (line)
            for (final e in shown)
              RrLineRow(entry: e, ref: ref, otherPlayer: widget.otherPlayer)
          else
            for (final (i, g) in groupByDay<MatchEntry>(
                    shown, (e) => e.ref.startTime, (e) => e.detail?.summary)
                .indexed) ...[
              _DayHeader(group: g, index: i),
              if (context.appStyle.id.isAvaritia)
                _DayTable(
                    entries: g.items, ref: ref, otherPlayer: widget.otherPlayer)
              else
                for (final e in g.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    // 至少 76 高；字放大時可以長高。
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 76),
                        child: MatchCard(
                            entry: e,
                            ref: ref,
                            otherPlayer: widget.otherPlayer)),
                  ),
            ],
        ],
        if (history.hasMore)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Center(
              child: OutlinedButton(
                onPressed: history.isLoading ? null : history.loadMore,
                child: history.isLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('載入更多'),
              ),
            ),
          ),
        if (line) ...[
          const SizedBox(height: 24),
          ...overview,
          const SizedBox(height: 16),
          if (!_stats) _Charts(games: filtered),
        ],
        const SizedBox(height: 24),
        Center(
          child: Text('請勿公開或分享他人資訊',
              style: TextStyle(color: AppColors.muted, fontSize: 12)),
        ),
      ],
    );
  }
}

/// 頁首：牌位、KPI（只用已載入的資料計算）、近期戰績與常用特務。
class _HistoryKpi extends StatelessWidget {
  final MatchHistoryProvider history;
  final MatchReferenceProvider ref;
  final DateTime Function() now;

  const _HistoryKpi(
      {required this.history, required this.ref, required this.now});

  /// 牌位卡多列：歷史最高、本幕戰績、競技總場數、等級（自己與玩家頁都顯示）。
  List<(String, String, String?)> _profile(List<MatchDetail> details) {
    final mmr = history.mmr;
    final seasons = ref.reference?.seasons ?? const <String, SeasonRef>{};
    final peak = mmr == null ? null : peakRank(mmr, seasons);
    final act = mmr == null
        ? null
        : seasonRecord(
            mmr, currentActId(seasons, now()) ?? latestSeasonId(mmr));
    final career = mmr == null ? 0 : competitiveGames(mmr);
    final level = details
        .map(focusLine)
        .map((l) => l?.accountLevel ?? 0)
        .where((v) => v > 0)
        .firstOrNull;
    return [
      if (peak != null)
        (
          '歷史最高',
          '${ref.tier(peak.tier).name}・${seasonLabel(seasons, peak.seasonId)}',
          ref.tier(peak.tier).iconUrl,
        ),
      if (act != null)
        (
          '本幕競技',
          '${act.wins} 勝 ${act.games - act.wins} 敗・${(act.winRate * 100).round()}%',
          null,
        ),
      if (career > 0) ('競技總場數', '$career', null),
      if (level != null) ('等級', '$level', null),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final details = [
      for (final e in history.entries)
        if (e.detail case final d?) d,
    ];
    final o = summarizeHistory(details);
    final rr = history.recentRr;
    final rrSum = rr.fold<int>(0, (a, b) => a + b);
    return BentoGrid(key: const ValueKey('history-kpi'), children: [
      BentoTile(
          span: 4,
          medium: 6,
          child: _RankHeader(
              key: const ValueKey('history-rank'),
              rank: history.rank,
              loading: history.rankLoading,
              failed: history.rankFailed,
              recentRr: rr,
              facts: _profile(details),
              ref: ref)),
      // KPI 小卡：手機整列寬時一列 3 張（數值都很短），6 張只佔 2 列；較寬時維持原本大小。
      BentoTile(
          span: 8,
          medium: 6,
          child: LayoutBuilder(
              builder: (context, c) => KpiStrip(
                      minTileWidth:
                          c.maxWidth < 520 ? 104 : KpiStrip.defaultMinTileWidth,
                      tiles: [
                        KpiTile(
                          key: const ValueKey('kpi-rr'),
                          accent: context.appStyle.id.isAvaritia,
                          label: rr.isEmpty ? '近期 RR' : '近 ${rr.length} 場 RR',
                          value: rr.isEmpty ? '—' : formatRr(rrSum),
                          up: rrUp(rr),
                        ),
                        KpiTile(
                          label: '勝率（${o.wins + o.losses} 場）',
                          value: o.winRate == null
                              ? '—'
                              : '${(o.winRate! * 100).round()}%',
                        ),
                        KpiTile(
                          label: '平均 ACS',
                          value: details.isEmpty
                              ? '—'
                              : '${(details.fold<int>(0, (a, d) => a + d.summary.acs) / details.length).round()}',
                        ),
                        KpiTile(
                          key: const ValueKey('kpi-kd'),
                          label: '平均 K/D',
                          value: o.kd?.toStringAsFixed(2) ?? '—',
                        ),
                        KpiTile(
                          key: const ValueKey('kpi-adr'),
                          label: '平均 ADR',
                          value: o.adr == null ? '—' : '${o.adr!.round()}',
                        ),
                        KpiTile(
                          key: const ValueKey('kpi-hs'),
                          label: '爆頭率',
                          value: o.headshot == null
                              ? '—'
                              : '${o.headshot!.round()}%',
                        ),
                      ]))),
      if (details.isNotEmpty)
        BentoTile(span: 12, child: _RecentForm(overview: o, ref: ref)),
    ]);
  }
}

/// 最近 10 場的勝負方塊與最常用的 3 位特務。
class _RecentForm extends StatelessWidget {
  final HistoryOverview overview;
  final MatchReferenceProvider ref;

  const _RecentForm({required this.overview, required this.ref});

  @override
  Widget build(BuildContext context) {
    final label = TextStyle(color: AppColors.muted, fontSize: 12);
    final form = Column(
      key: const ValueKey('history-form'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('近期戰績', style: label),
        const SizedBox(height: 8),
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (final d in overview.form)
            Tooltip(
              key: ValueKey('form-${d.summary.matchId}'),
              triggerMode: TooltipTriggerMode.tap,
              message: '${ref.map(d.summary.mapId).name}  '
                  '${d.summary.myScore} : ${d.summary.enemyScore}',
              child: Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: resultColor(d.summary.won).withOpacity(0.2),
                  border: Border.all(color: resultColor(d.summary.won)),
                  borderRadius: AppRadius.box(4),
                ),
                child: Text(resultLabel(d.summary.won),
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color.lerp(
                            resultColor(d.summary.won), AppColors.text, 0.3))),
              ),
            ),
        ]),
      ],
    );
    final agents = Column(
      key: const ValueKey('history-top-agents'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('常用特務', style: label),
        const SizedBox(height: 8),
        Wrap(spacing: 16, runSpacing: 8, children: [
          for (final a in overview.topAgents)
            Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                  width: 28,
                  height: 28,
                  child: SkinIcon(url: ref.agent(a.key).iconUrl)),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(ref.agent(a.key).name,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600)),
                  Text(
                      '${a.games} 場 · 勝率 ${a.winRate == null ? '—' : '${(a.winRate! * 100).round()}%'}',
                      style: AppText.tabular(label)),
                ],
              ),
            ]),
        ]),
      ],
    );
    String pct(double? v) => v == null ? '—' : '${(v * 100).round()}%';
    final modes = Column(
      key: const ValueKey('history-modes'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('各模式', style: label),
        const SizedBox(height: 8),
        for (final m in overview.modes.take(4))
          Padding(
            key: ValueKey('mode-${m.key}'),
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(children: [
              SizedBox(
                  width: 72,
                  child: Text(queueName(m.key),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600))),
              Expanded(
                child: Text(
                    '${m.games} 場 · 勝率 ${pct(m.winRate)} · ACS ${m.avgAcs.round()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.tabular(label)),
              ),
            ]),
          ),
      ],
    );
    return PanelCard(
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth < 760
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                form,
                const SizedBox(height: 16),
                agents,
                const SizedBox(height: 16),
                modes,
              ])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: form),
                const SizedBox(width: 24),
                Expanded(child: agents),
                const SizedBox(width: 24),
                Expanded(child: modes),
              ]),
      ),
    );
  }
}

class _RankHeader extends StatelessWidget {
  final RankInfo? rank;
  final bool loading;
  final bool failed;
  final List<int> recentRr;

  /// 額外的資料列（標籤、數值、圖示）。
  final List<(String, String, String?)> facts;
  final MatchReferenceProvider ref;

  const _RankHeader(
      {super.key,
      required this.rank,
      this.loading = false,
      this.failed = false,
      required this.recentRr,
      this.facts = const [],
      required this.ref});

  @override
  Widget build(BuildContext context) {
    final rank = this.rank;
    final tier = rank == null ? null : ref.tier(rank.tier);
    return PanelCard(
      child: Padding(
        padding: EdgeInsets.zero,
        // 牌位一列、最近 RR 另起一列，窄欄時不會把數字拆到奇怪的位置。
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                    width: 40, height: 40, child: SkinIcon(url: tier?.iconUrl)),
                Text(
                    tier?.name ??
                        (loading ? '讀取中…' : (failed ? '無法取得牌位' : '未定級')),
                    style: Theme.of(context).textTheme.titleLarge),
                if (rank != null) Text('${rank.rr} RR'),
              ],
            ),
            if (recentRr.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  Text('最近 RR', style: TextStyle(color: AppColors.muted)),
                  for (final rr in recentRr)
                    Text(formatRr(rr),
                        style: AppText.tabular(TextStyle(
                            color: rr >= 0 ? AppColors.owned : AppColors.error,
                            fontWeight: FontWeight.bold))),
                ],
              ),
            ],
            for (final (label, value, icon) in facts) ...[
              const SizedBox(height: 6),
              Row(
                key: ValueKey('rank-fact-$label'),
                children: [
                  SizedBox(
                      width: 72,
                      child: Text(label,
                          style:
                              TextStyle(color: AppColors.muted, fontSize: 12))),
                  if (icon != null) ...[
                    SizedBox(width: 20, height: 20, child: SkinIcon(url: icon)),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.tabular(const TextStyle(fontSize: 13))),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 一天的組標題：日期與當天勝敗、RR。
class _DayHeader extends StatelessWidget {
  final DayGroup<MatchEntry> group;
  final int index;

  const _DayHeader({required this.group, required this.index});

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: ValueKey('day-header-$index'),
      padding: EdgeInsets.only(top: index == 0 ? 0 : 12, bottom: 8),
      child: Container(
        padding: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.outline))),
        child: Row(children: [
          Text(dayLabel(group.day, DateTime.now()),
              style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
                dayStatsLabel(
                    wins: group.wins, losses: group.losses, rr: group.rr),
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.tabular(
                    TextStyle(color: AppColors.muted, fontSize: 12))),
          ),
        ]),
      ),
    );
  }
}

/// 全場 MVP 或隊伍 MVP 標籤（列表卡片與詳情頁共用）。
class MvpChip extends StatelessWidget {
  final MvpKind kind;

  const MvpChip({super.key, required this.kind});

  @override
  Widget build(BuildContext context) => kind == MvpKind.match
      ? StatusChip(
          label: '全場 MVP', color: AppColors.warn, icon: Icons.emoji_events)
      : StatusChip(label: '隊伍 MVP', color: AppColors.info);
}

/// 卡片寬度至少這個值時一列排完；較窄時分上下兩段。
const _wideCardMinWidth = 860.0;

String resultTitle(bool? won) => won == null ? '平手' : (won ? '勝利' : '落敗');

/// 一場對戰的卡片；點擊進入單場詳情。[otherPlayer] 用於玩家頁（數據是那位玩家的）。
class MatchCard extends StatelessWidget {
  final MatchEntry entry;
  final MatchReferenceProvider ref;
  final bool otherPlayer;

  const MatchCard(
      {super.key,
      required this.entry,
      required this.ref,
      this.otherPlayer = false});

  @override
  Widget build(BuildContext context) {
    final d = entry.detail;
    final table = context.appStyle.id.isAvaritia;
    if (d == null) {
      if (table) {
        return SizedBox(
          key: ValueKey('match-card-${entry.ref.matchId}'),
          height: 48,
          child: Center(
              child: entry.failed
                  ? Text('無法載入這場', style: TextStyle(color: AppColors.muted))
                  : const SkeletonBox(width: 160, height: 12)),
        );
      }
      return PanelCard(
        key: ValueKey('match-card-${entry.ref.matchId}'),
        child: entry.failed
            ? Center(
                child: Text('無法載入這場', style: TextStyle(color: AppColors.muted)))
            : const Row(children: [
                SkeletonBox(width: 48, height: 48),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 120),
                      SizedBox(height: 6),
                      SkeletonBox(width: 80, height: 12),
                    ],
                  ),
                ),
              ]),
      );
    }
    final s = d.summary;
    final line = focusLine(d);
    final map = ref.map(s.mapId);
    final agent = ref.agent(s.myAgentId);
    final color = resultColor(s.won);
    final minutes = (s.durationMs / 60000).round();
    final meta = [
      queueName(s.queueId),
      formatMatchTime(entry.ref.startTime),
      if (minutes > 0) '$minutes 分',
    ].join(' · ');

    final agentIcon = ClipRRect(
      key: ValueKey('card-agent-${s.matchId}'),
      borderRadius: AppRadius.box(6),
      child: Container(
        color: color.withOpacity(0.15),
        child: SkinIcon(url: agent.iconUrl),
      ),
    );
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(map.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 2),
        Text(meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.muted, fontSize: 12)),
      ],
    );
    final result = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(resultTitle(s.won),
            style: TextStyle(
                color: color, fontWeight: FontWeight.bold, fontSize: 13)),
        Text('${s.myScore} : ${s.enemyScore}',
            style: AppText.tabular(
                const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
      ],
    );
    final kd = line?.kd ?? (s.kills / (s.deaths == 0 ? 1 : s.deaths));
    // 每張卡片的數據格固定同一組、同一順序（沒有資料時顯示「—」），寬版的欄位才會上下對齊。
    final stats = <_Stat>[
      _Stat('K / D / A', '${s.kills} / ${s.deaths} / ${s.assists}', wide: true),
      _Stat('K/D', kd.toStringAsFixed(2),
          color: kd >= 1 ? AppColors.win : AppColors.loss),
      _Stat('ACS', '${s.acs}'),
      _Stat('ADR', line == null ? '—' : '${line.adr}'),
      _Stat(
          '爆頭率',
          line?.headshotPercent == null
              ? '—'
              : '${line!.headshotPercent!.round()}%'),
      _Stat('表現', line?.rating == null ? '—' : '${line!.rating!.round()}'),
      _Stat('首殺', line == null ? '—' : '${line.firstKills}'),
      switch (s.rrChange) {
        final rr? => _Stat('RR', formatRr(rr),
            color: rr >= 0 ? AppColors.win : AppColors.loss),
        null => const _Stat('RR', '—'),
      },
    ];
    final mvp = line == null || line.mvp == MvpKind.none
        ? null
        : MvpChip(key: ValueKey('card-mvp-${s.matchId}'), kind: line.mvp);

    // 玩家頁的場次不在自己的紀錄裡，直接把詳情傳給詳情頁。
    void open() => Navigator.pushNamed(context, '/matches/detail',
        arguments: otherPlayer ? d : entry.ref.matchId);

    if (table) {
      return _MatchRow(
        key: ValueKey('match-card-${s.matchId}'),
        summary: s,
        line: line,
        mapName: map.name,
        meta: meta,
        // 手機第二行空間小，日期已在組標題，只留模式和時間。
        shortMeta:
            '${queueName(s.queueId)} · ${formatMatchTime(entry.ref.startTime).split(' ').last}',
        agentName: agent.name,
        agentIcon: agentIcon,
        mvp: mvp,
        onTap: open,
      );
    }

    return PanelCard(
      key: ValueKey('match-card-${s.matchId}'),
      accent: color,
      padding: EdgeInsets.zero,
      onTap: open,
      child: Stack(children: [
        Positioned.fill(child: _MapBackdrop(url: map.iconUrl, color: color)),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
          child: LayoutBuilder(builder: (context, c) {
            if (c.maxWidth >= _wideCardMinWidth) {
              return Row(children: [
                SizedBox(width: 52, height: 52, child: agentIcon),
                const SizedBox(width: 12),
                SizedBox(width: 180, child: title),
                const SizedBox(width: 8),
                SizedBox(width: 72, child: result),
                const SizedBox(width: 16),
                Expanded(
                  child: Row(children: [
                    for (final st in stats)
                      Expanded(flex: st.wide ? 2 : 1, child: st),
                  ]),
                ),
                SizedBox(
                    width: 96,
                    child: Align(
                        alignment: Alignment.centerRight,
                        child: mvp ?? const SizedBox.shrink())),
              ]);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  SizedBox(width: 44, height: 44, child: agentIcon),
                  const SizedBox(width: 10),
                  Expanded(child: title),
                  const SizedBox(width: 8),
                  result,
                ]),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final st in stats)
                      SizedBox(width: st.wide ? 84 : 52, child: st),
                    if (mvp != null) mvp,
                  ],
                ),
              ],
            );
          }),
        ),
      ]),
    );
  }
}

/// 表格列寬度：至少 [_wideCardMinWidth] 排成一列；再寬才加上 K/D、表現、首殺。
const _fullRowMinWidth = 1000.0;

/// K Avaritia 的一天：細框資料表，寬版最上面一列欄名。
class _DayTable extends StatelessWidget {
  final List<MatchEntry> entries;
  final MatchReferenceProvider ref;
  final bool otherPlayer;

  const _DayTable(
      {required this.entries, required this.ref, required this.otherPlayer});

  @override
  Widget build(BuildContext context) {
    final line = Divider(height: 1, color: AppColors.outline);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: LayoutBuilder(builder: (context, c) {
        // 扣掉左右各 1 的外框，跟列裡量到的寬度一致。
        final width = c.maxWidth - 2;
        return Container(
          decoration: BoxDecoration(
              color: context.palette.surface,
              border: Border.all(color: AppColors.outline)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (width >= _wideCardMinWidth) ...[
                _MatchColumns(
                  full: width >= _fullRowMinWidth,
                  cells: {
                    for (final h in _MatchColumns.headers)
                      h: Text(h,
                          maxLines: 1,
                          textAlign: _MatchColumns.alignOf(h),
                          style: AppText.label),
                  },
                  height: 32,
                ),
                line,
              ],
              for (final (i, e) in entries.indexed) ...[
                if (i > 0) line,
                MatchCard(entry: e, ref: ref, otherPlayer: otherPlayer),
              ],
            ],
          ),
        );
      }),
    );
  }
}

/// 寬版表格的欄位配置，欄名列與資料列共用，才會對齊。
class _MatchColumns extends StatelessWidget {
  static const headers = [
    '結果', '地圖', '特務', '比分', 'K / D / A', 'K/D', 'ACS', 'ADR', //
    '爆頭率', '表現', '首殺', 'RR', 'MVP',
  ];
  static const _fullOnly = {'K/D', '表現', '首殺'};
  static const _widths = <String, double>{
    '結果': 72,
    '比分': 56,
    'K / D / A': 92,
    'K/D': 48,
    'ACS': 48,
    'ADR': 48,
    '爆頭率': 56,
    '表現': 48,
    '首殺': 40,
    'RR': 44,
    'MVP': 96,
  };

  static TextAlign alignOf(String h) =>
      const {'結果', '地圖', '特務'}.contains(h) ? TextAlign.left : TextAlign.right;

  final bool full;
  final Map<String, Widget> cells;
  final double height;

  const _MatchColumns(
      {required this.full, required this.cells, required this.height});

  @override
  Widget build(BuildContext context) {
    Widget cell(String h) {
      final child = Align(
          alignment: alignOf(h) == TextAlign.left
              ? Alignment.centerLeft
              : Alignment.centerRight,
          child: cells[h] ?? const SizedBox.shrink());
      final width = _widths[h];
      if (width == null) return Expanded(child: child);
      return SizedBox(width: width, child: child);
    }

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(children: [
          for (final h in headers)
            if (full || !_fullOnly.contains(h)) ...[
              if (h != headers.first) const SizedBox(width: 8),
              cell(h),
            ],
        ]),
      ),
    );
  }
}

/// K Avaritia 的一場對戰：寬版一列、手機兩行。勝負是圖示加文字。
class _MatchRow extends StatelessWidget {
  final MatchSummary summary;
  final PlayerLine? line;
  final String mapName;
  final String meta;
  final String shortMeta;
  final String agentName;
  final Widget agentIcon;
  final Widget? mvp;
  final VoidCallback onTap;

  const _MatchRow(
      {super.key,
      required this.summary,
      required this.line,
      required this.mapName,
      required this.meta,
      required this.shortMeta,
      required this.agentName,
      required this.agentIcon,
      required this.mvp,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final color = resultColor(s.won);
    Widget number(String t, {Color? color}) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(t,
              maxLines: 1,
              style: AppText.tabular(TextStyle(fontSize: 14, color: color))),
        );
    Widget oneLine(String t, TextStyle style) =>
        Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    final muted = TextStyle(color: AppColors.muted, fontSize: 12);

    final result = Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(s.won == null ? Icons.remove : (s.won! ? Icons.check : Icons.close),
          size: 16, color: color),
      const SizedBox(width: 4),
      Text(resultTitle(s.won),
          style: TextStyle(
              color: color, fontWeight: FontWeight.w600, fontSize: 13)),
    ]);
    final map = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        oneLine(mapName,
            const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        oneLine(meta, muted),
      ],
    );
    final score = '${s.myScore} : ${s.enemyScore}';
    final rr = s.rrChange;
    final rrColor =
        rr == null ? null : (rr >= 0 ? AppColors.win : AppColors.loss);
    final kda = '${s.kills} / ${s.deaths} / ${s.assists}';
    final kd = line?.kd ?? (s.kills / (s.deaths == 0 ? 1 : s.deaths));
    final hs = line?.headshotPercent;
    final rating = line?.rating;

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: LayoutBuilder(builder: (context, c) {
          if (c.maxWidth >= _wideCardMinWidth) {
            return _MatchColumns(
              full: c.maxWidth >= _fullRowMinWidth,
              height: 48,
              cells: {
                '結果': result,
                '地圖': map,
                '特務': Row(children: [
                  SizedBox(width: 28, height: 28, child: agentIcon),
                  const SizedBox(width: 8),
                  Expanded(
                      child: oneLine(agentName, const TextStyle(fontSize: 13))),
                ]),
                '比分': number(score),
                'K / D / A': number(kda),
                'K/D': number(kd.toStringAsFixed(2)),
                'ACS': number('${s.acs}'),
                'ADR': number(line == null ? '—' : '${line!.adr}'),
                '爆頭率': number(hs == null ? '—' : '${hs.round()}%'),
                '表現': number(rating == null ? '—' : '${rating.round()}'),
                '首殺': number(line == null ? '—' : '${line!.firstKills}'),
                'RR': number(rr == null ? '—' : formatRr(rr), color: rrColor),
                if (mvp != null)
                  'MVP': FittedBox(fit: BoxFit.scaleDown, child: mvp),
              },
            );
          }
          return ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(children: [
                    result,
                    const SizedBox(width: 10),
                    Expanded(
                        child: oneLine(
                            mapName,
                            const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w600))),
                    const SizedBox(width: 8),
                    Text(score,
                        style: AppText.tabular(const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w600))),
                    SizedBox(
                        width: 48,
                        child: Text(rr == null ? '—' : formatRr(rr),
                            textAlign: TextAlign.right,
                            style: AppText.tabular(
                                TextStyle(fontSize: 14, color: rrColor)))),
                  ]),
                  const SizedBox(height: 6),
                  Row(children: [
                    SizedBox(width: 28, height: 28, child: agentIcon),
                    const SizedBox(width: 8),
                    Expanded(child: oneLine('$agentName · $shortMeta', muted)),
                    const SizedBox(width: 8),
                    Text('ACS ${s.acs}', style: AppText.tabular(muted)),
                    if (mvp != null) ...[const SizedBox(width: 8), mvp!],
                  ]),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// 卡片背景：地圖橫幅圖，疊上卡片底色漸層（左淡右實）與左緣的勝負色。
class _MapBackdrop extends StatelessWidget {
  final String? url;
  final Color color;

  const _MapBackdrop({required this.url, required this.color});

  @override
  Widget build(BuildContext context) {
    final base = context.appStyle.card == CardVariant.flat
        ? AppColors.surfaceHigh
        : AppColors.surface;
    final url = this.url;
    // K 不用漸層：整片同色蓋住地圖圖片，勝負只看左側色條與文字。
    final plain = context.appStyle.card == CardVariant.square;
    return Stack(
      key: const ValueKey('match-card-bg'),
      fit: StackFit.expand,
      children: [
        if (url != null)
          Image.network(url,
              fit: BoxFit.cover,
              alignment: Alignment.centerLeft,
              errorBuilder: (_, __, ___) => const SizedBox.shrink()),
        DecoratedBox(
          decoration: BoxDecoration(
            color: plain ? base.withOpacity(0.9) : null,
            gradient: plain
                ? null
                : LinearGradient(
                    colors: [
                      base.withOpacity(0.55),
                      base.withOpacity(0.88),
                      base.withOpacity(0.96),
                    ],
                    stops: const [0, 0.4, 1],
                  ),
          ),
        ),
        if (!plain)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [color.withOpacity(0.22), color.withOpacity(0)],
                stops: const [0, 0.45],
              ),
            ),
          ),
      ],
    );
  }
}

/// 卡片上的一格數據：數值在上、標籤在下。
class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  /// K/D/A 這類較長的數值佔比較寬。
  final bool wide;

  const _Stat(this.label, this.value, {this.color, this.wide = false});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value,
              maxLines: 1,
              style: AppText.tabular(TextStyle(
                  fontSize: 15, fontWeight: FontWeight.bold, color: color))),
        ),
        Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.muted, fontSize: 11)),
      ],
    );
  }
}

/// 對戰／統計切換與篩選列（模式、特務、地圖、勝負）。
class _HistoryControls extends StatelessWidget {
  final MatchFilter filter;
  final bool stats;
  final List<MatchSummary> summaries;
  final MatchReferenceProvider ref;
  final ValueChanged<MatchFilter> onFilter;
  final ValueChanged<bool> onStats;

  const _HistoryControls({
    required this.filter,
    required this.stats,
    required this.summaries,
    required this.ref,
    required this.onFilter,
    required this.onStats,
  });

  @override
  Widget build(BuildContext context) {
    // 目前選的特務／地圖一定要在選項裡（重新載入或失敗時已載入的場次可能暫時沒有它）。
    final agents = {
      for (final s in summaries) s.myAgentId,
      if (filter.agentId case final a?) a,
    }.toList()
      ..sort((a, b) => ref.agent(a).name.compareTo(ref.agent(b).name));
    final maps = {
      for (final s in summaries) s.mapId,
      if (filter.mapId case final m?) m,
    }.toList()
      ..sort((a, b) => ref.map(a).name.compareTo(ref.map(b).name));
    Widget drop<T>(String key, T value, Map<T, String> options,
            ValueChanged<T> onChanged) =>
        DropdownButton<T>(
          key: ValueKey(key),
          value: value,
          isDense: true,
          underline: const SizedBox.shrink(),
          items: [
            for (final e in options.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) {
            if (v is T) onChanged(v);
          },
        );
    // 對戰／統計分頁放在篩選上方、整列寬，手機上也一眼看得到「統計」。
    // 寬螢幕最多 480 寬，不拉滿整列。
    final tab = Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                key: const ValueKey('history-tab'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                      value: false,
                      icon: Icon(Icons.view_list_outlined, size: 18),
                      label: Text('對戰')),
                  ButtonSegment(
                      value: true,
                      icon: Icon(Icons.bar_chart, size: 18),
                      label: Text('統計')),
                ],
                selected: {stats},
                onSelectionChanged: (v) => onStats(v.first),
              ),
            )));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      tab,
      const SizedBox(height: 8),
      PanelCard(
        key: const ValueKey('history-filters'),
        child: Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            drop<ModeFilter>(
                'filter-mode',
                filter.mode,
                const {
                  ModeFilter.all: '全部模式',
                  ModeFilter.competitive: '競技',
                  ModeFilter.unrated: '一般',
                  ModeFilter.other: '其他',
                },
                (v) => onFilter(filter.copyWith(mode: v))),
            drop<String>(
                'filter-agent',
                filter.agentId ?? '',
                {
                  '': '全部特務',
                  for (final a in agents) a: ref.agent(a).name,
                },
                (v) => onFilter(
                    filter.copyWith(agentId: () => v.isEmpty ? null : v))),
            drop<String>(
                'filter-map',
                filter.mapId ?? '',
                {
                  '': '全部地圖',
                  for (final m in maps) m: ref.map(m).name,
                },
                (v) => onFilter(
                    filter.copyWith(mapId: () => v.isEmpty ? null : v))),
            drop<ResultFilter>(
                'filter-result',
                filter.result,
                const {
                  ResultFilter.all: '全部勝負',
                  ResultFilter.win: '勝',
                  ResultFilter.loss: '敗',
                },
                (v) => onFilter(filter.copyWith(result: v))),
            if (!filter.isEmpty)
              TextButton(
                onPressed: () => onFilter(const MatchFilter()),
                child: const Text('清除篩選'),
              ),
          ],
        ),
      ),
    ]);
  }
}

/// RR 與 ACS 走勢（套用篩選，由舊到新）。
class _Charts extends StatelessWidget {
  final List<MatchSummary> games;

  const _Charts({required this.games});

  @override
  Widget build(BuildContext context) {
    final rr = rrSeries(games);
    final acs = acsSeries(games);
    final avgAcs =
        acs.isEmpty ? null : acs.reduce((a, b) => a + b) / acs.length;
    const title = TextStyle(fontWeight: FontWeight.w600);
    Widget note(String t) => SizedBox(
          height: 140,
          child: Center(
              child: Text(t,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted, fontSize: 12))),
        );
    final rrChart = Column(
      key: const ValueKey('chart-rr'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(rr.isEmpty ? 'RR 走勢（競技）' : 'RR 走勢（競技）・累計 ${formatRr(rr.last)}',
            style: title),
        const SizedBox(height: 8),
        if (rr.length < 2)
          note('至少要 2 場有 RR 變化的競技才畫得出走勢')
        else
          SimpleLineChart(
              values: rr,
              color: AppColors.primary,
              showZero: true,
              semanticsLabel: 'RR 累計走勢，最後 ${formatRr(rr.last)}'),
      ],
    );
    final acsChart = Column(
      key: const ValueKey('chart-acs'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(avgAcs == null ? 'ACS 走勢' : 'ACS 走勢・平均 ACS ${avgAcs.round()}',
            style: title),
        const SizedBox(height: 8),
        if (acs.length < 2)
          note('至少要 2 場才畫得出走勢')
        else
          SimpleLineChart(
              values: acs,
              color: AppColors.info,
              showAverage: true,
              semanticsLabel: 'ACS 走勢，平均 ${avgAcs?.round()}'),
      ],
    );
    return PanelCard(
      key: const ValueKey('history-charts'),
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth < 640
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [rrChart, const SizedBox(height: 16), acsChart])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: rrChart),
                const SizedBox(width: 24),
                Expanded(child: acsChart),
              ]),
      ),
    );
  }
}

/// 特務與地圖的勝率統計（套用篩選，只算已載入的場次）。
class _StatsView extends StatelessWidget {
  final List<MatchSummary> games;

  /// 與 [games] 同一批場次的完整資料（武器統計、多殺與殘局、熱區圖用）。
  final List<MatchDetail> details;

  /// 篩選的地圖；沒有時熱區圖用最常玩的地圖。
  final String? mapId;
  final MatchReferenceProvider ref;

  const _StatsView(
      {required this.games,
      this.details = const [],
      this.mapId,
      required this.ref});

  @override
  Widget build(BuildContext context) {
    String pct(double? v) => v == null ? '—' : '${(v * 100).round()}%';
    Widget table(String key, String title, List<GroupStat> rows,
            String Function(String) nameOf,
            {bool kd = true}) =>
        PanelCard(
          key: ValueKey(key),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionHeader(title: title),
            if (rows.isEmpty)
              Text('沒有符合的場次', style: TextStyle(color: AppColors.muted))
            else
              Table(
                columnWidths: const {0: FlexColumnWidth(2)},
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                children: [
                  TableRow(children: [
                    for (final h in ['名稱', '場數', '勝率', if (kd) 'K/D', 'ACS'])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(h,
                            style: TextStyle(
                                color: AppColors.muted, fontSize: 12)),
                      ),
                  ]),
                  for (final r in rows)
                    TableRow(
                      decoration: BoxDecoration(
                          border: Border(
                              top: BorderSide(color: AppColors.outline))),
                      children: [
                        for (final t in [
                          nameOf(r.key),
                          '${r.games}',
                          pct(r.winRate),
                          if (kd) r.avgKd.toStringAsFixed(2),
                          '${r.avgAcs.round()}',
                        ])
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(t,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.tabular(
                                    const TextStyle(fontSize: 13))),
                          ),
                      ],
                    ),
                ],
              ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('最近 ${games.length} 場',
          style: TextStyle(color: AppColors.muted, fontSize: 12)),
      const SizedBox(height: 12),
      table('stats-modes', '模式', statsBy(games, (g) => g.queueId), queueName),
      const SizedBox(height: 16),
      table('stats-agents', '特務', statsBy(games, (g) => g.myAgentId),
          (id) => ref.agent(id).name),
      const SizedBox(height: 16),
      table('stats-maps', '地圖', statsBy(games, (g) => g.mapId),
          (id) => ref.map(id).name,
          kd: false),
      ..._extras(context),
    ]);
  }
}

extension on _StatsView {
  /// 跨場的武器統計、多殺與殘局、某張地圖的擊殺熱區（只用已載入的場次）。
  List<Widget> _extras(BuildContext context) {
    if (details.isEmpty) return const [];
    String focus(MatchDetail d) => d.summary.focusPuuid;
    final weapons = <WeaponStat>[];
    {
      final byFocus = <String, List<MatchDetail>>{};
      for (final d in details) {
        (byFocus[focus(d)] ??= []).add(d);
      }
      final merged = <String, WeaponStat>{};
      for (final e in byFocus.entries) {
        for (final w in weaponStats(e.value, e.key)) {
          final m = merged[w.weapon];
          merged[w.weapon] = m == null
              ? w
              : WeaponStat(
                  weapon: w.weapon,
                  kills: m.kills + w.kills,
                  headshots: m.headshots + w.headshots,
                  shots: m.shots + w.shots,
                  rounds: m.rounds + w.rounds,
                  roundsWon: m.roundsWon + w.roundsWon);
        }
      }
      weapons.addAll(
          merged.values.toList()..sort((a, b) => b.kills.compareTo(a.kills)));
    }
    final highlights = details.fold<PlayerHighlights>(
        const PlayerHighlights(), (a, d) => a + matchHighlights(d, focus(d)));

    // 熱區圖：篩選的地圖，沒有篩選時用最常玩的地圖。
    final counts = <String, int>{};
    for (final d in details) {
      counts[d.summary.mapId] = (counts[d.summary.mapId] ?? 0) + 1;
    }
    final map = mapId ??
        (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
            .firstOrNull
            ?.key;
    final onMap = details.where((d) => d.summary.mapId == map).toList();
    final heat = [for (final d in onMap) ...heatPoints(d, focus(d))];

    return [
      const SizedBox(height: 16),
      PanelCard(
        key: const ValueKey('stats-highlights'),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionHeader(title: '多殺與殘局'),
          if (highlights.isEmpty)
            Text('沒有 3 殺以上或殘局勝利', style: TextStyle(color: AppColors.muted))
          else
            HighlightChips(highlights),
        ]),
      ),
      const SizedBox(height: 16),
      PanelCard(
        key: const ValueKey('stats-weapons'),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionHeader(title: '武器統計'),
          WeaponStatsTable(stats: weapons, ref: ref, limit: 12),
        ]),
      ),
      if (map != null && heat.isNotEmpty) ...[
        const SizedBox(height: 16),
        KillHeatmap(
            points: heat,
            minimap: ref.minimap(map),
            title: '擊殺熱區圖・${ref.map(map).name}（${onMap.length} 場）'),
      ],
    ];
  }
}

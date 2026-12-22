import '../models/match_models.dart';

const _queueNames = {
  'competitive': '競技',
  'unrated': '一般',
  'swiftplay': '超速衝點',
  'spikerush': '輻能搶攻',
  'deathmatch': '死鬥',
  'ggteam': '超激進戰',
  'onefa': '複製亂戰',
  'snowball': '打雪仗',
  'hurm': '團隊死鬥',
  'premier': 'Premier',
};

/// match-details 沒有名稱、name-service 也查不到時顯示的名稱。
const unknownPlayerName = '未知玩家';

String queueName(String queueId) => _queueNames[queueId] ?? queueId;

int _int(Object? v) => (v as num?)?.toInt() ?? 0;

List<MatchRef> mapHistory(Map<String, dynamic> json) => [
      for (final h in (json['History'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>())
        MatchRef(
          matchId: h['MatchID'] as String,
          startTime:
              DateTime.fromMillisecondsSinceEpoch(_int(h['GameStartTime'])),
          queueId: h['QueueID'] as String? ?? '',
        ),
    ];

/// 超凡以上（tier 24+）的 RR 是累積值，不是每個牌位 0～99。
const _cumulativeRrTier = 24;

int _rrDelta(Map<String, dynamic> m) {
  final before = _int(m['TierBeforeUpdate']);
  final after = _int(m['TierAfterUpdate']);
  final rr =
      _int(m['RankedRatingAfterUpdate']) - _int(m['RankedRatingBeforeUpdate']);
  if (before >= _cumulativeRrTier && after >= _cumulativeRrTier) return rr;
  return (after - before) * 100 + rr;
}

/// 每場競技的 RR 變化。實測 RankedRatingEarned 常為 0，所以改用前後牌位計算：
/// (TierAfter − TierBefore) × 100 + (RRAfter − RRBefore)，升降牌也正確；
/// 前後都在超凡以上時 RR 是累積值，直接相減。
/// 非競技場次與定級中（TierBeforeUpdate 為 0）不列入。
Map<String, int> rrByMatch(Map<String, dynamic> competitiveUpdates) => {
      for (final m
          in (competitiveUpdates['Matches'] as List<dynamic>? ?? const [])
              .cast<Map<String, dynamic>>())
        if (m['QueueID'] == 'competitive' &&
            _int(m['TierBeforeUpdate']) > 0 &&
            _int(m['TierAfterUpdate']) > 0)
          m['MatchID'] as String: _rrDelta(m),
    };

RankInfo? mapRank(Map<String, dynamic> mmr) {
  final latest = mmr['LatestCompetitiveUpdate'] as Map<String, dynamic>?;
  if (latest == null) return null;
  return RankInfo(
    tier: _int(latest['TierAfterUpdate']),
    rr: _int(latest['RankedRatingAfterUpdate']),
  );
}

/// 玩家是否在遊戲中隱藏了本季牌位（MMR 的 IsActRankBadgeHidden）。
/// 依開發者政策不得揭露；欄位缺少時視為公開。
bool rankHidden(Map<String, dynamic> mmr) =>
    mmr['IsActRankBadgeHidden'] == true;

/// 他人 MMR 中 [seasonId] 那一季的競技牌位；沒有資料或未定級時為 null。
/// 一般、超速衝點等場次的 match-details 牌位都是 0，所以另外查詢。
int? seasonTier(Map<String, dynamic> mmr, String seasonId) {
  if (seasonId.isEmpty) return null;
  final seasons = ((mmr['QueueSkills'] as Map<String, dynamic>?)?['competitive']
          as Map<String, dynamic>?)?['SeasonalInfoBySeasonID']
      as Map<String, dynamic>?;
  final tier =
      _int((seasons?[seasonId] as Map<String, dynamic>?)?['CompetitiveTier']);
  return tier > 0 ? tier : null;
}

/// 每位玩家在所有回合的命中部位加總 (head, body, leg) 與總傷害。
(Map<String, (int, int, int)>, Map<String, int>) _hits(
    Map<String, dynamic> json) {
  final totals = <String, (int, int, int)>{};
  final damage = <String, int>{};
  for (final round in (json['roundResults'] as List<dynamic>? ?? const [])
      .cast<Map<String, dynamic>>()) {
    for (final ps in (round['playerStats'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>()) {
      final id = ps['subject'] as String?;
      if (id == null) continue;
      var (h, b, l) = totals[id] ?? (0, 0, 0);
      for (final d in (ps['damage'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>()) {
        h += _int(d['headshots']);
        b += _int(d['bodyshots']);
        l += _int(d['legshots']);
        damage[id] = (damage[id] ?? 0) + _int(d['damage']);
      }
      totals[id] = (h, b, l);
    }
  }
  return (totals, damage);
}

/// 每回合的首殺：優先用 firstBloodPlayer，沒有時取 roundTime 最小的擊殺。
Map<String, int> _firstKills(Map<String, dynamic> json) {
  final counts = <String, int>{};
  for (final round in (json['roundResults'] as List<dynamic>? ?? const [])
      .cast<Map<String, dynamic>>()) {
    var killer = round['firstBloodPlayer'] as String?;
    if (killer == null || killer.isEmpty) {
      int? best;
      for (final ps in (round['playerStats'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>()) {
        for (final k in (ps['kills'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>()) {
          final t = _int(k['roundTime']);
          if (best == null || t < best) {
            best = t;
            killer = k['killer'] as String?;
          }
        }
      }
    }
    if (killer != null) counts[killer] = (counts[killer] ?? 0) + 1;
  }
  return counts;
}

/// 實測：遊戲內「表現分數」是 scores.TempValueF。
double? _rating(Map<String, dynamic> player) {
  final v = (player['scores'] as Map<String, dynamic>?)?['TempValueF'];
  return v is num ? v.toDouble() : null;
}

/// 優先採用 Riot 的 matchMvp 與 teams[].mvp；沒有時以表現分數推算
/// （實測 matchMvp 都是表現分數最高者），沒有表現分數才用戰鬥分數。
Map<String, MvpKind> _mvps(Map<String, dynamic> json, List<PlayerLine> lines) {
  final result = <String, MvpKind>{};
  final matchMvp = json['matchMvp'] as String?;
  if (matchMvp != null && matchMvp.isNotEmpty) {
    result[matchMvp] = MvpKind.match;
    for (final t in (json['teams'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>()) {
      final id = t['mvp'] as String?;
      if (id != null && id.isNotEmpty && id != matchMvp) {
        result[id] = MvpKind.team;
      }
    }
    return result;
  }
  if (lines.isEmpty) return result;
  final useRating = lines.any((l) => l.rating != null);
  double value(PlayerLine l) =>
      useRating ? (l.rating ?? double.negativeInfinity) : l.score.toDouble();
  PlayerLine best(Iterable<PlayerLine> ls) =>
      ls.reduce((a, b) => value(b) > value(a) ? b : a);
  final top = best(lines);
  result[top.puuid] = MvpKind.match;
  final others = lines.where((l) => l.teamId != top.teamId);
  if (others.isNotEmpty) result[best(others).puuid] = MvpKind.team;
  return result;
}

/// 比分：優先用 teams[].roundsWon，沒有時從 roundResults[].winningTeam 計數。
Map<String, int> _roundsWon(Map<String, dynamic> json) {
  final teams = (json['teams'] as List<dynamic>?)?.cast<Map<String, dynamic>>();
  if (teams != null && teams.isNotEmpty) {
    return {for (final t in teams) t['teamId'] as String: _int(t['roundsWon'])};
  }
  final counts = <String, int>{};
  for (final r in (json['roundResults'] as List<dynamic>? ?? const [])
      .cast<Map<String, dynamic>>()) {
    final w = r['winningTeam'] as String?;
    if (w != null) counts[w] = (counts[w] ?? 0) + 1;
  }
  return counts;
}

/// 摘要（勝負、特務、K/D/A）以 [focusPuuid] 為主；isMe 標記
/// [selfPuuid]（預設與 [focusPuuid] 相同），用於查看其他玩家的場次。
MatchDetail mapMatchDetail(Map<String, dynamic> json, String focusPuuid,
    {String? selfPuuid, int? rrChange}) {
  final info = json['matchInfo'] as Map<String, dynamic>? ?? const {};
  final (hits, damage) = _hits(json);
  final firstKills = _firstKills(json);
  final self = selfPuuid ?? focusPuuid;

  final lines = <PlayerLine>[];
  for (final p in (json['players'] as List<dynamic>? ?? const [])
      .cast<Map<String, dynamic>>()) {
    if (p['isObserver'] == true) continue;
    final id = p['subject'] as String;
    final stats = p['stats'] as Map<String, dynamic>? ?? const {};
    final rounds = _int(stats['roundsPlayed']);
    final score = _int(stats['score']);
    final name = p['gameName'] as String? ?? '';
    final (h, b, l) = hits[id] ?? (0, 0, 0);
    final shots = h + b + l;
    final kills = _int(stats['kills']);
    final deaths = _int(stats['deaths']);
    lines.add(PlayerLine(
      puuid: id,
      riotId: name.isEmpty ? unknownPlayerName : '$name#${p['tagLine'] ?? ''}',
      teamId: p['teamId'] as String? ?? '',
      partyId: p['partyId'] as String? ?? '',
      agentId: p['characterId'] as String? ?? '',
      tier: _int(p['competitiveTier']),
      accountLevel: _int(p['accountLevel']),
      kills: kills,
      deaths: deaths,
      assists: _int(stats['assists']),
      score: score,
      acs: rounds == 0 ? 0 : (score / rounds).round(),
      headshotPercent: shots == 0 ? null : h / shots * 100,
      isMe: id == self,
      kd: deaths == 0 ? kills.toDouble() : kills / deaths,
      adr: rounds == 0 ? 0 : ((damage[id] ?? 0) / rounds).round(),
      firstKills: firstKills[id] ?? 0,
      rating: _rating(p),
    ));
  }
  final mvps = _mvps(json, lines);
  for (var i = 0; i < lines.length; i++) {
    final m = mvps[lines[i].puuid];
    if (m != null) lines[i] = lines[i].copyWith(mvp: m);
  }

  final teams = <String, List<PlayerLine>>{};
  for (final l in lines) {
    (teams[l.teamId] ??= []).add(l);
  }
  for (final t in teams.values) {
    t.sort((a, b) => b.score.compareTo(a.score));
  }

  final me = lines.where((l) => l.puuid == focusPuuid).firstOrNull;
  final myTeam = me?.teamId ?? '';
  final won = _roundsWon(json);
  final myScore = won[myTeam] ?? 0;
  final enemyScore = won.entries
      .where((e) => e.key != myTeam)
      .fold<int>(0, (m, e) => e.value > m ? e.value : m);

  return MatchDetail(
    rounds: mapRounds(json),
    kills: mapKills(json),
    summary: MatchSummary(
      matchId: info['matchId'] as String? ?? '',
      startTime:
          DateTime.fromMillisecondsSinceEpoch(_int(info['gameStartMillis'])),
      queueId: info['queueID'] as String? ?? '',
      mapId: info['mapId'] as String? ?? '',
      seasonId: info['seasonId'] as String? ?? '',
      durationMs: _int(info['gameLengthMillis']),
      isRanked: info['isRanked'] == true,
      myTeamId: myTeam,
      focusPuuid: focusPuuid,
      won: _teamWon(json, myTeam) ??
          (myScore == enemyScore ? null : myScore > enemyScore),
      myScore: myScore,
      enemyScore: enemyScore,
      myAgentId: me?.agentId ?? '',
      kills: me?.kills ?? 0,
      deaths: me?.deaths ?? 0,
      assists: me?.assists ?? 0,
      acs: me?.acs ?? 0,
      rrChange: rrChange,
      noRounds: _noRoundMode(info['gameMode'] as String? ?? ''),
    ),
    teams: teams,
  );
}

/// gameMode 路徑屬於沒有回合的模式（自訂對戰沒有 queueId 時靠它判斷）。
bool _noRoundMode(String gameMode) {
  final m = gameMode.toLowerCase();
  return ['deathmatch', 'hurm', 'gungame', 'snowball'].any(m.contains);
}

/// teams[] 有 won 旗標時以它為準（投降等提早結束的場次回合數不代表勝負）。
bool? _teamWon(Map<String, dynamic> json, String teamId) {
  for (final t in (json['teams'] as List<dynamic>? ?? const [])
      .cast<Map<String, dynamic>>()) {
    if (t['teamId'] == teamId && t['won'] is bool) return t['won'] as bool;
  }
  return null;
}

/// 用 name-service 的結果補上 [names] 裡有的玩家名稱；其他玩家維持原樣。
MatchDetail applyNames(MatchDetail d, Map<String, String> names) {
  if (names.isEmpty) return d;
  PlayerLine named(PlayerLine p) {
    final n = names[p.puuid];
    return n == null ? p : p.copyWith(riotId: n);
  }

  return MatchDetail(
    summary: d.summary,
    rounds: d.rounds,
    kills: d.kills,
    teams: {
      for (final e in d.teams.entries) e.key: e.value.map(named).toList()
    },
  );
}

MapPoint? _point(Object? v) {
  if (v is! Map<String, dynamic>) return null;
  final x = v['x'], y = v['y'];
  if (x is! num || y is! num) return null;
  return MapPoint(x.toDouble(), y.toDouble());
}

String? _nonEmpty(Object? v) => v is String && v.isNotEmpty ? v : null;

RoundEnd _roundEnd(Map<String, dynamic> r) {
  final code = (r['roundResultCode'] as String? ?? '').toLowerCase();
  final text = (r['roundResult'] as String? ?? '').toLowerCase();
  if (code == 'elimination' || text.startsWith('eliminat')) {
    return RoundEnd.elimination;
  }
  if (code == 'detonate' || text.contains('detonat')) return RoundEnd.detonate;
  if (code == 'defuse' || text.contains('defus')) return RoundEnd.defuse;
  if (code == 'surrendered' || text.contains('surrender')) {
    return RoundEnd.surrender;
  }
  if (text.contains('timer') || (code.isEmpty && text.isNotEmpty)) {
    return RoundEnd.timer;
  }
  return RoundEnd.unknown;
}

/// 每回合的勝方、結束方式、下包／拆包者與各人經濟（依 roundNum 排序）。
List<RoundInfo> mapRounds(Map<String, dynamic> json) {
  final out = <RoundInfo>[];
  for (final r in (json['roundResults'] as List<dynamic>? ?? const [])
      .whereType<Map<String, dynamic>>()) {
    final players = <String, RoundPlayer>{};
    for (final ps in (r['playerStats'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()) {
      final id = ps['subject'] as String?;
      if (id == null) continue;
      final eco = ps['economy'] as Map<String, dynamic>? ?? const {};
      var h = 0, b = 0, l = 0, dmg = 0;
      for (final d in (ps['damage'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()) {
        h += _int(d['headshots']);
        b += _int(d['bodyshots']);
        l += _int(d['legshots']);
        dmg += _int(d['damage']);
      }
      players[id] = RoundPlayer(
        loadout: _int(eco['loadoutValue']),
        spent: _int(eco['spent']),
        remaining: _int(eco['remaining']),
        weapon: (eco['weapon'] as String? ?? '').toLowerCase(),
        armor: (eco['armor'] as String? ?? '').toLowerCase(),
        headshots: h,
        bodyshots: b,
        legshots: l,
        damage: dmg,
        kills: (ps['kills'] as List<dynamic>? ?? const []).length,
      );
    }
    out.add(RoundInfo(
      number: _int(r['roundNum']),
      winningTeam: r['winningTeam'] as String? ?? '',
      end: _roundEnd(r),
      planter: _nonEmpty(r['bombPlanter']),
      defuser: _nonEmpty(r['bombDefuser']),
      plantAt: _point(r['plantLocation']),
      players: players,
    ));
  }
  out.sort((a, b) => a.number.compareTo(b.number));
  return out;
}

/// 所有擊殺：優先用 roundResults[].playerStats[].kills，沒有時用最上層的 kills。
List<KillEvent> mapKills(Map<String, dynamic> json) {
  KillEvent? parse(Map<String, dynamic> k, int fallbackRound) {
    final killer = k['killer'] as String?;
    final victim = k['victim'] as String?;
    if (victim == null) return null;
    final fd = k['finishingDamage'] as Map<String, dynamic>? ?? const {};
    MapPoint? killerAt;
    for (final pl in (k['playerLocations'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()) {
      if (pl['subject'] == killer) killerAt = _point(pl['location']);
    }
    return KillEvent(
      round: k['round'] is num ? _int(k['round']) : fallbackRound,
      roundTime: _int(k['roundTime']),
      killer: killer ?? '',
      victim: victim,
      damageType: fd['damageType'] as String? ?? '',
      damageItem: (fd['damageItem'] as String? ?? '').toLowerCase(),
      victimAt: _point(k['victimLocation']),
      killerAt: killerAt,
    );
  }

  final out = <KillEvent>[];
  for (final r in (json['roundResults'] as List<dynamic>? ?? const [])
      .whereType<Map<String, dynamic>>()) {
    final n = _int(r['roundNum']);
    for (final ps in (r['playerStats'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()) {
      for (final k in (ps['kills'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()) {
        if (parse(k, n) case final e?) out.add(e);
      }
    }
  }
  if (out.isEmpty) {
    for (final k in (json['kills'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()) {
      if (parse(k, 0) case final e?) out.add(e);
    }
  }
  out.sort((a, b) => a.round != b.round
      ? a.round.compareTo(b.round)
      : a.roundTime.compareTo(b.roundTime));
  return out;
}

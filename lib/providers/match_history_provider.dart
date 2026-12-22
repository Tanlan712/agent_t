import 'package:flutter/foundation.dart';

import '../logic/match_mapper.dart';
import '../models/match_models.dart';
import '../models/riot_session.dart';
import '../services/match_client.dart';
import '../services/riot_client.dart';
import 'match_detail_cache.dart';
import 'riot_provider.dart';
import 'riot_retry.dart';

class MatchEntry {
  final MatchRef ref;
  final MatchDetail? detail;
  final bool failed;

  const MatchEntry({required this.ref, this.detail, this.failed = false});
}

/// 對戰紀錄分頁與單場詳情；資料只放在記憶體。
class MatchHistoryProvider with ChangeNotifier {
  static const notLoggedInMessage = '請先登入 Riot';
  static const expiredMessage = '登入已過期，請重新登入';
  static const formatErrorMessage = '資料格式不符';
  static const notProvidedMessage = 'Riot 不提供這位玩家的紀錄';

  final MatchClient _client;
  final RiotProvider _riot;
  final int pageSize;
  final int maxConcurrent;

  final List<MatchEntry> _entries = [];
  final Map<String, MatchDetail> _details = {};
  final Map<String, int> _rr = {};

  /// 已讀過的競技更新場次（含定級、沒有 RR 的），用來判斷還要不要往下讀。
  final Set<String> _rrSeen = {};
  bool _rrDone = false;
  Map<String, dynamic>? _mmr;
  RankInfo? _rank;
  bool _rankLoading = false;
  bool _rankFailed = false;
  int _total = 0;
  bool _isLoading = false;
  String? _error;
  int _generation = 0;
  String? _loadedFor;

  final MatchDetailCache cache;

  /// 要查看的玩家；null 表示自己。牌位與 RR 兩者都會讀。
  final String? focusPuuid;

  /// 每頁載入完成（已補上名稱）後呼叫，例如記錄遇過的玩家。
  final void Function(Iterable<MatchDetail> details)? onDetails;
  bool _disposed = false;

  /// 重試前的等待；測試傳入立即完成的版本。
  final Future<void> Function(Duration) _delay;

  MatchHistoryProvider(this._client, this._riot,
      {MatchDetailCache? cache,
      this.focusPuuid,
      this.onDetails,
      this.pageSize = 10,
      this.maxConcurrent = 4,
      Future<void> Function(Duration)? delay})
      : cache = cache ?? MatchDetailCache(),
        _delay = delay ?? Future<void>.delayed;

  @override
  void dispose() {
    _disposed = true;
    // 進行中的載入看到世代改變就停下來，不再送出新請求。
    _generation++;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  /// 自己的資料 401／403 都視為登入失效；查看他人時 403 只代表 Riot 不提供。
  bool _isAuthError(RiotApiException e) =>
      e.statusCode == 401 || (focusPuuid == null && e.statusCode == 403);

  List<MatchEntry> get entries => List.unmodifiable(_entries);
  bool get hasMore => _entries.length < _total;
  bool get isLoading => _isLoading;
  String? get error => _error;
  RankInfo? get rank => _rank;

  /// 牌位（MMR）還在讀取中；畫面據此顯示「讀取中」而不是「未定級」。
  bool get rankLoading => _rankLoading;

  /// 牌位讀不到（限流、連線失敗或 Riot 不提供）；畫面顯示「無法取得牌位」而不是「未定級」。
  bool get rankFailed => _rankFailed;

  /// 讀取失敗的場次數（可以用 [retryFailed] 重試）。
  int get failedCount => _entries.where((e) => e.failed).length;

  /// 焦點玩家的 MMR 原始資料（歷史最高、本幕戰績用）；讀不到時為 null。
  Map<String, dynamic>? get mmr => _mmr;
  List<int> get recentRr => _rr.values.take(5).toList();
  MatchDetail? detail(String matchId) => _details[matchId];

  /// 目前資料屬於哪個帳號（puuid）；換帳號時頁面據此重新載入。
  String? get loadedFor => _loadedFor;

  Future<void> loadFirstPage() async {
    // 每次重新載入換一個世代；舊世代還在進行的請求，結果一律丟棄。
    final gen = ++_generation;
    _entries.clear();
    _details.clear();
    _rr.clear();
    _rrSeen.clear();
    _rrDone = false;
    _mmr = null;
    _rank = null;
    _rankLoading = false;
    _rankFailed = false;
    _total = 0;
    _error = null;
    final s = _session();
    if (s == null) return;
    _loadedFor = s.puuid;
    await _guarded(gen, () async {
      // 牌位只是頁首資訊：和列表同時讀、各自顯示；失敗（非登入過期）時留空，不阻擋列表。
      final profile = _loadProfile(s, gen);
      await _loadPage(s, 0, gen);
      if (await profile case final e?) throw e;
    });
  }

  Future<void> loadMore() async {
    if (_isLoading || !hasMore) return;
    final s = _session();
    if (s == null) return;
    final gen = _generation;
    var reload = false;
    await _guarded(
        gen, () async => reload = !await _loadPage(s, _entries.length, gen));
    // 新場次太多、和目前的列表接不起來：整個重讀。
    if (reload && gen == _generation) await loadFirstPage();
  }

  /// [withRiotRetry]，但 [gen] 已經過期（離開頁面或重新載入）時不送出請求。
  Future<T> _retry<T>(int gen, Future<T> Function() call) => withRiotRetry(() {
        if (gen != _generation) throw const _Stale();
        return call();
      }, delay: _delay);

  Future<T> _optional<T>(Future<T> Function() call, T fallback) async {
    try {
      return await call();
    } on RiotApiException catch (e) {
      if (_isAuthError(e)) rethrow;
      debugPrint('牌位資料取得失敗：${e.message}');
      return fallback;
    }
  }

  /// 讀焦點玩家的 MMR；不丟出例外，登入失效時回傳該例外交給呼叫端處理。
  Future<RiotApiException?> _loadProfile(RiotSession s, int gen) async {
    _rankLoading = true;
    try {
      final mmr = await _optional<Map<String, dynamic>?>(
          () =>
              _retry(gen, () => _client.fetchMmrJson(s, focusPuuid ?? s.puuid)),
          null);
      if (gen != _generation) return null;
      _mmr = mmr;
      _rank = mmr == null ? null : mapRank(mmr);
      _rankFailed = mmr == null;
      return null;
    } on RiotApiException catch (e) {
      return e;
    } catch (e) {
      debugPrint('牌位解析失敗：${e.runtimeType}');
      if (gen == _generation) _rankFailed = true;
      return null;
    } finally {
      if (gen == _generation) {
        _rankLoading = false;
        notifyListeners();
      }
    }
  }

  /// 補讀競技更新，直到這一頁的競技場次都有 RR（或 Riot 沒有更多）；最多讀 3 批。
  Future<void> _ensureRr(RiotSession s, List<MatchRef> refs, int gen) async {
    for (var i = 0; i < 3 && !_rrDone; i++) {
      final missing = refs.any(
          (r) => r.queueId == 'competitive' && !_rrSeen.contains(r.matchId));
      if (!missing) return;
      const n = MatchClient.maxUpdatesRange;
      final page = await _optional<(Map<String, int>, List<String>)?>(
          () => _retry(
              gen,
              () =>
                  _client.fetchRrPage(s, _rrSeen.length, n, puuid: focusPuuid)),
          null);
      if (gen != _generation) return;
      if (page == null) {
        _rrDone = true;
        return;
      }
      final (rr, ids) = page;
      _rr.addAll(rr);
      _rrSeen.addAll(ids);
      if (ids.length < n) _rrDone = true;
    }
  }

  RiotSession? _session() {
    final s = _riot.session;
    if (s == null || !_riot.isLoggedIn) {
      _error = notLoggedInMessage;
      notifyListeners();
      return null;
    }
    return s;
  }

  Future<void> _guarded(int gen, Future<void> Function() body) async {
    _isLoading = true;
    notifyListeners();
    try {
      await body();
    } on RiotApiException catch (e) {
      if (gen == _generation) {
        if (_isAuthError(e)) {
          _riot.expire();
          // 讓同一個帳號重新登入後，頁面能再次觸發載入。
          _loadedFor = null;
          _error = expiredMessage;
        } else if (focusPuuid != null && e.statusCode == 403) {
          _error = notProvidedMessage;
        } else {
          _error = e.message;
        }
      }
    } catch (e) {
      debugPrint('對戰紀錄解析失敗：${e.runtimeType}');
      if (gen == _generation) _error = formatErrorMessage;
    } finally {
      if (gen == _generation) _isLoading = false;
      notifyListeners();
    }
  }

  Future<(List<MatchRef>, int)> _fetchRefs(RiotSession s, int start, int gen) =>
      // 網頁上限流回應沒有 CORS 標頭，只會看到「連線失敗」；查看他人時尤其容易遇到，
      // 所以列表與單場都依 AGENTS.md 第 3 節退避重試。
      _retry(gen,
          () => _client.fetchHistory(s, start, pageSize, puuid: focusPuuid));

  /// 回傳 false 代表新場次多到接不上目前的列表，需要整個重讀。
  Future<bool> _loadPage(RiotSession s, int start, int gen) async {
    var (refs, total) = await _fetchRefs(s, start, gen);
    if (gen != _generation) return true;
    final known = {for (final e in _entries) e.ref.matchId};
    var newer = <MatchRef>[];
    // 載入後又打了新場次：舊的位置整個往後移，會拿到已經有的場次。
    if (start > 0 &&
        (total > _total || refs.any((r) => known.contains(r.matchId)))) {
      var joined = false;
      for (var page = 0; page < 3 && !joined; page++) {
        final (head, headTotal) = await _fetchRefs(s, newer.length, gen);
        if (gen != _generation) return true;
        total = headTotal;
        for (final r in head) {
          if (known.contains(r.matchId)) {
            joined = true;
            break;
          }
          newer.add(r);
        }
        if (head.isEmpty) break;
      }
      if (!joined) return false;
      if (newer.isNotEmpty) {
        final (older, _) = await _fetchRefs(s, start + newer.length, gen);
        if (gen != _generation) return true;
        refs = older;
      }
    }
    _total = total;
    known.addAll([for (final r in newer) r.matchId]);
    final older = [
      for (final r in refs)
        if (known.add(r.matchId)) r
    ];
    final added = [...newer, ...older];
    // 先放骨架卡片，每讀完一場就換上，不用等整頁（一頁 20 場）都讀完才顯示。
    final base = _entries.length;
    _entries
      ..addAll([for (final r in older) MatchEntry(ref: r)])
      ..insertAll(0, [for (final r in newer) MatchEntry(ref: r)]);
    notifyListeners();
    final (fetched, authError) = await _fillDetails(s, gen, [
      for (var i = 0; i < newer.length; i++) i,
      for (var i = 0; i < older.length; i++) newer.length + base + i,
    ]);
    if (gen != _generation) return true;
    if (authError != null) {
      // 還沒讀到的場次不留骨架。
      final ids = {for (final r in added) r.matchId};
      _entries.removeWhere((e) => ids.contains(e.ref.matchId));
      throw authError;
    }

    await _finishDetails(s, gen, fetched, 0, _entries.length);
    if (gen != _generation) return true;

    // 每場 RR 最後補上：列表已經可以看，RR 讀到後再填進卡片。
    await _ensureNewRr(s, newer, gen);
    if (gen != _generation) return true;
    await _ensureRr(s, older, gen);
    if (gen != _generation) return true;
    _refresh(0, _entries.length);
    return true;
  }

  /// 新場次的 RR 在競技更新的最前面，要另外讀；排在舊的前面（近期 RR 用）。
  /// 一路讀到接上已讀過的更新（或新場次都有了），`_rrSeen` 才能繼續當分頁起點。
  Future<void> _ensureNewRr(RiotSession s, List<MatchRef> refs, int gen) async {
    final wanted = {
      for (final r in refs)
        if (r.queueId == 'competitive') r.matchId
    };
    if (wanted.isEmpty) return;
    const n = MatchClient.maxUpdatesRange;
    final fresh = <String, int>{};
    final freshIds = <String>[];
    var contiguous = false;
    // 一次最多補 3 頁對戰紀錄的新場次，多讀一批接回舊的位置。
    for (var i = 0; i < 4 && !contiguous; i++) {
      final page = await _optional<(Map<String, int>, List<String>)?>(
          () => _retry(
              gen, () => _client.fetchRrPage(s, i * n, n, puuid: focusPuuid)),
          null);
      if (gen != _generation) return;
      if (page == null) break;
      final (rr, ids) = page;
      fresh.addAll(rr);
      freshIds.addAll(ids);
      contiguous = ids.length < n ||
          (_rrSeen.isEmpty
              ? freshIds.toSet().containsAll(wanted)
              : ids.any(_rrSeen.contains));
    }
    final merged = {...fresh};
    for (final e in _rr.entries) {
      merged.putIfAbsent(e.key, () => e.value);
    }
    _rr
      ..clear()
      ..addAll(merged);
    if (contiguous) _rrSeen.addAll(freshIds);
  }

  /// 重新讀取失敗的場次（限流或連線失敗後，使用者按「重試」）。
  Future<void> retryFailed() async {
    if (_isLoading) return;
    final s = _session();
    if (s == null) return;
    final gen = _generation;
    final indices = [
      for (var i = 0; i < _entries.length; i++)
        if (_entries[i].failed) i,
    ];
    if (indices.isEmpty) return;
    _error = null;
    for (final i in indices) {
      _entries[i] = MatchEntry(ref: _entries[i].ref);
    }
    await _guarded(gen, () async {
      final (fetched, authError) = await _fillDetails(s, gen, indices);
      if (gen != _generation) return;
      if (authError != null) throw authError;
      await _finishDetails(s, gen, fetched, 0, _entries.length);
    });
  }

  /// 讀 [indices] 這些列的對戰詳情，每讀完一場就換上；回傳讀到的詳情與登入失效的例外。
  Future<(Map<String, MatchDetail>, RiotApiException?)> _fillDetails(
      RiotSession s, int gen, List<int> indices) async {
    final fetched = <String, MatchDetail>{};
    RiotApiException? authError;
    var next = 0;

    void put(int i, MatchEntry e) {
      if (gen != _generation || i >= _entries.length) return;
      _entries[i] = e;
      notifyListeners();
    }

    // 固定數量的 worker 從佇列取場次，同時最多 maxConcurrent 個請求。
    Future<void> worker() async {
      while (next < indices.length && authError == null && gen == _generation) {
        final i = indices[next++];
        final ref = _entries[i].ref;
        try {
          final json =
              await _retry(gen, () => cache.json(s, ref.matchId, _client));
          final d = mapMatchDetail(json, focusPuuid ?? s.puuid,
              selfPuuid: s.puuid, rrChange: _rr[ref.matchId]);
          fetched[ref.matchId] = d;
          put(i, MatchEntry(ref: ref, detail: d));
        } on RiotApiException catch (e) {
          if (_isAuthError(e)) authError = e;
          put(i, MatchEntry(ref: ref, failed: true));
        } catch (e) {
          debugPrint('對戰詳情解析失敗：${e.runtimeType}');
          put(i, MatchEntry(ref: ref, failed: true));
        }
      }
    }

    final workers =
        indices.length < maxConcurrent ? indices.length : maxConcurrent;
    await Future.wait([for (var w = 0; w < workers; w++) worker()]);
    return (fetched, authError);
  }

  /// 補上名稱、存進 [_details]、套回列表並通知 [onDetails]。
  Future<void> _finishDetails(RiotSession s, int gen,
      Map<String, MatchDetail> fetched, int base, int count) async {
    // 實測 match-details 沒有名稱：整頁的未知玩家一次向 name-service 查詢。
    final unnamed = {
      for (final d in fetched.values)
        for (final p in d.teams.values.expand((t) => t))
          if (p.riotId == unknownPlayerName) p.puuid,
    };
    if (gen != _generation) return;
    final names = await _optional(
        () => _client.fetchNames(s, unnamed), <String, String>{});
    if (gen != _generation) return;
    if (names.isNotEmpty) fetched.updateAll((_, d) => applyNames(d, names));
    _details.addAll(fetched);
    _refresh(base, count);
    if (fetched.isNotEmpty) onDetails?.call(fetched.values);
    notifyListeners();
  }

  /// 把 [_details]（已補名稱）與已讀到的 RR 套回這一頁的列表。
  void _refresh(int base, int count) {
    for (var i = base; i < base + count && i < _entries.length; i++) {
      final e = _entries[i];
      var d = _details[e.ref.matchId];
      if (d == null) continue;
      final rr = _rr[e.ref.matchId];
      if (rr != null && d.summary.rrChange != rr) {
        d = MatchDetail(
            summary: d.summary.withRr(rr),
            teams: d.teams,
            rounds: d.rounds,
            kills: d.kills);
        _details[e.ref.matchId] = d;
      }
      _entries[i] = MatchEntry(ref: e.ref, detail: d);
    }
  }
}

/// 這次載入已經作廢。
class _Stale implements Exception {
  const _Stale();
}

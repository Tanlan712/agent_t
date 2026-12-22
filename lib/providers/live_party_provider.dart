import 'dart:async';

import 'package:flutter/foundation.dart';

import '../logic/live_mapper.dart';
import '../models/live_models.dart';
import '../models/riot_session.dart';
import '../services/live_client.dart';
import '../services/match_client.dart';
import '../services/riot_client.dart';
import 'riot_provider.dart';

/// [offline]：遊戲沒開；[noParty]：遊戲有開但不在大廳（或無法判斷遊戲有沒有開）。
enum LiveStatus { idle, loading, ready, noParty, offline, error, loggedOut }

/// 目前所在的階段；優先順序：對局 > 選角 > 隊伍。
enum LivePhase { party, pregame, inGame }

/// 即時對局：頁面開著時定期讀取（只有 GET），依序判斷對局、選角、隊伍三個階段。
class LivePartyProvider with ChangeNotifier {
  static const expiredMessage = '登入已過期，請重新登入';

  final LiveClient _live;
  final MatchClient _match;
  final RiotProvider _riot;

  /// AGENTS.md：即時對局的輪詢間隔至少 5 秒。
  final Duration interval;
  final Timer Function(Duration, void Function(Timer)) _periodic;
  final DateTime Function() _now;

  LiveParty? _party;
  LiveMatch? _liveMatch;
  LivePregame? _pregame;

  /// 造型：每場對局只讀一次（matchId → puuid → 武器 → 造型）。
  String? _skinsFor;
  Map<String, Map<String, String>> _skins = const {};
  DateTime? _pregameFetchedAt;
  LivePhase _phase = LivePhase.party;
  LiveStatus _status = LiveStatus.idle;
  String? _error;
  final Map<String, String> _names = {};

  /// name-service 已經查過的玩家（查過仍沒有名稱的顯示為未知玩家）。
  final Set<String> _namesAsked = {};

  /// 遊戲狀態端點讀不到（例如被瀏覽器擋下）時改回逐一試對局、選角、隊伍。
  bool _sessionUnavailable = false;

  Timer? _timer;
  bool _busy = false;

  /// [reset] 時遞增；之前送出的請求回來後丟棄。
  int _generation = 0;
  bool _disposed = false;

  LivePartyProvider(this._live, this._match, this._riot,
      {this.interval = const Duration(seconds: 10),
      Timer Function(Duration, void Function(Timer))? periodic,
      DateTime Function() now = DateTime.now})
      : assert(interval >= const Duration(seconds: 5)),
        _periodic = periodic ?? Timer.periodic,
        _now = now;

  LiveParty? get party => _party;
  LiveMatch? get match => _liveMatch;
  LivePregame? get pregame => _pregame;

  /// 玩家的武器 ID → 造型 ID；還沒讀到或沒有資料時為 null。
  Map<String, String>? skins(String puuid) => _skins[puuid];

  /// 讀到選角資料的時間；畫面用來倒數剩餘時間。
  DateTime? get pregameFetchedAt => _pregameFetchedAt;
  LivePhase get phase => _phase;
  LiveStatus get status => _status;
  String? get error => _error;

  /// 成員的 Riot ID；還沒查到時為 null。
  String? name(String puuid) => _names[puuid];

  /// 查過 name-service 但沒有名稱。
  bool nameMissing(String puuid) =>
      !_names.containsKey(puuid) && _namesAsked.contains(puuid);

  /// 立即更新一次，之後每 [interval] 更新。
  void start() {
    _timer?.cancel();
    _timer = _periodic(interval, (_) => refresh());
    refresh();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// 換帳號、登出或重新登入：停止輪詢並清掉所有畫面資料。
  void reset() {
    stop();
    _generation++;
    _busy = false;
    _clear();
    _phase = LivePhase.party;
    _status = LiveStatus.idle;
    _error = null;
    notifyListeners();
  }

  void _clear() {
    _party = null;
    _liveMatch = null;
    _pregame = null;
    _pregameFetchedAt = null;
    _skinsFor = null;
    _skins = const {};
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  Future<void> refresh() async {
    if (_busy || _disposed) return;
    final s = _riot.session;
    if (s == null || !_riot.isLoggedIn) {
      stop();
      _clear();
      _status = LiveStatus.loggedOut;
      // token 時間到了不會有人通知：讓登入狀態更新，畫面才會換成登入提示。
      if (s != null) {
        _error = expiredMessage;
        _riot.expire();
      }
      notifyListeners();
      return;
    }
    final gen = _generation;
    bool stale() => _disposed || gen != _generation;
    _busy = true;
    if (_status == LiveStatus.idle) {
      _status = LiveStatus.loading;
      notifyListeners();
    }
    try {
      _names[s.puuid] = '${s.gameName}#${s.tagLine}';
      // 先問遊戲狀態：遊戲沒開時只送這一個請求，在大廳時不用再試對局與選角。
      String? loop = '';
      if (!_sessionUnavailable) {
        try {
          loop = await _live.fetchLoopState(s);
        } on RiotApiException catch (e) {
          if (e.statusCode == 401) rethrow;
          _sessionUnavailable = true;
          loop = '';
        }
        if (stale()) return;
      }
      if (loop == null) {
        _liveMatch = null;
        _pregame = null;
        _party = null;
        _phase = LivePhase.party;
        _status = LiveStatus.offline;
        _error = null;
        return;
      }
      final skipCore = loop == 'MENUS' || loop == 'PREGAME';
      final skipPregame = loop == 'MENUS';
      // 對局中：顯示即時對戰（使用者決定，AGENTS.md 第 2 節）。
      final coreId = skipCore ? null : await _live.fetchCoreMatchId(s);
      if (stale()) return;
      if (coreId != null) {
        final match =
            mapCoreGame(await _live.fetchCoreMatch(s, coreId), s.puuid);
        if (stale()) return;
        await _fillNames(s, match.players.map((p) => p.puuid));
        if (stale()) return;
        await _loadSkins(s, coreId);
        if (stale()) return;
        _liveMatch = match;
        _pregame = null;
        _phase = LivePhase.inGame;
        _status = LiveStatus.ready;
        _error = null;
        return;
      }
      _liveMatch = null;
      _pregame = null;
      final preId = skipPregame ? null : await _live.fetchPregameMatchId(s);
      if (stale()) return;
      if (preId != null) {
        final pre =
            mapPregame(await _live.fetchPregameMatch(s, preId), s.puuid);
        if (stale()) return;
        await _fillNames(s, pre.allies.map((a) => a.puuid));
        if (stale()) return;
        _pregame = pre;
        _pregameFetchedAt = _now();
        _phase = LivePhase.pregame;
        _status = LiveStatus.ready;
        _error = null;
        return;
      }
      _phase = LivePhase.party;
      final id = await _live.fetchPartyId(s);
      if (stale()) return;
      if (id == null) {
        _party = null;
        _status = LiveStatus.noParty;
        _error = null;
        return;
      }
      final party = mapParty(await _live.fetchParty(s, id), s.puuid);
      if (stale()) return;
      await _fillNames(s, party.members.map((m) => m.puuid));
      if (stale()) return;
      _party = party;
      _status = LiveStatus.ready;
      _error = null;
    } on RiotApiException catch (e) {
      if (stale()) return;
      if (e.statusCode == 401) {
        stop();
        _clear();
        _status = LiveStatus.loggedOut;
        _error = expiredMessage;
        // 放最後：通知後頁面可能立刻 [reset]。
        _riot.expire();
      } else {
        _status = LiveStatus.error;
        _error = e.message;
      }
    } finally {
      if (gen == _generation) _busy = false;
      notifyListeners();
    }
  }

  /// 使用者決定（2026-10-21，AGENTS.md 第 2 節）：隱藏名稱的成員也查詢並顯示。
  /// 失敗時下一輪再試。
  Future<void> _fillNames(RiotSession s, Iterable<String> puuids) async {
    final ids = [
      for (final p in puuids)
        if (!_names.containsKey(p)) p,
    ];
    if (ids.isEmpty) return;
    try {
      _names.addAll(await _match.fetchNames(s, ids));
      _namesAsked.addAll(ids);
    } on RiotApiException catch (e) {
      if (e.statusCode == 401) rethrow;
    }
  }

  /// 造型只是補充資訊：失敗（401 以外）時下一輪再試，不影響對局畫面。
  Future<void> _loadSkins(RiotSession s, String matchId) async {
    if (_skinsFor == matchId) return;
    try {
      _skins = mapLoadouts(await _live.fetchCoreLoadouts(s, matchId));
      _skinsFor = matchId;
    } on RiotApiException catch (e) {
      if (e.statusCode == 401) rethrow;
    }
  }
}

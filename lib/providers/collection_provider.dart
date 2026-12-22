import 'package:flutter/foundation.dart';

import '../services/riot_client.dart';
import 'riot_provider.dart';
import 'riot_retry.dart';

/// 自己擁有的收藏（只讀 GET）：登入期間快取在記憶體，登出或換帳號時清空。
class CollectionProvider with ChangeNotifier {
  static const types = [
    ItemTypes.skinLevel,
    ItemTypes.skinChroma,
    ItemTypes.agent,
    ItemTypes.buddyLevel,
    ItemTypes.spray,
    ItemTypes.playerCard,
    ItemTypes.title,
  ];

  final RiotProvider _riot;
  final RiotClient _client;
  final Future<void> Function(Duration) _delay;
  final int maxConcurrent;

  final Map<String, Set<String>> _owned = {};
  final Map<String, String> _errors = {};
  String? _loadedFor;
  bool _isLoading = false;
  bool _disposed = false;

  /// 換帳號、登出或重新整理時遞增；舊的載入看到不同的 generation 就丟棄結果。
  int _generation = 0;

  CollectionProvider(this._riot, this._client,
      {Future<void> Function(Duration)? delay, this.maxConcurrent = 2})
      : _delay = delay ?? Future<void>.delayed {
    _riot.addListener(_onRiot);
  }

  Map<String, Set<String>> get owned => Map.unmodifiable(_owned);
  Map<String, String> get errors => Map.unmodifiable(_errors);
  bool get isLoading => _isLoading;

  String? get _puuid => _riot.isLoggedIn ? _riot.session?.puuid : null;

  void _onRiot() {
    if ((_loadedFor != null || _isLoading) && _puuid != _loadedFor) _reset();
  }

  /// 清空並作廢進行中的載入。
  void _reset() {
    _generation++;
    _owned.clear();
    _errors.clear();
    _loadedFor = null;
    _isLoading = false;
    _notify();
  }

  /// 已為目前帳號載入過就不重抓（失敗的分類用 [refresh] 重試），避免畫面重建時反覆請求。
  Future<void> load() async {
    final puuid = _puuid;
    final s = _riot.session;
    if (puuid == null || s == null || _isLoading) return;
    if (_loadedFor == puuid) return;
    final gen = ++_generation;
    _isLoading = true;
    _errors.clear();
    _loadedFor = puuid;
    _notify();

    final queue = [...types];
    // 剛同步商店時已經讀過造型等級，不重抓。
    final seed = _riot.takeSkinLevels(puuid);
    if (seed != null) {
      _owned[ItemTypes.skinLevel] = seed;
      queue.remove(ItemTypes.skinLevel);
      _notify();
    }
    Future<void> worker() async {
      while (queue.isNotEmpty && gen == _generation) {
        final type = queue.removeAt(0);
        try {
          final ids = await withRiotRetry(
              () => _client.fetchEntitlements(s, type),
              delay: _delay);
          if (gen != _generation) return;
          _owned[type] = ids;
        } on RiotApiException catch (e) {
          if (gen != _generation) return;
          if (e.isAuthError) {
            // AGENTS.md 第 4 節：授權失敗時立即登出並刪除保存的登入資訊。
            _riot.expire();
            return;
          }
          _errors[type] = e.message;
        } catch (_) {
          if (gen != _generation) return;
          _errors[type] = '取得收藏：回應格式不符';
        }
        _notify();
      }
    }

    try {
      await Future.wait([
        for (var i = 0; i < maxConcurrent && i < types.length; i++) worker(),
      ]);
    } finally {
      if (gen == _generation) {
        _isLoading = false;
        _notify();
      }
    }
  }

  Future<void> refresh() async {
    // 使用者按重新整理：一律向 Riot 重讀。
    final puuid = _puuid;
    if (puuid != null) _riot.takeSkinLevels(puuid);
    _reset();
    await load();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _riot.removeListener(_onRiot);
    super.dispose();
  }
}

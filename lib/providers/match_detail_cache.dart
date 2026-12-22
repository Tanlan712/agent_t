import '../models/riot_session.dart';
import '../services/match_client.dart';

/// 單場詳情原始 JSON 的記憶體快取，由對戰紀錄、最近 5 場與玩家頁共用。
/// 同一場只請求一次；請求進行中又被要求時共用同一個 Future；失敗不快取。
/// 只留最近用到的 [capacity] 場：原始 JSON 很大；預設值放得下一場即時對局
/// （10 人各 10 場加上自己的場次）。
class MatchDetailCache {
  final int capacity;
  MatchDetailCache({this.capacity = 150});

  final Map<String, Future<Map<String, dynamic>>> _entries = {};

  Future<Map<String, dynamic>> json(
      RiotSession s, String matchId, MatchClient client) {
    // 移掉再放回：Map 依插入順序，最前面的就是最久沒用到的。
    final cached = _entries.remove(matchId);
    if (cached != null) return _entries[matchId] = cached;
    final future = client.fetchMatchJson(s, matchId);
    _entries[matchId] = future;
    if (_entries.length > capacity) _entries.remove(_entries.keys.first);
    future.then((_) {}, onError: (Object _) {
      if (identical(_entries[matchId], future)) _entries.remove(matchId);
    });
    return future;
  }

  void clear() => _entries.clear();
}

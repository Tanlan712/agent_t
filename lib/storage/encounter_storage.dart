import 'package:shared_preferences/shared_preferences.dart';

import '../models/encounter.dart';
import 'prefs_json.dart';

/// 自己的 puuid → 對方 puuid → 同場紀錄（由新到舊）。
typedef EncounterBook = Map<String, Map<String, List<Encounter>>>;

class EncounterStorage {
  static const _key = 'encounters_v1';

  /// 所有帳號合計最多幾筆同場紀錄（每筆約 130 字元，共約 1 MB），
  /// 避免多帳號把 localStorage（約 5 MB）塞滿。
  static const maxRecords = 6000;

  final SharedPreferences _prefs;

  EncounterStorage(this._prefs);

  EncounterBook load() => readPrefsJson(
        _prefs,
        _key,
        (json) => {
          for (final self in (json as Map<String, dynamic>).entries)
            self.key: {
              for (final p in (self.value as Map<String, dynamic>).entries)
                p.key: [
                  for (final e in p.value as List<dynamic>)
                    Encounter.fromJson(e as Map<String, dynamic>)
                ],
            },
        },
        <String, Map<String, List<Encounter>>>{},
      );

  /// 超過 [maxRecords] 時會直接從 [book] 移除最久沒遇到的玩家（跨帳號）。
  Future<void> save(EncounterBook book) {
    _trim(book);
    return writePrefsJson(_prefs, _key, {
      for (final self in book.entries)
        self.key: {
          for (final p in self.value.entries)
            p.key: [for (final e in p.value) e.toJson()],
        },
    });
  }

  static void _trim(EncounterBook book) {
    final players = [
      for (final self in book.entries)
        for (final p in self.value.entries)
          (self: self.key, puuid: p.key, list: p.value),
    ];
    var total = players.fold<int>(0, (s, p) => s + p.list.length);
    if (total <= maxRecords) return;
    // 每位玩家的紀錄由新到舊。
    players.sort(
        (a, b) => a.list.first.startTime.compareTo(b.list.first.startTime));
    for (final p in players) {
      if (total <= maxRecords) break;
      book[p.self]!.remove(p.puuid);
      total -= p.list.length;
    }
  }

  Future<void> clear() => _prefs.remove(_key);
}

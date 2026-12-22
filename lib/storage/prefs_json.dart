import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 讀取 [key] 的 JSON；不存在或損壞時回傳 [fallback]。
T readPrefsJson<T>(
  SharedPreferences prefs,
  String key,
  T Function(Object? json) parse,
  T fallback,
) {
  final raw = prefs.getString(key);
  if (raw == null) return fallback;
  try {
    return parse(jsonDecode(raw));
  } catch (e) {
    debugPrint('$key 資料損壞，改用預設值：$e');
    return fallback;
  }
}

/// 還原備份後要重新開啟 App；在那之前不讓記憶體裡的舊資料寫回蓋掉。
final _frozen = Expando<bool>();

void freezePrefsWrites(SharedPreferences prefs) => _frozen[prefs] = true;

/// 寫入失敗（例如瀏覽器的 localStorage 已滿）只回傳 false，
/// 不讓登入、同步等流程跟著失敗。
Future<bool> writePrefsJson(
    SharedPreferences prefs, String key, Object json) async {
  if (_frozen[prefs] ?? false) return false;
  try {
    return await prefs.setString(key, jsonEncode(json));
  } catch (e) {
    debugPrint('$key 寫入失敗：${e.runtimeType}');
    return false;
  }
}

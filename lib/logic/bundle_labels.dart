/// 組合包列表的顯示名稱（uuid → 名稱）。valorant-api 有同名的組合包
/// （例如兩個「RGX 11z Pro」），同名時依遊戲資源路徑裡的期數標上編號。
Map<String, String> bundleLabels(List<Map<String, dynamic>> bundles) {
  final byName = <String, List<Map<String, dynamic>>>{};
  for (final b in bundles) {
    (byName[b['displayName'] as String] ??= []).add(b);
  }
  final labels = <String, String>{};
  for (final MapEntry(key: name, value: group) in byName.entries) {
    if (group.length == 1) {
      labels[group.first['uuid'] as String] = name;
      continue;
    }
    final volumes = [for (final b in group) _volume(b['assetPath'] as String?)];
    // 路徑看不出不同期數時，照清單順序編號。
    final distinct = volumes.toSet().length == group.length;
    for (var i = 0; i < group.length; i++) {
      labels[group[i]['uuid'] as String] =
          '$name ${distinct ? volumes[i] : i + 1}';
    }
  }
  return labels;
}

/// `…_Afterglow3_ThemeBundle…` → 3；沒有數字是第 1 期。
int _volume(String? assetPath) {
  final m = RegExp(r'(\d+)_?ThemeBundle').firstMatch(assetPath ?? '');
  return m == null ? 1 : int.parse(m.group(1)!);
}

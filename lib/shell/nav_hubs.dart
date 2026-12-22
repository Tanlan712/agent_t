import 'package:flutter/material.dart';

import 'nav_items.dart';

/// K Avaritia 的五個主分頁：每個分頁包含幾個既有頁面，頁面本身用次分頁切換。
/// 錢包與設定不屬於任何分頁，由頂部的 VP 餘額與齒輪開啟。
class NavHub {
  final String id;
  final String label;
  final IconData icon;
  final List<String> routes;

  const NavHub(this.id, this.label, this.icon, this.routes);
}

const navHubs = [
  NavHub('shop', '商店', Icons.storefront, ['/', '/wishlist']),
  NavHub('matches', '戰績', Icons.history, ['/matches', '/players']),
  NavHub('live', '即時', Icons.sensors, ['/live']),
  NavHub('collection', '收藏', Icons.collections_bookmark,
      ['/collection', '/progress']),
  NavHub('database', '圖鑑', Icons.menu_book, [
    '/agents',
    '/weapons',
    '/maps',
    '/bundles',
    '/gamemodes',
    '/playercards',
  ]),
];

/// 目前頁面所在的分頁；錢包、設定回傳 null。
NavHub? hubOf(String route) {
  final r = canonicalRoute(route);
  for (final h in navHubs) {
    if (h.routes.contains(r)) return h;
  }
  return null;
}

/// 分頁裡實際有的頁面（略過關閉中的），順序跟著使用者自訂的選單順序 [items]。
List<NavItem> hubItems(NavHub hub, List<NavItem> items) =>
    items.where((n) => hub.routes.contains(n.route)).toList();

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/riot_provider.dart';
import '../../theme/app_fonts.dart';
import '../../theme/app_palette.dart';
import '../../theme/web_bold.dart';
import '../nav_hubs.dart';
import '../nav_items.dart';

/// 分頁與次分頁共用的一格：選中時字色加深、邊緣一條 3px 主色線。
class _HubTab extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;

  /// 線畫在上緣（手機底部導覽）或下緣。
  final bool lineOnTop;
  final VoidCallback onTap;

  const _HubTab({
    super.key,
    required this.label,
    this.icon,
    required this.selected,
    this.lineOnTop = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = selected ? p.text : p.muted;
    final still = MediaQuery.disableAnimationsOf(context);
    final line =
        BorderSide(color: selected ? p.primary : Colors.transparent, width: 3);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        hoverDuration: still ? Duration.zero : null,
        splashFactory: still ? NoSplash.splashFactory : null,
        child: Container(
          key: selected ? const ValueKey('nav-indicator') : null,
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          padding: EdgeInsets.symmetric(horizontal: lineOnTop ? 2 : 16),
          decoration: BoxDecoration(
              border: lineOnTop ? Border(top: line) : Border(bottom: line)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: selected ? p.primary : p.muted),
                const SizedBox(height: 2),
              ],
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  // 小字的中文粗體在網頁版會糊成一團，用顏色與線條標示選取。
                  style: TextStyle(
                      fontSize: lineOnTop ? 12 : 14,
                      color: color,
                      fontWeight: FontWeight.w500)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 品牌：主色方塊加壓縮粗體字。
class HubBrand extends StatelessWidget {
  final String brand;

  const HubBrand({super.key, required this.brand});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 14, height: 14, color: p.primary),
      const SizedBox(width: 8),
      Text(brand.toUpperCase(),
          style: AppFonts.numerals(TextStyle(
              fontSize: 22, color: p.text, fontWeight: FontWeight.w700))),
    ]);
  }
}

/// 頂部右側：VP 餘額（開錢包；沒有餘額時是錢包圖示）與設定。
class HubActions extends StatelessWidget {
  final String currentRoute;
  final ValueChanged<NavItem> onSelect;

  const HubActions(
      {super.key, required this.currentRoute, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final vp = context.select<RiotProvider, int?>((r) => r.wallet?.vp);
    NavItem item(String route) => navItems.firstWhere((n) => n.route == route);
    Color tint(String route) =>
        canonicalRoute(currentRoute) == route ? p.primary : p.muted;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (vp == null)
        IconButton(
          key: const ValueKey('hub-wallet'),
          tooltip: '錢包紀錄',
          icon: Icon(Icons.account_balance_wallet, color: tint('/wallet')),
          onPressed: () => onSelect(item('/wallet')),
        )
      else
        Tooltip(
          message: '錢包紀錄',
          child: OutlinedButton(
            key: const ValueKey('hub-wallet'),
            style: OutlinedButton.styleFrom(
                minimumSize: const Size(44, 40),
                padding: const EdgeInsets.symmetric(horizontal: 10)),
            onPressed: () => onSelect(item('/wallet')),
            child: Text('${groupDigits(vp)} VP',
                style: AppFonts.numerals(TextStyle(
                    fontSize: 17,
                    color: canonicalRoute(currentRoute) == '/wallet'
                        ? p.primary
                        : p.text,
                    fontWeight: FontWeight.w700))),
          ),
        ),
      IconButton(
        key: const ValueKey('hub-settings'),
        tooltip: '設定',
        icon: Icon(Icons.settings, color: tint('/settings')),
        onPressed: () => onSelect(item('/settings')),
      ),
    ]);
  }
}

/// 千分位。
String groupDigits(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

/// 平板與桌面的頂部導覽：品牌、五個分頁、VP 與設定、Riot 狀態。
class HubTopNav extends StatelessWidget {
  final String currentRoute;
  final ValueChanged<NavItem> onSelect;
  final String brand;
  final List<NavItem> items;
  final Widget? trailing;

  const HubTopNav({
    super.key,
    required this.currentRoute,
    required this.onSelect,
    required this.brand,
    required this.items,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final current = hubOf(currentRoute);
    return Material(
      color: p.surface,
      child: Container(
        key: const ValueKey('hub-top-nav'),
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration:
            BoxDecoration(border: Border(bottom: BorderSide(color: p.outline))),
        child: Row(children: [
          HubBrand(brand: brand),
          const SizedBox(width: 20),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final h in navHubs)
                    _HubTab(
                      key: ValueKey('hub-${h.id}'),
                      label: h.label,
                      selected: h == current,
                      onTap: () => onSelect(hubItems(h, items).first),
                    ),
                ],
              ),
            ),
          ),
          HubActions(currentRoute: currentRoute, onSelect: onSelect),
          if (trailing != null) trailing!,
        ]),
      ),
    );
  }
}

/// 手機的底部導覽：五個分頁；在錢包、設定頁時沒有選中的分頁。
class HubBottomNav extends StatelessWidget {
  final String currentRoute;
  final ValueChanged<NavItem> onSelect;
  final List<NavItem> items;

  const HubBottomNav({
    super.key,
    required this.currentRoute,
    required this.onSelect,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final current = hubOf(currentRoute);
    return Material(
      color: p.surface,
      child: DecoratedBox(
        decoration:
            BoxDecoration(border: Border(top: BorderSide(color: p.outline))),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 60,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final h in navHubs)
                  Expanded(
                    child: _HubTab(
                      key: ValueKey('hub-${h.id}'),
                      label: h.label,
                      icon: h.icon,
                      selected: h == current,
                      lineOnTop: true,
                      onTap: () => onSelect(hubItems(h, items).first),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 頁首的次分頁（例如 對戰紀錄｜遇過的玩家），取代頁面標題；放不下時可左右滑動。
class HubSubTabs extends StatelessWidget {
  final String currentRoute;
  final ValueChanged<NavItem> onSelect;
  final List<NavItem> items;
  final List<Widget> actions;

  const HubSubTabs({
    super.key,
    required this.currentRoute,
    required this.onSelect,
    required this.items,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final selected = canonicalRoute(currentRoute);
    return DecoratedBox(
      key: const ValueKey('hub-subtabs'),
      decoration:
          BoxDecoration(border: Border(bottom: BorderSide(color: p.outline))),
      child: Row(children: [
        Expanded(
          child: Material(
            type: MaterialType.transparency,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final n in items)
                  _HubTab(
                    key: ValueKey('nav-${n.route}'),
                    label: n.label,
                    selected: n.route == selected,
                    onTap: () => onSelect(n),
                  ),
              ]),
            ),
          ),
        ),
        ...actions,
      ]),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/riot_provider.dart';
import '../../theme/app_fonts.dart';
import '../../theme/app_palette.dart';
import '../nav_hubs.dart';
import '../nav_items.dart';

/// 分頁與次分頁共用的一格：選中時字色加深、邊緣一條主色線。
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
    final line = BorderSide(
        color: selected ? p.primary : Colors.transparent,
        width: lineOnTop ? 3 : 2);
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

/// 品牌：主色方塊加名稱。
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
              fontSize: 20, color: p.text, fontWeight: FontWeight.w500))),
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
                    fontSize: 16,
                    color: canonicalRoute(currentRoute) == '/wallet'
                        ? p.primary
                        : p.text,
                    fontWeight: FontWeight.w500))),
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

/// 平板與桌面的側邊導覽：五個分頁與帳號兩項。
/// 1024 以上顯示名稱（200 寬），以下只留圖示（64 寬，名稱放在提示）。
class HubSideNav extends StatelessWidget {
  final String currentRoute;
  final ValueChanged<NavItem> onSelect;
  final String brand;
  final List<NavItem> items;
  final bool extended;
  final Widget? footer;

  const HubSideNav({
    super.key,
    required this.currentRoute,
    required this.onSelect,
    required this.brand,
    required this.items,
    required this.extended,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final current = hubOf(currentRoute);
    final route = canonicalRoute(currentRoute);
    final vp = context.select<RiotProvider, int?>((r) => r.wallet?.vp);
    NavItem item(String r) => navItems.firstWhere((n) => n.route == r);
    return Material(
      color: p.surface,
      child: Container(
        key: const ValueKey('hub-side-nav'),
        width: extended ? 200 : 64,
        decoration:
            BoxDecoration(border: Border(right: BorderSide(color: p.outline))),
        child: SafeArea(
          right: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text(extended ? brand.toUpperCase() : brand[0],
                      style: AppFonts.numerals(TextStyle(
                          fontSize: 20,
                          color: p.text,
                          fontWeight: FontWeight.w500))),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    for (final h in navHubs)
                      _SideTile(
                        key: ValueKey('hub-${h.id}'),
                        label: h.label,
                        icon: h.icon,
                        selected: h == current,
                        extended: extended,
                        onTap: () => onSelect(hubItems(h, items).first),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Divider(height: 1, color: p.outline),
                    ),
                    _SideTile(
                      key: const ValueKey('hub-wallet'),
                      label: '錢包',
                      icon: Icons.account_balance_wallet,
                      trailing: vp == null ? null : groupDigits(vp),
                      selected: route == '/wallet',
                      extended: extended,
                      onTap: () => onSelect(item('/wallet')),
                    ),
                    _SideTile(
                      key: const ValueKey('hub-settings'),
                      label: '設定',
                      icon: Icons.settings,
                      selected: route == '/settings',
                      extended: extended,
                      onTap: () => onSelect(item('/settings')),
                    ),
                  ],
                ),
              ),
              if (footer != null) footer!,
            ],
          ),
        ),
      ),
    );
  }
}

/// 側欄的一列：目前頁面用 surfaceHigh 底加左側 3px 主色直條。
class _SideTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final String? trailing;
  final bool selected;
  final bool extended;
  final VoidCallback onTap;

  const _SideTile({
    super.key,
    required this.label,
    required this.icon,
    this.trailing,
    required this.selected,
    required this.extended,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = selected ? p.text : p.muted;
    const radius = BorderRadius.all(Radius.circular(4));
    Widget tile = Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? p.surfaceHigh : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: SizedBox(
            height: 44,
            child: Row(children: [
              const SizedBox(width: 4),
              Container(
                  key: selected ? const ValueKey('nav-indicator') : null,
                  width: 3,
                  height: 24,
                  color: selected ? p.primary : Colors.transparent),
              SizedBox(width: extended ? 8 : 6),
              Icon(icon, size: 20, color: color),
              if (extended) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(color: color, fontWeight: FontWeight.w500)),
                ),
                if (trailing != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(trailing!,
                        style: AppFonts.numerals(
                            TextStyle(fontSize: 13, color: p.muted))),
                  ),
              ],
            ]),
          ),
        ),
      ),
    );
    if (!extended) tile = Tooltip(message: label, child: tile);
    return Semantics(button: true, selected: selected, child: tile);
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

/// L 現在線的導覽：只有「回到現在」與「找」。
class NowLineBar extends StatelessWidget {
  final String currentRoute;
  final VoidCallback onNow;
  final VoidCallback onFind;

  const NowLineBar(
      {super.key,
      required this.currentRoute,
      required this.onNow,
      required this.onFind});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final route = canonicalRoute(currentRoute);
    Widget button(Key key, String label, bool selected, VoidCallback onTap) =>
        Expanded(
          child: _HubTab(
              key: key,
              label: label,
              selected: selected,
              lineOnTop: true,
              onTap: onTap),
        );
    return Material(
      color: p.surface,
      child: DecoratedBox(
        decoration:
            BoxDecoration(border: Border(top: BorderSide(color: p.outline))),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 56,
            child:
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              button(const ValueKey('now-back'), '回到現在', route == '/', onNow),
              button(const ValueKey('now-find'), '找', route == '/find', onFind),
            ]),
          ),
        ),
      ),
    );
  }
}

/// L 寬螢幕頁首的兩個入口，和手機底部的兩顆鍵相同。
class NowLineLinks extends StatelessWidget {
  final String currentRoute;
  final VoidCallback onNow;
  final VoidCallback onFind;

  const NowLineLinks(
      {super.key,
      required this.currentRoute,
      required this.onNow,
      required this.onFind});

  @override
  Widget build(BuildContext context) {
    final route = canonicalRoute(currentRoute);
    return Material(
      type: MaterialType.transparency,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _HubTab(
            key: const ValueKey('now-back'),
            label: '現在',
            selected: route == '/',
            onTap: onNow),
        _HubTab(
            key: const ValueKey('now-find'),
            label: '找',
            selected: route == '/find',
            onTap: onFind),
      ]),
    );
  }
}

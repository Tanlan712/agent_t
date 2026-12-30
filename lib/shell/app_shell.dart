import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/riot_provider.dart';
import '../providers/settings_provider.dart';
import '../screens/riot_web_login_page.dart';
import '../services/riot_auth.dart';
import '../theme/app_theme.dart';
import 'layout.dart';
import 'nav_hubs.dart';
import 'nav_items.dart';
import 'nav/bottom_nav.dart';
import 'nav/eva_nav.dart';
import 'nav/hub_nav.dart';
import 'nav/top_nav.dart';
import 'side_nav.dart';
import '../theme/app_fonts.dart';
import '../theme/app_palette.dart';
import '../theme/app_style.dart';
import '../widgets/theme/eva/eva_layer.dart';
import '../theme/theme_ids.dart';
import '../widgets/theme/style_background.dart';
import '../widgets/theme/theme_reveal.dart';
import '../widgets/hud/hud_card.dart' show consoleSheetDecoration;
import '../widgets/hud/page_header.dart';

const appName = 'Agent T';

/// 頂層頁面共用的殼層：依寬度切換抽屜／窄導覽列／展開導覽列，
/// 並把內容置中、限制最大寬度。
class AppShell extends StatelessWidget {
  final String currentRoute;
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget child;

  const AppShell({
    super.key,
    required this.currentRoute,
    required this.title,
    this.subtitle,
    this.actions = const [],
    required this.child,
  });

  void _go(BuildContext context, NavItem item) {
    if (item.route == canonicalRoute(currentRoute)) return;
    // EVA 系列：新頁面播放切頁標題卡（R2）。
    if (context.appStyle.id.isEva) EvaLayer.requestTitleCard(item.route);
    Navigator.pushReplacementNamed(context, item.route);
  }

  void _goHome(BuildContext context) {
    if (context.appStyle.id.isEva) EvaLayer.requestTitleCard('/');
    Navigator.pushNamedAndRemoveUntil(context, '/', (_) => false);
  }

  /// 底部導覽選中的位置；不在常用 4 頁時是「更多」（4）。
  int get _bottomIndex {
    final i = bottomNavRoutes.indexOf(canonicalRoute(currentRoute));
    return i < 0 ? bottomNavRoutes.length : i;
  }

  void _onBottomTap(BuildContext context, int i) {
    if (i < bottomNavRoutes.length) {
      _go(context, navItems.firstWhere((n) => n.route == bottomNavRoutes[i]));
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      isScrollControlled: true,
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      builder: (sheet) => _MoreSheet(
        selectedRoute: canonicalRoute(currentRoute),
        onTap: (item) {
          Navigator.pop(sheet);
          _go(context, item);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final style = context.appStyle;
      final width = constraints.maxWidth;
      final mode = navModeFor(width);
      final maxWidth = style.contentMaxWidth ?? contentMaxWidth;
      final body = _Content(
          key: const ValueKey('shell-content'),
          padding: horizontalPadding(width),
          maxWidth: maxWidth,
          child: child);

      final bottom = mode == NavMode.bottom;
      final console = style.nav == NavLayout.consoleRail;
      void go(NavItem item) => _go(context, item);
      void openFind() =>
          go(const NavItem('/find', '找', Icons.search, NavGroup.shop));
      // 使用者自訂的選單順序，所有風格的導覽共用。
      final nowLine = style.nav == NavLayout.nowLine;
      final ordered = orderedNavItems(context
          .select<SettingsProvider, List<String>>((s) => s.settings.navOrder));
      // K：主分頁裡有多個頁面時，頁首是次分頁；商店首頁由頁面自己畫大倒數。
      final hubs = style.nav == NavLayout.hubTabs;
      final hub = hubs ? hubOf(currentRoute) : null;
      final tabs = hub == null ? const <NavItem>[] : hubItems(hub, ordered);
      final header = _Content(
        padding: horizontalPadding(width),
        maxWidth: maxWidth,
        child: Padding(
          padding:
              EdgeInsets.only(top: bottom ? 12 : 24, bottom: bottom ? 12 : 16),
          child: nowLine && !bottom
              // L 寬螢幕沒有 App 列：導覽、錢包與設定都在頁首同一列。
              ? Row(children: [
                  Expanded(
                      child: canonicalRoute(currentRoute) == '/'
                          ? const Align(
                              alignment: Alignment.centerLeft,
                              child: HubBrand(brand: appName))
                          : PageHeader(
                              title: title,
                              subtitle: subtitle,
                              actions: actions,
                              route: currentRoute)),
                  NowLineLinks(
                      currentRoute: currentRoute,
                      onNow: () => _goHome(context),
                      onFind: openFind),
                  const SizedBox(width: 16),
                  HubActions(currentRoute: currentRoute, onSelect: go),
                ])
              : tabs.length > 1
                  ? HubSubTabs(
                      currentRoute: currentRoute,
                      onSelect: go,
                      items: tabs,
                      actions: actions)
                  : (hubs || nowLine) && canonicalRoute(currentRoute) == '/'
                      ? const SizedBox.shrink()
                      : PageHeader(
                          title: title,
                          subtitle: subtitle,
                          actions: actions,
                          route: currentRoute),
        ),
      );
      final extended = mode == NavMode.extended;
      final top = !bottom && _topLayouts.contains(style.nav);
      final side = !bottom && !top && !nowLine;
      // K 的側欄 1024 以上顯示名稱，600–1023 只留圖示。
      // 所有模式共用同一個樹結構（Scaffold > Row > Expanded > Column > Expanded > NestedScrollView），
      // 只增減導覽欄與標題列；Flex 會從尾端對到同一個 Expanded，
      // 跨斷點與切換風格時內容子樹（捲動位置、頁面狀態）得以保留。
      final scaffold = Scaffold(
        // 手機：上方是品牌與 Riot 狀態，頁面標題改用與網頁版相同的 PageHeader。
        // 返回鍵一律回到首頁（不是上一層）；首頁沒有返回鍵。
        appBar: bottom
            ? AppBar(
                automaticallyImplyLeading: false,
                leading: canonicalRoute(currentRoute) == '/' || hub != null
                    ? null
                    : IconButton(
                        key: const ValueKey('shell-home'),
                        tooltip: '回到首頁',
                        icon: const Icon(Icons.arrow_back),
                        onPressed: () => _goHome(context)),
                title: hubs || nowLine
                    ? const FittedBox(
                        fit: BoxFit.scaleDown, child: HubBrand(brand: appName))
                    : Text(appName,
                        style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                actions: [
                    if (style.id == ThemeStyleId.dashboard)
                      const ThemeRevealToggle(),
                    if (hubs || nowLine)
                      HubActions(currentRoute: currentRoute, onSelect: go),
                    const _RiotStatus(compact: true, appBar: true),
                  ])
            : null,
        drawer: top && style.nav == NavLayout.topHamburger
            ? Drawer(
                // 頁面變多或螢幕較矮時可捲動，不會 overflow。
                child: SingleChildScrollView(
                    child: _NavList(
                        selectedRoute: canonicalRoute(currentRoute),
                        items: ordered,
                        onTap: (item) {
                          Navigator.pop(context);
                          go(item);
                        })))
            : null,
        bottomNavigationBar: nowLine
            ? (bottom
                ? NowLineBar(
                    currentRoute: currentRoute,
                    onNow: () => _goHome(context),
                    onFind: openFind)
                : null)
            : bottom && hubs
                ? HubBottomNav(
                    currentRoute: currentRoute, onSelect: go, items: ordered)
                : bottom
                    ? ThemedBottomNav(
                        bar: NavigationBar(
                          selectedIndex: _bottomIndex,
                          onDestinationSelected: (i) =>
                              _onBottomTap(context, i),
                          destinations: [
                            for (final r in bottomNavRoutes)
                              for (final n
                                  in navItems.where((n) => n.route == r))
                                NavigationDestination(
                                    icon: Icon(n.icon), label: n.label),
                            const NavigationDestination(
                                icon: Icon(Icons.more_horiz), label: '更多'),
                          ],
                        ),
                      )
                    : null,
        body: StyleBackground(
          style: style.id,
          child: Row(
            children: [
              if (side && style.nav == NavLayout.evaColumn)
                EvaNav(
                  currentRoute: currentRoute,
                  extended: extended,
                  style: style.id,
                  items: ordered,
                  onSelect: go,
                  footer: _RiotStatus(compact: !extended),
                )
              else if (side && hubs)
                HubSideNav(
                  currentRoute: currentRoute,
                  onSelect: go,
                  brand: appName,
                  items: ordered,
                  extended: extended,
                  footer: _RiotStatus(compact: !extended),
                )
              else if (side)
                SideNav(
                  currentRoute: currentRoute,
                  // D 終端機一律是窄側欄。
                  extended: extended && style.nav != NavLayout.sideRail,
                  brand: appName,
                  items: ordered,
                  onSelect: go,
                  footer: _RiotStatus(
                      compact: !extended || style.nav == NavLayout.sideRail),
                ),
              if (side &&
                  style.nav != NavLayout.evaColumn &&
                  style.nav != NavLayout.materialDrawer &&
                  style.nav != NavLayout.hubTabs &&
                  style.nav != NavLayout.consoleRail)
                const VerticalDivider(width: 1),
              Expanded(
                // J 控制台：內容放在白色工作台裡（桌面四周留白露出暖灰畫布，手機整片白）。
                // 其他風格也一律有這三層（空的外距與裝飾、不裁切），切換風格時樹結構不變。
                child: Padding(
                  padding: console && side
                      ? const EdgeInsets.fromLTRB(0, 12, 12, 12)
                      : EdgeInsets.zero,
                  child: DecoratedBox(
                    key: const ValueKey('shell-sheet'),
                    decoration: !console
                        ? const BoxDecoration()
                        : side
                            ? consoleSheetDecoration(context.palette)
                            : BoxDecoration(color: context.palette.surface),
                    child: ClipRRect(
                      borderRadius: console && side
                          ? const BorderRadius.all(Radius.circular(24))
                          : BorderRadius.zero,
                      clipBehavior:
                          console && side ? Clip.antiAlias : Clip.none,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (top)
                            TopNav(
                              currentRoute: currentRoute,
                              compact: !extended,
                              layout: style.nav,
                              brand: appName,
                              items: ordered,
                              onSelect: go,
                              trailing: _RiotStatus(
                                  compact: !extended, inline: extended),
                            ),
                          if (!bottom) header,
                          // 一直放在樹中（不需要時是空的），跨斷點時結構不變。
                          const ExpiryBanner(),
                          // 內容一律放在 NestedScrollView 裡（跨斷點時位置不變、狀態保留）；
                          // 手機版的頁首放在捲動區上方，往上捲時跟著內容捲走。
                          Expanded(
                            child: NestedScrollView(
                              headerSliverBuilder: (context, _) => [
                                if (bottom) SliverToBoxAdapter(child: header),
                              ],
                              body: body,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      // EvaLayer 一律存在（只在 EVA 風格啟用），切換風格時頁面狀態保留。
      final layered = EvaLayer(
          currentRoute: currentRoute, enabled: style.id.isEva, child: scaffold);
      // 系統返回鍵：換頁用 pushReplacement，頂層頁面底下沒有路由，
      // 直接返回會關掉 App；改成和左上返回鍵一樣回到首頁，只有首頁才離開。
      final isHome = canonicalRoute(currentRoute) == '/';
      return PopScope(
        canPop: isHome,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          final navigator = Navigator.of(context);
          if (navigator.canPop()) {
            navigator.pop();
          } else {
            _goHome(context);
          }
        },
        child: layered,
      );
    });
  }
}

const _topLayouts = {
  NavLayout.topMinimalMenu,
  NavLayout.topTabs,
  NavLayout.topDropdowns,
  NavLayout.topHamburger,
  NavLayout.topPills,
  NavLayout.glassPills,
};

/// 置中並限制最大寬度的內容區。
class _Content extends StatelessWidget {
  final double padding;
  final double maxWidth;
  final Widget child;

  const _Content(
      {super.key,
      required this.padding,
      required this.maxWidth,
      required this.child});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: padding),
          child: child,
        ),
      ),
    );
  }
}

/// 手機「更多」：依分組列出其餘頁面。
class _MoreSheet extends StatelessWidget {
  final String selectedRoute;
  final void Function(NavItem item) onTap;

  const _MoreSheet({required this.selectedRoute, required this.onTap});

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          child: _NavList(
            selectedRoute: selectedRoute,
            items: [
              for (final n in orderedNavItems(
                  context.select<SettingsProvider, List<String>>(
                      (s) => s.settings.navOrder)))
                if (!bottomNavRoutes.contains(n.route)) n
            ],
            onTap: onTap,
          ),
        ),
      );
}

/// 依分組列出頁面（手機「更多」與 E 的側邊抽屜共用）。
class _NavList extends StatelessWidget {
  final String selectedRoute;
  final List<NavItem> items;
  final void Function(NavItem item) onTap;

  const _NavList(
      {required this.selectedRoute, required this.items, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tiles = <Widget>[];
    NavGroup? group;
    for (final item in items) {
      if (item.group != group) {
        group = item.group;
        tiles.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(navGroupLabels[group]!, style: AppText.label),
        ));
      }
      tiles.add(ListTile(
        leading: Icon(item.icon),
        title: Text(item.label),
        selected: item.route == selectedRoute,
        selectedColor: AppColors.primary,
        selectedTileColor: AppColors.surfaceHigh,
        onTap: () => onTap(item),
      ));
    }
    return Column(mainAxisSize: MainAxisSize.min, children: tiles);
  }
}

/// 導覽底部的 Riot 登入狀態；點擊進入登入頁。
class _RiotStatus extends StatelessWidget {
  final bool compact;

  /// 頂部列寬螢幕：圖示＋名稱的文字按鈕。
  final bool inline;

  /// 手機上方列：不加側欄底部的留白，與返回鍵垂直置中。
  final bool appBar;

  const _RiotStatus(
      {required this.compact, this.inline = false, this.appBar = false});

  @override
  Widget build(BuildContext context) {
    final riot = context.watch<RiotProvider>();
    final session = riot.session;
    final eva = context.appStyle.id.isEva;
    final label = riot.isLoggedIn && session != null
        ? (eva ? '適格者 ${session.displayName} 登錄済' : session.displayName)
        : (eva ? '適格者 未登錄' : '登入 Riot');
    final icon = Icon(
      riot.isLoggedIn ? Icons.verified_user : Icons.login,
      color: riot.isLoggedIn ? AppColors.owned : AppColors.muted,
    );
    void open() => Navigator.pushNamed(context, '/riot-login');

    if (inline && context.appStyle.id == ThemeStyleId.dashboard) {
      // I：白色膠囊＋狀態點（已登入是綠點、未登入是灰點），像「● 1,284 live now」。
      final p = context.palette;
      return Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Material(
          key: const ValueKey('nav-riot'),
          color: p.surface,
          shape: StadiumBorder(side: BorderSide(color: p.outline)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: open,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  key: const ValueKey('riot-status-dot'),
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                      color: riot.isLoggedIn ? p.win : p.muted,
                      shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(riot.isLoggedIn ? '$label・已連線' : label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13,
                          color: p.text,
                          fontWeight: FontWeight.w500)),
                ),
              ]),
            ),
          ),
        ),
      );
    }
    if (inline) {
      return TextButton.icon(
        key: const ValueKey('nav-riot'),
        onPressed: open,
        icon: icon,
        label: Text(label, overflow: TextOverflow.ellipsis),
      );
    }
    if (compact) {
      return Padding(
        padding: EdgeInsets.only(bottom: appBar ? 0 : 12),
        child: IconButton(
          key: const ValueKey('nav-riot'),
          tooltip: label,
          icon: icon,
          onPressed: open,
        ),
      );
    }
    return ListTile(
      key: const ValueKey('nav-riot'),
      leading: icon,
      title: Text(label, overflow: TextOverflow.ellipsis),
      onTap: open,
    );
  }
}

/// 一鍵重新登入：網頁版直接開 Riot 登入頁（Riot 記得使用者時不用輸入密碼，
/// 跳轉後分享或貼上即可），同時切到登入頁；App 直接到登入頁用內嵌登入。
void reloginToRiot(BuildContext context) {
  if (!inAppLoginSupported) {
    launchUrl(Uri.parse(riotLoginUrl), webOnlyWindowName: '_blank');
  }
  Navigator.pushNamed(context, '/riot-login');
}

/// Riot 登入快到期（剩 5 分鐘內）或已過期時的提醒列；每 30 秒重新檢查一次。
class ExpiryBanner extends StatefulWidget {
  const ExpiryBanner({super.key});

  @override
  State<ExpiryBanner> createState() => _ExpiryBannerState();
}

class _ExpiryBannerState extends State<ExpiryBanner> {
  late final Timer _tick =
      Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _tick;
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final riot = context.watch<RiotProvider>();
    if (!riot.expiresSoon && !riot.needsRelogin) return const SizedBox.shrink();
    final minutes = (riot.timeLeft.inSeconds / 60).ceil();
    final message =
        riot.expiresSoon ? 'Riot 登入將在 $minutes 分鐘後過期' : 'Riot 登入已過期';
    if (context.appStyle.id.isEva) return _EvaEmergency(message: message);
    return Container(
      key: const ValueKey('expiry-banner'),
      color: AppColors.surfaceHigh,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Icon(Icons.timer_outlined, size: 18, color: AppColors.wishlistGold),
          const SizedBox(width: 8),
          Expanded(child: Text(message)),
          TextButton(
            onPressed: () => reloginToRiot(context),
            child: const Text('重新登入'),
          ),
        ],
      ),
    );
  }
}

/// EVA 系列的到期提醒：▲ 列框住的 EMERGENCY。
class _EvaEmergency extends StatelessWidget {
  final String message;

  const _EvaEmergency({required this.message});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget triangles() => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 12; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Icon(Icons.change_history, size: 10, color: p.onButton),
              ),
          ],
        );
    return Container(
      key: const ValueKey('eva-emergency'),
      color: p.loss,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ClipRect(child: triangles()),
        Row(children: [
          Text('EMERGENCY',
              style: AppFonts.condensed(TextStyle(
                  fontSize: 18, letterSpacing: 2, color: p.onButton))),
          const SizedBox(width: 12),
          Expanded(
              child: Text(message,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.onButton))),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: p.onButton),
            onPressed: () => reloginToRiot(context),
            child: const Text('重新登入'),
          ),
        ]),
        ClipRect(child: triangles()),
      ]),
    );
  }
}

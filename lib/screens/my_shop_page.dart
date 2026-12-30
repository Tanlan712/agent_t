import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic/bundle_fallback.dart';
import '../logic/shop_time.dart';
import '../logic/wishlist_match.dart';
import '../models/bundle_info.dart';
import '../models/current_shop.dart';
import '../models/riot_session.dart';
import '../providers/catalog_provider.dart';
import '../providers/recent_form_loader.dart';
import '../providers/riot_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/shop_provider.dart';
import '../providers/wishlist_provider.dart';
import '../shell/app_shell.dart';
import '../shell/nav_items.dart' show wishlistEnabled;
import '../shell/responsive_grid.dart';
import '../theme/app_style.dart';
import '../theme/app_theme.dart';
import '../widgets/now_line/now_line_home.dart';
import '../widgets/accessory_store.dart';
import '../widgets/bundle_tile.dart';
import '../widgets/catalog_gate.dart';
import '../widgets/reset_countdown_card.dart';
import '../widgets/combat_stats.dart';
import '../widgets/hud/hud.dart';
import '../widgets/night_market_table.dart';
import '../widgets/shop_hero.dart';
import '../widgets/skin_card.dart';
import '../widgets/skin_tile.dart' show wishlistGold;
import 'details/bundle_detail_page.dart'
    show
        BundleCatalogLoader,
        BundleDetailPage,
        ShopSkinDetailPage,
        sharedBundleCatalog;

/// 商店造型卡片的寬高比。
const _cardAspect = 0.78;

/// 剩餘時間：一天以上顯示天與小時（例如夜市「剩餘 6 天 22 小時」），否則小時與分。
String formatRemaining(Duration d) => d.inDays > 0
    ? '剩餘 ${d.inDays} 天 ${d.inHours % 24} 小時'
    : '剩餘 ${d.inHours} 小時 ${d.inMinutes % 60} 分';

String _compact(Duration d) => '${d.inHours} 小時 ${d.inMinutes % 60} 分';

/// 組合包的剩餘時間：一天以上顯示天與小時。
String bundleRemaining(Duration d) {
  if (d.isNegative) return '已結束，請更新';
  return formatRemaining(d);
}

/// 每日 4 款排成一橫排；寬度不夠時改成可左右滑動，卡片寬度固定。
class _DailyRow extends StatelessWidget {
  final List<Widget> cards;

  const _DailyRow({required this.cards});

  static const _minCard = 150.0;

  /// 全寬時卡片也不超過這個寬度，避免圖片放太大。
  static const _maxCard = 240.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        const gap = gridSpacing;
        final n = cards.length;
        if (c.maxWidth >= n * _minCard + (n - 1) * gap) {
          // 至少按 4 格分寬，少於 4 款時卡片不會被拉大。
          final slots = n < 4 ? 4 : n;
          final width = ((c.maxWidth - (slots - 1) * gap) / slots)
              .clamp(_minCard, _maxCard);
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < n; i++) ...[
              if (i > 0) const SizedBox(width: gap),
              SizedBox(
                  width: width,
                  child:
                      AspectRatio(aspectRatio: _cardAspect, child: cards[i])),
            ],
          ]);
        }
        return SizedBox(
          height: _minCard / _cardAspect,
          child: ListView.separated(
            key: const ValueKey('shop-daily-row'),
            scrollDirection: Axis.horizontal,
            itemCount: n,
            separatorBuilder: (_, __) => const SizedBox(width: gap),
            itemBuilder: (_, i) => SizedBox(width: _minCard, child: cards[i]),
          ),
        );
      });
}

int _discount(int original, int now) =>
    original <= 0 ? 0 : ((1 - now / original) * 100).round();

/// 頁首 KPI：登入且同步後顯示錢包。
/// （刷新倒數已在每日商店標題；已擁有造型數移到我的收藏，使用者決定 2026-10-22。）
class _ShopKpi extends StatelessWidget {
  final RiotWallet wallet;

  const _ShopKpi({required this.wallet});

  @override
  Widget build(BuildContext context) {
    final w = wallet;
    final tiles = [
      KpiTile(label: 'VP', value: '${w.vp}'),
      KpiTile(label: '輻能點數', value: '${w.radianite}'),
      KpiTile(label: '王國幣', value: '${w.kingdom}'),
    ];
    // 三種貨幣數字都短：同一列並排，手機上不用各佔一整列。
    return KpiStrip(
        key: const ValueKey('shop-kpi'), minTileWidth: 88, tiles: tiles);
  }
}

class MyShopPage extends StatelessWidget {
  final DateTime Function() now;

  /// 造型等級／炫彩與組合包內容的公開資料（測試時注入）。
  final BundleCatalogLoader? catalogLoader;

  const MyShopPage({super.key, this.now = DateTime.now, this.catalogLoader});

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogProvider>();
    final shop = context.watch<ShopProvider>().shop;
    final wishlist = context.watch<WishlistProvider>();
    final highlight = wishlistEnabled &&
        context.watch<SettingsProvider>().settings.highlightWishlist;
    final riot = context.watch<RiotProvider>();
    final t = now();

    final matched =
        highlight ? wishlistUuidsInShop(shop, wishlist.uuids, t) : <String>{};
    final dailyActive = isDailyActive(shop, t);
    final nightActive = isNightMarketActive(shop, t);

    final loader = catalogLoader ?? sharedBundleCatalog;
    void openSkin(String uuid) => Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => ShopSkinDetailPage(
                skinUuid: uuid,
                title: catalog.skinById(uuid)?.name ?? '造型',
                load: loader.load)));

    // 商店只能由登入同步取得（使用者決定 2026-10-22），不提供手動輸入。
    final dailySection = _Section(
      key: const ValueKey('shop-daily'),
      title: '每日商店',
      emptyIcon: Icons.storefront,
      status: shop.daily.isEmpty
          ? null
          : dailyActive
              ? formatRemaining(shop.dailyExpiresAt!.difference(t))
              : '已過期，請更新',
      onEdit: null,
      children: [
        if (shop.daily.isNotEmpty)
          // 每日 4 款排成一橫排（圖片來源只有 512 寬，卡片太大會糊）。
          _DailyRow(cards: [
            for (final e in shop.daily)
              SkinCard(
                key: ValueKey('shop-skin-${e.skinUuid}'),
                onTap: () => openSkin(e.skinUuid),
                skin: catalog.skinById(e.skinUuid),
                price: e.price,
                highlighted: dailyActive && matched.contains(e.skinUuid),
                owned: riot.isOwned(e.skinUuid),
              ),
          ]),
      ],
    );

    final nightSection = _Section(
      key: const ValueKey('shop-night'),
      title: '夜市',
      emptyIcon: Icons.nightlight_outlined,
      emptyTitle: '尚未開放',
      status: shop.nightMarket.isEmpty
          ? null
          : nightActive
              ? formatRemaining(shop.nightMarketEndsAt!.difference(t))
              : '已過期，請更新',
      // 夜市只能由登入同步取得，不提供手動編輯。
      onEdit: null,
      children: [
        if (shop.nightMarket.isNotEmpty &&
            context.appStyle.nav == NavLayout.hubTabs)
          NightMarketTable(
            rows: [
              for (final e in shop.nightMarket)
                NightRow(
                    uuid: e.skinUuid,
                    skin: catalog.skinById(e.skinUuid),
                    price: e.discountedPrice,
                    originalPrice: e.originalPrice,
                    owned: riot.isOwned(e.skinUuid),
                    wished: nightActive && matched.contains(e.skinUuid)),
            ],
            onOpen: openSkin,
          )
        else if (shop.nightMarket.isNotEmpty)
          ResponsiveGrid(
            minTileWidth: 240,
            childAspectRatio: _cardAspect,
            children: [
              for (final e in shop.nightMarket)
                SkinCard(
                  key: ValueKey('shop-night-${e.skinUuid}'),
                  onTap: () => openSkin(e.skinUuid),
                  skin: catalog.skinById(e.skinUuid),
                  price: e.discountedPrice,
                  originalPrice: e.originalPrice,
                  trailing: StatusChip(
                      label:
                          '-${_discount(e.originalPrice, e.discountedPrice)}%',
                      color: AppColors.warn),
                  highlighted: nightActive && matched.contains(e.skinUuid),
                  owned: riot.isOwned(e.skinUuid),
                ),
            ],
          ),
      ],
    );

    final bundles = shop.bundles;
    // 有對不到的組合包時，背景重新下載一次造型目錄（新上架的組合包）。
    if (bundles.any((b) => catalog.bundleById(b.bundleUuid) == null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) =>
          catalog.refreshIfMissingBundles(bundles.map((b) => b.bundleUuid)));
    }
    BundleInfo? bundleInfo(BundleEntry b) =>
        catalog.bundleById(b.bundleUuid) ?? fallbackBundle(b, catalog.skinById);
    void openBundle(BundleEntry b, BundleInfo info) => Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => BundleDetailPage(
                name: info.name,
                itemIds: [
                  for (final id in b.skinUuids) ...[
                    id,
                    if (catalog.skinById(id)?.levelUuid case final l?) l,
                  ],
                ],
                load: loader.load)));

    Widget bundleTile(BundleEntry b) => Column(
          key: ValueKey('shop-bundle-${b.bundleUuid}'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BundleTile(
                bundle: bundleInfo(b),
                price: b.price,
                banner: true,
                onTap: switch (bundleInfo(b)) {
                  final info? => () => openBundle(b, info),
                  null => null,
                }),
            if (b.endsAt case final end?)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(bundleRemaining(end.difference(t)),
                    style: TextStyle(color: AppColors.muted, fontSize: 13)),
              ),
          ],
        );

    final bundleSection = _Section(
      key: const ValueKey('shop-bundles'),
      title: '精選組合包',
      emptyIcon: Icons.card_giftcard,
      status: bundles.length > 1 ? '${bundles.length} 組' : null,
      // 精選組合包只能由登入同步取得，不提供手動編輯。
      onEdit: null,
      children: [
        if (bundles.isNotEmpty)
          LayoutBuilder(builder: (context, c) {
            // 寬螢幕一列兩個，窄螢幕一列一個。
            final perRow = c.maxWidth >= 720 ? 2 : 1;
            final rows = <Widget>[];
            for (var i = 0; i < bundles.length; i += perRow) {
              final chunk = bundles.skip(i).take(perRow).toList();
              rows.add(Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : gridSpacing),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var j = 0; j < perRow; j++) ...[
                        if (j > 0) const SizedBox(width: gridSpacing),
                        Expanded(
                            child: j < chunk.length
                                ? bundleTile(chunk[j])
                                : const SizedBox()),
                      ],
                    ]),
              ));
            }
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
          }),
      ],
    );

    // L 現在線：整個首頁換成時間軸，資料與上面相同。
    if (context.appStyle.nav == NavLayout.nowLine) {
      final settings = context.watch<SettingsProvider>().settings;
      return AppShell(
        currentRoute: '/',
        title: '我的商店',
        child: CatalogGate(
          child: NowLineHome(
            shop: shop,
            resetHour: settings.resetHour,
            resetMinute: settings.resetMinute,
            now: now,
            onOpenSkin: openSkin,
            login: riot.isLoggedIn ? null : const _LoginHero(),
            sync: riot.isLoggedIn ? const _SyncButton() : null,
            bundles: [
              for (final b in bundles)
                (
                  name: bundleInfo(b)?.name ?? '組合包',
                  price: b.price,
                  endsAt: b.endsAt,
                  onTap: switch (bundleInfo(b)) {
                    final info? => () => openBundle(b, info),
                    null => null,
                  },
                ),
            ],
          ),
        ),
      );
    }

    return AppShell(
      currentRoute: '/',
      title: '我的商店',
      subtitle: shop.daily.isNotEmpty && dailyActive
          ? '刷新倒數 ${_compact(shop.dailyExpiresAt!.difference(t))}'
          : null,
      child: CatalogGate(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            LayoutBuilder(builder: (context, c) {
              final kpi =
                  riot.wallet == null ? null : _ShopKpi(wallet: riot.wallet!);
              // 願望清單暫時關閉時不顯示上架卡片。
              final hits = wishlistEnabled
                  ? _WishlistHits(
                      enabled: highlight,
                      names: [
                        for (final id in matched)
                          catalog.skinById(id)?.name ?? '未知造型',
                      ],
                    )
                  : null;
              final settings = context.watch<SettingsProvider>().settings;
              // 未登入時不顯示（無法同步，倒數也沒有意義）；版面維持單欄。
              final countdown = !riot.isLoggedIn
                  ? null
                  : ResetCountdownCard(
                      shop: shop,
                      resetHour: settings.resetHour,
                      resetMinute: settings.resetMinute,
                      now: now,
                      onOpenHistory: () =>
                          Navigator.pushNamed(context, '/shop-history'),
                    );
              final side = [
                if (kpi != null) kpi,
                if (countdown != null) countdown,
                if (hits != null) hits,
              ];
              // 有兩欄時左右各自往下排：右欄 KPI 較高也不會在每日商店下面留白。
              // 單欄（手機）維持 每日商店 → KPI → 夜市 → 願望清單 的順序。
              final twoColumns = bentoColumns(c.maxWidth) > 1;
              Widget stack(List<Widget> items) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        if (i > 0) const SizedBox(height: gridSpacing),
                        items[i],
                      ],
                    ],
                  );
              if (context.appStyle.nav == NavLayout.hubTabs) {
                // K：大倒數 → 每日商店與造型預覽 → 夜市 → 組合包 → 其餘資訊。
                return BentoGrid(children: [
                  if (riot.isLoggedIn || shop.daily.isNotEmpty)
                    BentoTile(
                        span: 12,
                        child: ShopHero(
                            shop: shop,
                            resetHour: settings.resetHour,
                            resetMinute: settings.resetMinute,
                            now: now,
                            walletVp: riot.wallet?.vp,
                            action:
                                riot.isLoggedIn ? const _SyncButton() : null)),
                  if (!riot.isLoggedIn)
                    const BentoTile(span: 12, child: _LoginHero()),
                  BentoTile(
                      span: 12,
                      child: shop.daily.isEmpty
                          ? dailySection
                          : DailyShowcase(
                              key: const ValueKey('shop-daily'),
                              picks: [
                                for (final e in shop.daily)
                                  DailyPick(
                                      uuid: e.skinUuid,
                                      skin: catalog.skinById(e.skinUuid),
                                      price: e.price,
                                      owned: riot.isOwned(e.skinUuid),
                                      wished: dailyActive &&
                                          matched.contains(e.skinUuid)),
                              ],
                              walletVp: riot.wallet?.vp,
                              loader: loader,
                              onOpen: openSkin)),
                  if (shop.nightMarket.isNotEmpty)
                    BentoTile(span: 12, child: nightSection),
                  if (bundles.isNotEmpty)
                    BentoTile(span: 12, child: bundleSection),
                  if (riot.isLoggedIn)
                    const BentoTile(
                        span: 8, medium: 6, child: _RiotBar(showSync: false)),
                  if (countdown != null)
                    BentoTile(span: 4, medium: 6, child: countdown),
                  if (hits != null) BentoTile(span: 4, medium: 6, child: hits),
                  if (kpi != null) BentoTile(span: 12, child: kpi),
                  if (shop.accessories.isNotEmpty)
                    BentoTile(
                        span: 12,
                        child: AccessoryStoreSection(shop: shop, now: t)),
                ]);
              }
              return BentoGrid(children: [
                BentoTile(
                    span: 12,
                    child: riot.isLoggedIn
                        ? const _RiotBar()
                        : const _LoginHero()),
                // 有組合包時放在最上方；還沒有資料時放到最後，不把每日商店推下去。
                if (bundles.isNotEmpty)
                  BentoTile(span: 12, child: bundleSection),
                if (twoColumns && side.isNotEmpty) ...[
                  BentoTile(
                      span: 8, child: stack([dailySection, nightSection])),
                  BentoTile(span: 4, child: stack(side)),
                ] else ...[
                  BentoTile(span: side.isEmpty ? 12 : 8, child: dailySection),
                  if (kpi != null) BentoTile(span: 4, child: kpi),
                  if (countdown != null) BentoTile(span: 4, child: countdown),
                  BentoTile(span: side.isEmpty ? 12 : 8, child: nightSection),
                  if (hits != null) BentoTile(span: 4, child: hits),
                ],
                // 配件商店：同步到才顯示（舊資料或手動輸入沒有）。
                if (shop.accessories.isNotEmpty)
                  BentoTile(
                      span: 12,
                      child: AccessoryStoreSection(shop: shop, now: t)),
                if (bundles.isEmpty) BentoTile(span: 12, child: bundleSection),
              ]);
            }),
          ],
        ),
      ),
    );
  }
}

/// 未登入時的登入大卡。
class _LoginHero extends StatelessWidget {
  const _LoginHero();

  @override
  Widget build(BuildContext context) => PanelCard(
        key: const ValueKey('shop-login-hero'),
        accent: AppColors.primary,
        padding: const EdgeInsets.all(20),
        child: Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.login, color: AppColors.primary, size: 28),
                const SizedBox(width: 16),
                const Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('登入 Riot 以自動同步',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
            FilledButton(
              onPressed: () => Navigator.pushNamed(context, '/riot-login'),
              child: const Text('登入 Riot'),
            ),
          ],
        ),
      );
}

/// 右下：今天上架的願望清單造型。
class _WishlistHits extends StatelessWidget {
  final List<String> names;
  final bool enabled;

  const _WishlistHits({required this.names, required this.enabled});

  @override
  Widget build(BuildContext context) => PanelCard(
        key: const ValueKey('shop-wishlist-hits'),
        accent: names.isEmpty ? null : wishlistGold,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(title: '願望清單上架'),
            if (!enabled)
              Text('已關閉願望清單標示', style: TextStyle(color: AppColors.muted))
            else if (names.isEmpty)
              Text('今天沒有願望清單造型', style: TextStyle(color: AppColors.muted))
            else ...[
              Text('今天有 ${names.length} 個願望清單造型上架',
                  style: TextStyle(
                      color: wishlistGold, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              for (final n in names)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    Icon(Icons.star, size: 16, color: wishlistGold),
                    const SizedBox(width: 6),
                    Expanded(child: Text(n, overflow: TextOverflow.ellipsis)),
                  ]),
                ),
            ],
          ],
        ),
      );
}

class _Section extends StatelessWidget {
  final String title;
  final String? status;
  final IconData emptyIcon;

  /// 沒有資料時只顯示這個標題（介面文字精簡，AGENTS.md 第 6 節）。
  final String emptyTitle;

  /// null 時不顯示新增／編輯按鈕。
  final VoidCallback? onEdit;
  final List<Widget> children;

  const _Section({
    super.key,
    required this.title,
    required this.status,
    required this.emptyIcon,
    this.emptyTitle = '還沒有資料',
    this.onEdit,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final empty = children.isEmpty;
    return PanelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(title,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  empty ? '' : (status ?? ''),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color:
                        status == '已過期，請更新' ? AppColors.error : AppColors.muted,
                  ),
                ),
              ),
              if (onEdit != null)
                TextButton.icon(
                  onPressed: onEdit,
                  icon: Icon(empty ? Icons.add : Icons.edit),
                  label: Text(empty ? '新增' : '編輯'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (empty)
            EmptyState(icon: emptyIcon, title: emptyTitle)
          else
            ...children,
        ],
      ),
    );
  }
}

/// 頁面頂端的 Riot 帳號列：未登入時引導登入，登入後提供同步與錢包。
/// 已登入的帳號列：帳號、同步按鈕，以及我的戰鬥數據（使用者決定 2026-10-22）。
class _RiotBar extends StatefulWidget {
  /// K 的同步按鈕放在大倒數旁邊，這裡不重複。
  final bool showSync;

  const _RiotBar({this.showSync = true});

  @override
  State<_RiotBar> createState() => _RiotBarState();
}

class _RiotBarState extends State<_RiotBar> {
  String? _requestedFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _requestStats();
  }

  /// 登入後（換帳號時）讀一次我的戰鬥數據。
  void _requestStats() {
    final me = context.read<RiotProvider>().session?.puuid;
    if (me == null || me == _requestedFor) return;
    _requestedFor = me;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) requestCombatStats(context, [me], games: selfStatsGames);
    });
  }

  @override
  Widget build(BuildContext context) {
    final riot = context.watch<RiotProvider>();
    final session = riot.session;
    // 未登入時由 _LoginHero 顯示。
    if (session == null) return const SizedBox.shrink();
    _requestStats();
    return PanelCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Wrap：窄螢幕時同步按鈕自動換到下一行。
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.verified_user, color: AppColors.owned),
                const SizedBox(width: 12),
                // Flexible：文字在 Wrap 給的最大寬度內換行，不會溢出。
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('已登入：${session.displayName}（${session.shard}）',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
            if (widget.showSync) const _SyncButton(),
          ],
        ),
        const SizedBox(height: 12),
        // 點數據進入我的對戰紀錄。
        Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: AppRadius.box(8),
            onTap: () => Navigator.pushNamedAndRemoveUntil(
                context, '/matches', (_) => false),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: CombatStatsView(
                  puuid: session.puuid, games: selfStatsGames, summary: true),
            ),
          ),
        ),
      ]),
    );
  }
}

/// 從 Riot 同步商店與錢包，並重新讀我的戰鬥數據；結果用 SnackBar 顯示。
Future<void> _syncShop(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final riot = context.read<RiotProvider>();
  final loader = context.read<RecentFormLoader>();
  final error = await riot.sync(
    shop: context.read<ShopProvider>(),
    catalog: context.read<CatalogProvider>(),
  );
  // 同步時也重新讀我的戰鬥數據。
  final me = riot.session?.puuid;
  if (error == null && me != null && context.mounted) {
    loader.forget(me);
    requestCombatStats(context, [me], games: selfStatsGames);
  }
  messenger.showSnackBar(SnackBar(content: Text(error ?? '已從 Riot 同步商店')));
}

/// 「從 Riot 同步」按鈕；同步中顯示轉圈並停用。
class _SyncButton extends StatelessWidget {
  const _SyncButton();

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<RiotProvider>().isBusy;
    return FilledButton.icon(
      onPressed: busy ? null : () => _syncShop(context),
      icon: busy
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.sync),
      label: const Text('從 Riot 同步'),
    );
  }
}

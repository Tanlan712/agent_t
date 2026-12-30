import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic/database_logic.dart' show groupByWeaponCategory;
import '../logic/collection_value.dart';
import '../logic/equipped_view.dart';
import '../logic/loadout_logic.dart';
import '../logic/progress_logic.dart';
import '../models/app_settings.dart';
import '../models/match_models.dart' show RefItem;
import '../models/player_loadout.dart';
import '../models/progress_reference.dart';
import '../models/skin_info.dart';
import '../models/tier.dart';
import '../providers/catalog_provider.dart';
import '../providers/offer_price_provider.dart';
import '../providers/collection_provider.dart';
import '../providers/loadout_provider.dart';
import '../providers/progress_provider.dart';
import '../providers/riot_provider.dart';
import '../providers/riot_resource.dart';
import '../providers/settings_provider.dart';
import '../services/riot_client.dart';
import '../shell/app_shell.dart';
import '../shell/responsive_grid.dart';
import '../theme/app_style.dart';
import '../theme/app_theme.dart';
import '../widgets/hud/hud.dart';
import '../widgets/skin_tile.dart' show SkinIcon;
import '../widgets/skin_viewer.dart';
import 'details/agent_level_page.dart';

/// 我的收藏：只顯示登入者自己擁有的物品（只讀 GET，AGENTS.md 第 3 節）。
class CollectionPage extends StatefulWidget {
  /// 在站內播放造型影片（測試時注入）。
  final SkinVideoOpener playVideo;

  const CollectionPage({super.key, this.playVideo = showSkinVideo});

  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  /// 已為哪個帳號啟動過載入；同一帳號只自動載入一次，失敗時由「重試」按鈕處理。
  /// （build 裡 watch 的 provider 每次通知都會觸發 didChangeDependencies。）
  String? _startedFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final riot = context.watch<RiotProvider>();
    final puuid = riot.isLoggedIn ? riot.session?.puuid : null;
    if (puuid == _startedFor) return;
    _startedFor = puuid;
    if (puuid != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        // 依序：收藏讀完才讀等級與合約（特務等級要用），Riot 請求同時最多 2 個。
        final progress = context.read<ProgressProvider>();
        // 先下載公開參考資料（不送 Riot 請求），首屏不必等 Riot 端；
        // Riot 請求另有全域限流（同時最多 2 個）。
        progress.ensureReference();
        await context.read<CollectionProvider>().load();
        await progress.load();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final riot = context.watch<RiotProvider>();
    final col = context.watch<CollectionProvider>();
    final progress = context.watch<ProgressProvider>();
    final loadout = context.watch<EquippedLoadoutProvider?>();
    final ref = progress.ref;

    if (!riot.isLoggedIn) {
      return AppShell(
        currentRoute: '/collection',
        title: '我的收藏',
        child: ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 24),
          children: [
            PanelCard(
              padding: const EdgeInsets.all(32),
              child: EmptyState(
                icon: Icons.collections_bookmark,
                title: '登入 Riot 以查看你的收藏',
                actionLabel: '登入 Riot',
                onAction: () => Navigator.pushNamed(context, '/riot-login'),
              ),
            ),
          ],
        ),
      );
    }

    if (ref == null) {
      return AppShell(
        currentRoute: '/collection',
        title: '我的收藏',
        child: progress.refError != null
            ? EmptyState(
                icon: Icons.cloud_off,
                title: progress.refError!,
                actionLabel: '重試',
                onAction: progress.ensureReference)
            : const _Skeleton(),
      );
    }

    Set<String> of(String type) => col.owned[type] ?? const {};
    final skins =
        groupOwnedSkins(of(ItemTypes.skinLevel), of(ItemTypes.skinChroma), ref);
    final agents = ownedAgents(of(ItemTypes.agent), ref);
    List<RefItem> items(String type, Map<String, RefItem> map) => [
          for (final id in of(type)) map[id] ?? const RefItem(name: '未知物品'),
        ]..sort((a, b) => a.name.compareTo(b.name));
    final buddies = items(ItemTypes.buddyLevel, ref.buddyLevels);
    final sprays = items(ItemTypes.spray, ref.sprays);
    final cards = items(ItemTypes.playerCard, ref.cards);
    final titles = items(ItemTypes.title, ref.titles);
    final skinCount = skins.fold<int>(0, (a, g) => a + g.skins.length);

    final catalog = context.watch<CatalogProvider?>();
    final prices = context.watch<OfferPriceProvider?>();
    ValueSummary valueOf(Iterable<OwnedSkin> list) => summarizeSkins([
          for (final s in list)
            if (catalog?.skinById(s.skinUuid) case final info?) info,
        ], (s) => prices?.priceOf(s));

    Widget tab(List<String> types, bool empty, Widget content) {
      final error = types.map((t) => col.errors[t]).whereType<String>();
      if (error.isNotEmpty) {
        return _TabMessage(
          child: EmptyState(
              icon: Icons.error_outline,
              title: error.first,
              actionLabel: '重試',
              onAction: col.refresh),
        );
      }
      if (empty && col.isLoading) return const _Skeleton();
      if (empty) {
        return const _TabMessage(
          child: EmptyState(icon: Icons.inventory_2_outlined, title: '還沒有這類收藏'),
        );
      }
      return content;
    }

    return AppShell(
      currentRoute: '/collection',
      title: '我的收藏',
      actions: [
        IconButton(
          tooltip: '重新整理',
          onPressed: col.isLoading ? null : col.refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
      child: DefaultTabController(
        length: 7,
        child: Column(
          children: [
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: '造型 $skinCount'),
                Tab(text: '特務 ${agents.length}'),
                Tab(text: '吊飾 ${buddies.length}'),
                Tab(text: '噴漆 ${sprays.length}'),
                Tab(text: '玩家卡片 ${cards.length}'),
                Tab(text: '稱號 ${titles.length}'),
                const Tab(text: '目前裝備'),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: TabBarView(children: [
                tab(
                    [ItemTypes.skinLevel],
                    ref.weapons.isEmpty,
                    _WeaponGrid(
                        ownedCount: skinCount,
                        loading: col.isLoading &&
                            col.owned[ItemTypes.skinLevel] == null,
                        weapons: weaponSummaries(of(ItemTypes.skinLevel), ref),
                        total: valueOf(skins.expand((g) => g.skins)),
                        byWeapon: {
                          for (final w in ref.weapons)
                            w.uuid: valueOf(skinsForWeapon(
                                of(ItemTypes.skinLevel),
                                of(ItemTypes.skinChroma),
                                ref,
                                w.uuid)),
                        },
                        playVideo: widget.playVideo,
                        skinsOf: (uuid) => skinsForWeapon(
                            of(ItemTypes.skinLevel),
                            of(ItemTypes.skinChroma),
                            ref,
                            uuid))),
                tab(
                    [ItemTypes.agent],
                    agents.isEmpty,
                    _AgentsTab(
                        agents: agents,
                        remote: context.watch<SettingsProvider>().settings,
                        levelStatus: progress.contracts != null
                            ? null
                            : progress.isLoading
                                ? '讀取等級中…'
                                : progress.error != null
                                    ? '無法取得等級'
                                    : null,
                        levels: {
                          for (final a in agents)
                            a.uuid: agentLevel(progress.contracts, ref, a.uuid),
                        })),
                tab([ItemTypes.buddyLevel], buddies.isEmpty,
                    _ItemGrid(buddies)),
                tab([ItemTypes.spray], sprays.isEmpty, _ItemGrid(sprays)),
                tab([ItemTypes.playerCard], cards.isEmpty, _ItemGrid(cards)),
                tab([ItemTypes.title], titles.isEmpty, _TitleList(titles)),
                // 打開這個分頁時才讀取（不打開就不送請求）。
                _LoadOnShow(
                  onShow: loadout?.load,
                  child: _LoadoutTab(
                      loadout: loadout?.value,
                      loading: loadout?.isLoading ?? false,
                      error: loadout?.error,
                      onRetry: loadout?.refresh,
                      ref: ref),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

/// 第一次顯示時呼叫 [onShow]（分頁被切到時才建立）。
class _LoadOnShow extends StatefulWidget {
  final Future<void> Function()? onShow;
  final Widget child;

  const _LoadOnShow({required this.onShow, required this.child});

  @override
  State<_LoadOnShow> createState() => _LoadOnShowState();
}

class _LoadOnShowState extends State<_LoadOnShow> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onShow?.call();
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 目前裝備：每把槍的造型與吊飾，以及噴漆、玩家卡片、稱號（只讀 GET）。
class _LoadoutTab extends StatelessWidget {
  final PlayerLoadout? loadout;
  final bool loading;
  final String? error;
  final VoidCallback? onRetry;
  final ProgressReference ref;

  const _LoadoutTab({
    required this.loadout,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.ref,
  });

  @override
  Widget build(BuildContext context) {
    final loadout = this.loadout;
    if (error != null) {
      return _TabMessage(
        child: EmptyState(
            icon: Icons.error_outline,
            title: error!,
            actionLabel: '重試',
            onAction: onRetry),
      );
    }
    if (loadout == null) {
      return loading
          ? const _Skeleton()
          : const _TabMessage(
              child: EmptyState(
                  icon: Icons.backpack_outlined, title: '還沒有讀取目前裝備'));
    }
    final weapons = equippedWeapons(loadout, ref);
    RefItem item(String? id, Map<String, RefItem> map) =>
        id == null ? const RefItem(name: '未裝備') : map[id] ?? unknownItem;
    final extras = [
      // ActiveExpressions 的格式只是推測：參考資料裡找不到的（可能是其他表情）不列出。
      for (final (i, id)
          in loadout.sprayIds.where((id) => ref.sprays.containsKey(id)).indexed)
        ('噴漆 ${i + 1}', item(id, ref.sprays)),
      ('玩家卡片', item(loadout.cardId, ref.cards)),
      ('稱號', item(loadout.titleId, ref.titles)),
    ];
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        for (final (label, list) in groupByWeaponCategory(weapons,
            (w) => w.weapon.category, (w) => w.weapon.categoryText)) ...[
          SectionHeader(title: label),
          ResponsiveGrid(
            minTileWidth: 150,
            childAspectRatio: 1.6,
            mainAxisExtent: 150,
            children: [for (final w in list) _gun(w)],
          ),
          const SizedBox(height: 24),
        ],
        const SectionHeader(title: '其他'),
        for (final (label, it) in extras)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: PanelCard(
              key: ValueKey('loadout-$label'),
              child: Row(children: [
                SizedBox(
                    width: 40, height: 40, child: SkinIcon(url: it.iconUrl)),
                const SizedBox(width: 12),
                Text(label, style: TextStyle(color: AppColors.muted)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(it.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ),
      ],
    );
  }

  Widget _gun(EquippedWeaponView w) => PanelCard(
        key: ValueKey('loadout-${w.weapon.uuid}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Center(child: SkinIcon(url: w.iconUrl))),
            const SizedBox(height: 8),
            Text(w.skinName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(
                w.buddy == null
                    ? w.weapon.name
                    : '${w.weapon.name}・${w.buddy!.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
        ),
      );
}

class _TabMessage extends StatelessWidget {
  final Widget child;

  const _TabMessage({required this.child});

  @override
  Widget build(BuildContext context) => ListView(
        children: [PanelCard(padding: const EdgeInsets.all(24), child: child)],
      );
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => ListView(
        children: [
          for (var i = 0; i < 4; i++)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: SkeletonBox(height: 72),
            ),
        ],
      );
}

/// 造型分頁：所有槍枝與擁有的造型數；點進去看該槍擁有的造型。
class _WeaponGrid extends StatelessWidget {
  final List<WeaponSummary> weapons;
  final SkinVideoOpener playVideo;

  /// 造型還在讀取：顯示「讀取中…」，不要讓「擁有 0 款」看起來像真的沒有。
  final bool loading;

  /// 擁有的造型總數（從我的商店移過來的 KPI，使用者決定 2026-10-22）。
  final int ownedCount;

  /// 擁有造型的估計價值（全部、各槍）。
  final ValueSummary total;
  final Map<String, ValueSummary> byWeapon;

  /// 某把槍擁有的造型（L 現在線的槍架用）。
  final List<OwnedSkin> Function(String weaponUuid) skinsOf;

  const _WeaponGrid(
      {required this.weapons,
      required this.skinsOf,
      required this.total,
      required this.byWeapon,
      required this.playVideo,
      required this.ownedCount,
      this.loading = false});

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Row(children: [
            Expanded(
              child: KpiTile(
                  key: const ValueKey('collection-owned-skins'),
                  label: '已擁有造型',
                  value: loading ? '—' : '$ownedCount'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: KpiTile(
                  key: const ValueKey('collection-value'),
                  // 大字不放中文（網頁版粗體中文會破字），估算寫在標籤。
                  label: total.estimated ? '收藏總價值（估算）' : '收藏總價值',
                  value: loading || total.vp == 0 ? '—' : formatVp(total.vp)),
            ),
          ]),
          const SizedBox(height: 8),
          if (!loading && total.byTier.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final MapEntry(key: tier, value: v)
                    in total.byTier.entries)
                  StatusChip(
                      key: ValueKey('value-tier-${tier.devName}'),
                      label: '${tier.label} ${v.count} 款・${formatVp(v.vp)}',
                      color: tier.color),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('all-skins'),
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => WeaponSkinsPage(
                          weaponName: '全部造型', playVideo: playVideo))),
              icon: const Icon(Icons.filter_list, size: 18),
              label: const Text('全部造型'),
            ),
          ),
          const SizedBox(height: 16),
          // L 現在線：一把槍一條橫向槍架；其他風格是格狀卡片。
          for (final (label, list) in groupByWeaponCategory(
              weapons, (w) => w.category, (w) => w.categoryText)) ...[
            SectionHeader(
              key: ValueKey('weapon-section-$label'),
              title: label,
              trailing: Text(loading ? '讀取中…' : _sectionSummary(list),
                  style: TextStyle(color: AppColors.muted)),
            ),
            if (context.appStyle.nav == NavLayout.nowLine)
              for (final w in list) _rack(context, w)
            else
              ResponsiveGrid(
                minTileWidth: 150,
                childAspectRatio: 1.6,
                mainAxisExtent: 140,
                children: [for (final w in list) _card(context, w)],
              ),
            const SizedBox(height: 24),
          ],
        ],
      );

  String _sectionSummary(List<WeaponSummary> list) {
    final count = list.fold(0, (n, w) => n + w.ownedCount);
    final values = [for (final w in list) byWeapon[w.uuid]];
    final vp = values.fold(0, (n, v) => n + (v?.vp ?? 0));
    return vp == 0
        ? '擁有 $count 款'
        : '擁有 $count 款・${formatVp(vp, estimated: values.any((v) => v?.estimated ?? false))}';
  }

  /// 槍架：名稱與擁有數一列，下面橫向排出擁有的造型；點任何一處進該槍的造型頁。
  Widget _rack(BuildContext context, WeaponSummary w) {
    final skins = skinsOf(w.uuid);
    void open() => Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => WeaponSkinsPage(
                weaponUuid: w.uuid, weaponName: w.name, playVideo: playVideo)));
    return InkWell(
      key: ValueKey('weapon-${w.uuid}'),
      onTap: open,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.outline))),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
                child: Text(w.name,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w500))),
            Text(loading ? '讀取中…' : '擁有 ${w.ownedCount} 款',
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
          if (skins.isNotEmpty)
            SizedBox(
              height: 80,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: skins.length,
                separatorBuilder: (_, __) =>
                    VerticalDivider(width: 16, color: AppColors.outline),
                itemBuilder: (_, i) => Tooltip(
                  message: skins[i].name,
                  child: InkWell(
                    onTap: open,
                    child: SizedBox(
                        width: 140, child: SkinIcon(url: skins[i].iconUrl)),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _card(BuildContext context, WeaponSummary w) {
    final none = w.ownedCount == 0;
    return PanelCard(
      key: ValueKey('weapon-${w.uuid}'),
      onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
              builder: (_) => WeaponSkinsPage(
                  weaponUuid: w.uuid,
                  weaponName: w.name,
                  playVideo: playVideo))),
      child: Opacity(
        // 沒有造型的槍枝變淡，但仍可點進去。
        opacity: none ? 0.5 : 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Center(child: SkinIcon(url: w.iconUrl))),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: Text(w.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              Text(loading ? '讀取中…' : '擁有 ${w.ownedCount} 款',
                  style: TextStyle(
                      fontSize: 12,
                      color: none ? AppColors.muted : AppColors.text)),
            ]),
          ],
        ),
      ),
    );
  }
}

/// 某把槍擁有的造型；同意遠端操作後可以直接裝備（規格 2026-10-22-remote-control-design.md）。
class WeaponSkinsPage extends StatefulWidget {
  /// null 代表所有武器的造型（只瀏覽，不裝備）。
  final String? weaponUuid;
  final String weaponName;
  final SkinVideoOpener playVideo;

  const WeaponSkinsPage({
    super.key,
    this.weaponUuid,
    required this.weaponName,
    this.playVideo = showSkinVideo,
  });

  @override
  State<WeaponSkinsPage> createState() => _WeaponSkinsPageState();
}

enum _SkinSort {
  name('名稱'),
  rarity('稀有度'),
  value('價值');

  const _SkinSort(this.label);

  final String label;
}

class _WeaponSkinsPageState extends State<WeaponSkinsPage> {
  _SkinSort _sort = _SkinSort.name;
  Tier? _tier;
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // 只有同意遠端操作時才讀取目前的裝備。
      if (widget.weaponUuid != null &&
          context.read<SettingsProvider>().settings.remoteControl) {
        context.read<LoadoutProvider>().load();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final weaponUuid = widget.weaponUuid;
    final playVideo = widget.playVideo;
    final col = context.watch<CollectionProvider>();
    final ref = context.watch<ProgressProvider>().ref;
    final remote = context.watch<SettingsProvider>().settings.remoteControl;
    final levels = col.owned[ItemTypes.skinLevel] ?? const <String>{};
    final chromas = col.owned[ItemTypes.skinChroma] ?? const <String>{};
    final skins = ref == null
        ? const <OwnedSkin>[]
        : weaponUuid != null
            ? skinsForWeapon(levels, chromas, ref, weaponUuid)
            : ([
                for (final g in groupOwnedSkins(levels, chromas, ref))
                  ...g.skins,
              ]..sort((a, b) => a.name.compareTo(b.name)));
    final loadout =
        remote && weaponUuid != null ? context.watch<LoadoutProvider>() : null;
    final equipped = weaponUuid == null ? null : loadout?.equipped(weaponUuid);
    final catalog = context.watch<CatalogProvider?>();
    final prices = context.watch<OfferPriceProvider?>();
    SkinInfo? info(OwnedSkin s) => catalog?.skinById(s.skinUuid);
    int vpOf(OwnedSkin s) => switch (info(s)) {
          final i? => skinValue(i, prices?.priceOf(i)).vp,
          null => 0,
        };
    int rankOf(OwnedSkin s) => info(s)?.tier.index ?? -1;
    final tiers = [
      for (final t in Tier.values.reversed)
        if (skins.any((s) => info(s)?.tier == t)) t,
    ];
    final q = _query.toLowerCase().replaceAll(' ', '');
    final shown = [
      for (final s in skins)
        if ((_tier == null || info(s)?.tier == _tier) &&
            s.name.toLowerCase().replaceAll(' ', '').contains(q))
          s,
    ];
    // skins 已依名稱排序；同稀有度／同價值時維持名稱順序。
    if (_sort != _SkinSort.name) {
      final key = _sort == _SkinSort.rarity ? rankOf : vpOf;
      shown.sort((a, b) {
        final c = key(b).compareTo(key(a));
        return c != 0 ? c : a.name.compareTo(b.name);
      });
    }
    return Scaffold(
      appBar: AppBar(title: Text('${widget.weaponName}・${shown.length} 款')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: skins.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(16),
                  children: const [
                    PanelCard(
                      padding: EdgeInsets.all(24),
                      child: EmptyState(
                          icon: Icons.inventory_2_outlined, title: '還沒有這把槍的造型'),
                    ),
                  ],
                )
              : Column(children: [
                  _controls(tiers),
                  Expanded(
                      child: ResponsiveGridView.builder(
                    minTileWidth: 220,
                    childAspectRatio: 1.1,
                    // 固定高度：等級、炫彩、影片、裝備列都放得下，圖不會被擠扁。
                    mainAxisExtent: loadout == null ? 290 : 330,
                    padding: const EdgeInsets.all(16),
                    itemCount: shown.length,
                    itemBuilder: (context, i) => _SkinCard(
                        // 排序或篩選後，卡片的等級／炫彩選擇要跟著造型走。
                        key: ValueKey('skin-${shown[i].skinUuid}'),
                        skin: shown[i],
                        playVideo: playVideo,
                        equip: loadout == null || ref == null
                            ? null
                            : equipFor(shown[i].skinUuid, levels, chromas, ref),
                        equipped: equipped == shown[i].skinUuid),
                  )),
                ]),
        ),
      ),
    );
  }

  Widget _controls(List<Tier> tiers) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.weaponUuid == null) ...[
              TextField(
                key: const ValueKey('skin-search'),
                decoration: const InputDecoration(
                    hintText: '搜尋造型', prefixIcon: Icon(Icons.search)),
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: 8),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<_SkinSort>(
                  key: const ValueKey('skin-sort'),
                  value: _sort,
                  items: [
                    for (final s in _SkinSort.values)
                      DropdownMenuItem(value: s, child: Text('依${s.label}')),
                  ],
                  onChanged: (s) => setState(() => _sort = s ?? _sort),
                ),
                for (final t in tiers)
                  FilterChip(
                    key: ValueKey('filter-${t.devName}'),
                    label: Text(t.label),
                    selected: _tier == t,
                    onSelected: (on) => setState(() => _tier = on ? t : null),
                  ),
              ],
            ),
          ],
        ),
      );
}

class _SkinCard extends StatefulWidget {
  final OwnedSkin skin;
  final SkinVideoOpener playVideo;
  final SkinEquip? equip;
  final bool equipped;

  const _SkinCard(
      {super.key,
      required this.skin,
      required this.playVideo,
      this.equip,
      this.equipped = false});

  @override
  State<_SkinCard> createState() => _SkinCardState();
}

/// 造型卡：可切換等級（Lv1…）與炫彩，圖與「預覽影片」跟著換；影片在站內播放。
class _SkinCardState extends State<_SkinCard> {
  late int _level = widget.skin.ownedLevel < 0 ? 0 : widget.skin.ownedLevel;
  int _chroma = 0;

  OwnedSkin get skin => widget.skin;

  Future<void> _equip(BuildContext context, SkinEquip e) async {
    final loadout = context.read<LoadoutProvider>();
    final messenger = ScaffoldMessenger.of(context);
    var chroma = e.chromas.first.uuid;
    if (e.chromas.length > 1) {
      final picked = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('選擇炫彩'),
          children: [
            for (var i = 0; i < e.chromas.length; i++)
              SimpleDialogOption(
                key: ValueKey('chroma-${e.chromas[i].uuid}'),
                onPressed: () => Navigator.pop(context, e.chromas[i].uuid),
                child: Row(children: [
                  SizedBox(
                      width: 24,
                      height: 24,
                      child: SkinIcon(url: e.chromas[i].swatchUrl)),
                  const SizedBox(width: 12),
                  Text(i == 0 ? '基本款' : '炫彩 $i'),
                ]),
              ),
          ],
        ),
      );
      if (picked == null) return;
      chroma = picked;
    }
    final ok = await loadout.equip(e, chroma);
    messenger.showSnackBar(SnackBar(
        content: Text(ok ? '已裝備 ${skin.name}' : loadout.error ?? '裝備失敗')));
  }

  /// 沒有完整等級資料（舊參考資料）時，退回只顯示擁有的最高等級。
  List<SkinLevelOption> get _levels => skin.levels.isNotEmpty
      ? skin.levels
      : [SkinLevelOption(image: skin.iconUrl, videoUrl: skin.videoUrl)];

  /// 炫彩：有完整資料用完整資料，否則用擁有的色票。
  List<SkinChromaOption> get _chromas => skin.chromas.isNotEmpty
      ? skin.chromas
      : [for (final sw in skin.swatches) SkinChromaOption(swatch: sw)];

  @override
  Widget build(BuildContext context) {
    final levels = _levels;
    final chromas = _chromas;
    final level = _level.clamp(0, levels.length - 1);
    final chroma = chromas.isEmpty ? 0 : _chroma.clamp(0, chromas.length - 1);
    final image =
        skinImageFor(levels, chromas, level, chroma, fallback: skin.iconUrl);
    final video = skinVideoFor(levels, chromas, level, chroma);
    final chromaVideo = chroma > 0 && chromas[chroma].videoUrl != null;
    return PanelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Center(child: SkinIcon(url: image))),
          const SizedBox(height: 8),
          Text(skin.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600)),
          // 等級與色票可換行：窄格（例如 1024 寬三欄）時不會 overflow。
          if (levels.length > 1) ...[
            const SizedBox(height: 6),
            SkinLevelPicker(
              keyPrefix: 'level-${skin.skinUuid}',
              levels: levels,
              selected: level,
              onSelect: (i) => setState(() => _level = i),
            ),
          ],
          if (chromas.isNotEmpty) ...[
            const SizedBox(height: 6),
            SkinChromaPicker(
              keyPrefix: 'swatch-${skin.skinUuid}',
              chromas: chromas,
              selected: chroma,
              size: 16,
              onSelect: (i) => setState(() => _chroma = i),
            ),
          ],
          if (video case final url?) ...[
            const SizedBox(height: 6),
            OutlinedButton.icon(
              key: ValueKey('video-${skin.skinUuid}'),
              onPressed: () => widget.playVideo(
                  context,
                  Uri.parse(url),
                  chromaVideo
                      ? '${skin.name}・${chromas[chroma].name}'
                      : '${skin.name}・等級 ${level + 1}'),
              icon: const Icon(Icons.play_circle_outline, size: 18),
              label: const Text('預覽影片'),
            ),
          ],
          if (widget.equip case final e?) ...[
            const SizedBox(height: 6),
            if (widget.equipped)
              StatusChip(
                  key: ValueKey('equipped-${skin.skinUuid}'),
                  label: '裝備中',
                  color: AppColors.owned,
                  icon: Icons.check)
            else
              FilledButton.tonalIcon(
                key: ValueKey('equip-${skin.skinUuid}'),
                onPressed: context.watch<LoadoutProvider>().busy
                    ? null
                    : () => _equip(context, e),
                icon: const Icon(Icons.settings_remote, size: 18),
                label: const Text('裝備'),
              ),
          ],
        ],
      ),
    );
  }
}

class _AgentsTab extends StatelessWidget {
  final List<RefAgent> agents;

  /// 特務合約等級；null 代表沒有進度紀錄（尚未開始）。
  final Map<String, AgentLevel?> levels;

  /// 合約資料還沒到或讀取失敗時，取代「尚未開始」的說明。
  final String? levelStatus;

  /// 同意遠端操作時顯示「預選」按鈕。
  final AppSettings remote;

  const _AgentsTab(
      {required this.agents,
      required this.levels,
      required this.remote,
      this.levelStatus});

  Widget _preselect(BuildContext context, RefAgent a) {
    final chosen = remote.preferredAgent == a.uuid;
    return IconButton(
      key: ValueKey('preselect-${a.uuid}'),
      tooltip: chosen ? '取消預選' : '設為預選特務',
      visualDensity: VisualDensity.compact,
      onPressed: () => context
          .read<SettingsProvider>()
          .setPreferredAgent(chosen ? null : a.uuid),
      icon: Icon(chosen ? Icons.push_pin : Icons.push_pin_outlined,
          color: chosen ? AppColors.primary : AppColors.muted),
    );
  }

  @override
  Widget build(BuildContext context) => ResponsiveGridView.builder(
        minTileWidth: 260,
        childAspectRatio: 3,
        mainAxisExtent: 104,
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: agents.length,
        itemBuilder: (context, i) {
          final a = agents[i];
          final lv = levels[a.uuid];
          final next = lv?.nextTierXp;
          return PanelCard(
            key: ValueKey('agent-${a.uuid}'),
            padding: const EdgeInsets.all(12),
            // 點特務看合約等級與每階獎勵。
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => AgentLevelPage(agent: a))),
            child: Row(
              children: [
                SizedBox(
                    width: 48, height: 48, child: SkinIcon(url: a.iconUrl)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Text(a.name,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        if (a.isBase)
                          StatusChip(label: '初始', color: AppColors.info),
                        if (remote.remoteControl) _preselect(context, a),
                      ]),
                      Text(a.role,
                          style:
                              TextStyle(color: AppColors.muted, fontSize: 12)),
                      const SizedBox(height: 6),
                      if (levelStatus != null)
                        Text(levelStatus!,
                            style:
                                TextStyle(color: AppColors.muted, fontSize: 12))
                      else if (lv == null)
                        Text('尚未開始',
                            style:
                                TextStyle(color: AppColors.muted, fontSize: 12))
                      else ...[
                        Text('等級 ${lv.reached} / ${lv.total}',
                            style: AppText.tabular(const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600))),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: AppRadius.box(3),
                          child: LinearProgressIndicator(
                            value: lv.total == 0 ? 0 : lv.reached / lv.total,
                            minHeight: 4,
                            color: next == null
                                ? AppColors.win
                                : AppColors.primary,
                            backgroundColor: AppColors.surfaceHigh,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
}

class _ItemGrid extends StatelessWidget {
  final List<RefItem> items;

  const _ItemGrid(this.items);

  @override
  Widget build(BuildContext context) => ResponsiveGridView.builder(
        minTileWidth: 160,
        childAspectRatio: 0.9,
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: items.length,
        itemBuilder: (context, i) => PanelCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Expanded(child: SkinIcon(url: items[i].iconUrl)),
              const SizedBox(height: 8),
              Text(items[i].name,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      );
}

class _TitleList extends StatelessWidget {
  final List<RefItem> titles;

  const _TitleList(this.titles);

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          for (final t in titles)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: PanelCard(
                child: Row(children: [
                  Icon(Icons.label_outline, color: AppColors.muted),
                  const SizedBox(width: 12),
                  Expanded(child: Text(t.name)),
                ]),
              ),
            ),
        ],
      );
}

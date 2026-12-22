import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic/collection_value.dart';
import '../logic/wishlist_match.dart';
import '../models/skin_info.dart';
import '../providers/catalog_provider.dart';
import '../providers/offer_price_provider.dart';
import '../providers/riot_provider.dart';
import '../providers/shop_provider.dart';
import '../providers/wishlist_provider.dart';
import '../shell/app_shell.dart';
import '../widgets/catalog_gate.dart';
import '../shell/responsive_grid.dart';
import '../theme/app_theme.dart';
import '../widgets/hud/hud.dart';
import '../widgets/skin_card.dart';

class WishlistPage extends StatelessWidget {
  final DateTime Function() now;

  const WishlistPage({super.key, this.now = DateTime.now});

  Future<void> _add(BuildContext context) async {
    final wishlist = context.read<WishlistProvider>();
    final skin =
        await Navigator.pushNamed(context, '/skin-picker') as SkinInfo?;
    if (skin != null) await wishlist.add(skin.uuid);
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogProvider>();
    final riot = context.watch<RiotProvider>();
    final wishlist = context.watch<WishlistProvider>();
    final shop = context.watch<ShopProvider>().shop;
    final prices = context.watch<OfferPriceProvider?>();
    int? priceOf(String uuid) => prices?.priceOf(catalog.skinById(uuid));
    final onSale = wishlistUuidsInShop(shop, wishlist.uuids, now());
    // 上架中的排在最前面，其餘維持加入順序。
    final items = [
      ...wishlist.items.where((e) => onSale.contains(e.skinUuid)),
      ...wishlist.items.where((e) => !onSale.contains(e.skinUuid)),
    ];
    // 尚未擁有的造型合計；沒看過實際定價的依稀有度推估。
    final need = summarizeSkins([
      for (final e in items)
        if (!riot.isOwned(e.skinUuid))
          if (catalog.skinById(e.skinUuid) case final skin?) skin,
    ], (s) => prices?.priceOf(s));
    final wallet = riot.wallet?.vp;

    return AppShell(
      currentRoute: '/wishlist',
      title: '願望清單',
      subtitle: items.isEmpty ? null : '${items.length} 款',
      actions: [
        IconButton(
          icon: const Icon(Icons.add),
          tooltip: '加入造型',
          onPressed: () => _add(context),
        ),
      ],
      child: CatalogGate(
        child: wishlist.items.isEmpty
            ? EmptyState(
                icon: Icons.star_border,
                title: '願望清單是空的，按 ＋ 加入造型',
                actionLabel: '加入造型',
                onAction: () => _add(context),
              )
            : Column(
                children: [
                  if (need.vp > 0) ...[
                    _Cost(need: need, wallet: wallet),
                    const SizedBox(height: 12),
                  ],
                  Expanded(
                      child: ResponsiveGridView.builder(
                    minTileWidth: 200,
                    childAspectRatio: 0.72,
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final item = items[i];
                      final isOnSale = onSale.contains(item.skinUuid);
                      return Dismissible(
                        key: ValueKey(item.skinUuid),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 24),
                          color: Theme.of(context).colorScheme.errorContainer,
                          child: const Icon(Icons.delete),
                        ),
                        onDismissed: (_) => wishlist.remove(item.skinUuid),
                        child: SkinCard(
                          skin: catalog.skinById(item.skinUuid),
                          price: priceOf(item.skinUuid),
                          highlighted: isOnSale,
                          owned: riot.isOwned(item.skinUuid),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isOnSale)
                                StatusChip(
                                    label: '現在上架中', color: AppColors.warn),
                              IconButton(
                                tooltip: '移出願望清單',
                                icon: const Icon(Icons.close),
                                onPressed: () => wishlist.remove(item.skinUuid),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  )),
                ],
              ),
      ),
    );
  }
}

/// 全部買下要多少 VP；登入時再比對錢包。
class _Cost extends StatelessWidget {
  final ValueSummary need;
  final int? wallet;

  const _Cost({required this.need, required this.wallet});

  @override
  Widget build(BuildContext context) {
    final wallet = this.wallet;
    final short = wallet == null ? 0 : need.vp - wallet;
    final rows = [
      (
        const ValueKey('wishlist-need'),
        '全部買下',
        formatVp(need.vp, estimated: need.estimated)
      ),
      if (wallet != null) ...[
        (const ValueKey('wishlist-wallet'), '目前持有', formatVp(wallet)),
        (
          const ValueKey('wishlist-short'),
          short > 0 ? '還差' : '買完剩下',
          formatVp(short.abs(), estimated: need.estimated)
        ),
      ],
    ];
    return PanelCard(
      child: Column(
        children: [
          for (final (key, label, value) in rows)
            Padding(
              key: key,
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Expanded(
                    child:
                        Text(label, style: TextStyle(color: AppColors.muted))),
                Text(value,
                    style: AppText.tabular(const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w500))),
              ]),
            ),
        ],
      ),
    );
  }
}

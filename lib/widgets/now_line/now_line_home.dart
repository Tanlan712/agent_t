import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/shop_history.dart';
import '../../logic/shop_time.dart';
import '../../models/current_shop.dart';
import '../../providers/catalog_provider.dart';
import '../../providers/match_history_provider.dart';
import '../../providers/match_reference_provider.dart';
import '../../providers/riot_provider.dart';
import '../../providers/shop_history_provider.dart';
import '../../shell/nav/hub_nav.dart' show groupDigits;
import '../../theme/app_fonts.dart';
import '../../theme/app_palette.dart';
import '../accessory_store.dart';
import '../reset_countdown_card.dart' show resetRows;
import '../skin_tile.dart' show SkinIcon;
import 'match_lines.dart';

/// 一個接下來會發生的事件（組合包下架等）。
typedef NowLineBundle = ({
  String name,
  int price,
  DateTime? endsAt,
  VoidCallback? onTap
});

/// L 現在線的首頁：上面是接下來、中間是現在（今日商店）、下面是過去。
/// 寬螢幕改成左（過去）中（現在）右（接下來）三欄。
class NowLineHome extends StatefulWidget {
  final CurrentShop shop;
  final int resetHour;
  final int resetMinute;
  final DateTime Function() now;
  final List<NowLineBundle> bundles;
  final ValueChanged<String> onOpenSkin;

  /// 未登入時的登入區塊；登入後為 null。
  final Widget? login;

  /// 同步按鈕；未登入時為 null。
  final Widget? sync;

  const NowLineHome({
    super.key,
    required this.shop,
    required this.resetHour,
    required this.resetMinute,
    required this.now,
    required this.bundles,
    required this.onOpenSkin,
    this.login,
    this.sync,
  });

  @override
  State<NowLineHome> createState() => _NowLineHomeState();
}

class _NowLineHomeState extends State<NowLineHome> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final riot = context.watch<RiotProvider>();
    final history = context.read<MatchHistoryProvider?>();
    final puuid = riot.isLoggedIn ? riot.session?.puuid : null;
    // 和對戰紀錄頁相同的規則：第一次進入或換帳號時才讀。
    if (history != null &&
        puuid != null &&
        history.loadedFor != puuid &&
        !history.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) history.loadFirstPage();
      });
    }
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  String _left(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final clock =
        '${two(d.inHours % 24)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
    return d.inDays > 0 ? '${d.inDays} 天 $clock' : clock;
  }

  List<Widget> _upcoming(DateTime now) {
    final shop = widget.shop;
    final row =
        resetRows(shop, now, widget.resetHour, widget.resetMinute).first;
    final clock = row.target?.difference(now) ?? Duration.zero;
    final p = context.palette;
    final events = <({Duration left, String label, VoidCallback? onTap})>[
      for (final b in widget.bundles)
        if (b.endsAt != null && b.endsAt!.isAfter(now))
          (
            left: b.endsAt!.difference(now),
            label: '${b.name} 下架・${groupDigits(b.price)} VP',
            onTap: b.onTap
          ),
      if (isNightMarketActive(shop, now))
        (
          left: shop.nightMarketEndsAt!.difference(now),
          label: '夜市結束',
          onTap: null
        ),
    ]..sort((a, b) => b.left.compareTo(a.left)); // 越遠的排越上面
    return [
      for (final e in events)
        _AxisRow(
          time: e.left.inDays > 0
              ? '${e.left.inDays} 天後'
              : '${e.left.inHours} 時後',
          onTap: e.onTap,
          child: Text(e.label, style: TextStyle(color: p.text)),
        ),
      _AxisRow(
        time: '接著',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(row.estimated ? '商店更換（依設定推算）' : '商店更換',
                style: TextStyle(color: p.muted, fontSize: 12)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(_left(clock),
                  key: const ValueKey('now-line-clock'),
                  style: AppFonts.numerals(TextStyle(
                      fontSize: 40,
                      height: 1.1,
                      color: row.estimated ? p.muted : p.text,
                      fontWeight: FontWeight.w500))),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _current(DateTime now) {
    final p = context.palette;
    final shop = widget.shop;
    final catalog = context.watch<CatalogProvider>();
    final riot = context.watch<RiotProvider>();
    final expired = shop.daily.isNotEmpty && !isDailyActive(shop, now);

    Widget band(String title, String trailing, {Key? key}) => Container(
          key: key,
          color: p.buttonFill,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(children: [
            Expanded(
                child: Text(title,
                    style: TextStyle(
                        color: p.onButton, fontWeight: FontWeight.w500))),
            Text(trailing, style: TextStyle(color: p.onButton)),
          ]),
        );

    Widget strip(String uuid, int price, {int? original}) {
      final skin = catalog.skinById(uuid);
      return _AxisRow(
        key: ValueKey('now-skin-$uuid'),
        onTap: () => widget.onOpenSkin(uuid),
        child: SizedBox(
          height: 84,
          child: Row(children: [
            Expanded(child: SkinIcon(url: skin?.iconUrl)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(groupDigits(price),
                      style: AppFonts.numerals(TextStyle(
                          fontSize: 24,
                          color: p.text,
                          fontWeight: FontWeight.w500))),
                  if (original != null)
                    Text('原價 ${groupDigits(original)}',
                        style: TextStyle(color: p.muted, fontSize: 12)),
                  Text(skin?.name ?? '未知造型',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted, fontSize: 12)),
                  if (riot.isOwned(uuid))
                    Text('✓ 已擁有', style: TextStyle(color: p.win, fontSize: 12)),
                ],
              ),
            ),
          ]),
        ),
      );
    }

    final total = shop.daily.fold<int>(0, (a, e) => a + e.price);
    return [
      if (widget.login case final w?) w,
      band('現在・今日商店', shop.daily.isEmpty ? '' : '合計 ${groupDigits(total)}',
          key: const ValueKey('now-line-band')),
      if (expired)
        _AxisRow(child: Text('已過期，請更新', style: TextStyle(color: p.loss))),
      if (shop.daily.isEmpty)
        _AxisRow(child: Text('還沒有同步商店', style: TextStyle(color: p.muted))),
      for (final e in shop.daily) strip(e.skinUuid, e.price),
      if (isNightMarketActive(shop, now)) ...[
        band('夜市', ''),
        for (final e in shop.nightMarket)
          strip(e.skinUuid, e.discountedPrice, original: e.originalPrice),
      ],
      if (widget.sync case final w?)
        Padding(padding: const EdgeInsets.all(8), child: w),
      if (riot.wallet case final w?)
        _AxisRow(
            child: Text(
                'VP ${groupDigits(w.vp)}　輻能點數 ${groupDigits(w.radianite)}　王國幣 ${groupDigits(w.kingdom)}',
                key: const ValueKey('shop-kpi'),
                style: TextStyle(color: p.text))),
      if (shop.accessories.isNotEmpty)
        AccessoryStoreSection(shop: shop, now: now),
    ];
  }

  List<Widget> _past(DateTime now) {
    final p = context.palette;
    final riot = context.watch<RiotProvider>();
    final catalog = context.watch<CatalogProvider>();
    final history = context.watch<MatchHistoryProvider?>();
    final ref = context.watch<MatchReferenceProvider?>();
    final shops = context.watch<ShopHistoryProvider?>();
    final puuid = riot.isLoggedIn ? riot.session?.puuid : null;
    // 換帳號後、新資料讀進來前，不能顯示上一個帳號的內容。
    final mine = history != null && history.loadedFor == puuid;
    final matches = mine ? history.entries : const <MatchEntry>[];
    final days = puuid == null || shops == null
        ? const <ShopDay>[]
        : [
            // 只列已經換掉的商店。
            for (final d in shops.historyOf(puuid).days.reversed)
              if (!d.expiresAt.isAfter(now)) d
          ].take(3).toList();

    final items = <(DateTime, Widget)>[
      if (ref != null)
        for (final e in matches)
          (e.ref.startTime, RrLineRow(entry: e, ref: ref)),
      for (final d in days)
        (
          d.startsAt,
          _AxisRow(
            time: daysAgoLabel(d.startsAt, now),
            onTap: () => Navigator.pushNamed(context, '/shop-history'),
            child: SizedBox(
              height: 48,
              child: Row(children: [
                for (final id in d.skins)
                  Expanded(child: SkinIcon(url: catalog.skinById(id)?.iconUrl)),
              ]),
            ),
          ),
        ),
    ]..sort((a, b) => b.$1.compareTo(a.$1));

    return [
      for (final (_, w) in items) w,
      if (mine && history.isLoading)
        _AxisRow(child: Text('讀取中…', style: TextStyle(color: p.muted))),
      // 登入過期時 loadedFor 會清掉，但錯誤訊息仍要顯示。
      if (puuid != null &&
          history != null &&
          (mine || history.loadedFor == null))
        if (history.error case final e?)
          _AxisRow(
              onTap: history.loadFirstPage,
              child: Text('$e（點一下重試）', style: TextStyle(color: p.loss))),
      _AxisRow(
        key: const ValueKey('now-line-shop-history'),
        onTap: () => Navigator.pushNamed(context, '/shop-history'),
        child: Text('商店紀錄', style: TextStyle(color: p.text)),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final now = widget.now();
    final riot = context.watch<RiotProvider>();
    final history = context.watch<MatchHistoryProvider?>();
    final rank = riot.isLoggedIn && history?.loadedFor == riot.session?.puuid
        ? history?.rank
        : null;
    final ref = context.watch<MatchReferenceProvider?>();
    final header = rank == null || ref == null
        ? null
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('${ref.tier(rank.tier).name}　${rank.rr} RR',
                key: const ValueKey('now-line-rank'),
                style: TextStyle(color: p.text, fontWeight: FontWeight.w500)),
          );
    final upcoming = _upcoming(now);
    final current = _current(now);
    final past = _past(now);

    Widget column(List<Widget> children) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: children);

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 900;
      return ListView(
        key: const ValueKey('now-line-home'),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (header != null) header,
          if (wide)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 3, child: column(past)),
              const SizedBox(width: 16),
              Expanded(flex: 4, child: column(current)),
              const SizedBox(width: 16),
              Expanded(flex: 3, child: column(upcoming)),
            ])
          else ...[
            ...upcoming,
            ...current,
            ...past,
          ],
        ],
      );
    });
  }
}

/// 時間軸上的一列：左側 56 寬的時間刻度與直線，右側內容。
class _AxisRow extends StatelessWidget {
  final String? time;
  final Widget child;
  final VoidCallback? onTap;

  const _AxisRow({super.key, this.time, required this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      child: DecoratedBox(
        decoration:
            BoxDecoration(border: Border(bottom: BorderSide(color: p.outline))),
        // 不用 IntrinsicHeight：圖片元件裡有 LayoutBuilder，量不到固有高度。
        child: Stack(children: [
          Positioned(
              left: 55,
              top: 0,
              bottom: 0,
              child: ColoredBox(
                  color: p.outline, child: const SizedBox(width: 1))),
          Row(children: [
            SizedBox(
              width: 56,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(time ?? '',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: p.muted, fontSize: 12)),
              ),
            ),
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Align(
                      alignment: Alignment.centerLeft,
                      heightFactor: 1,
                      child: child),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

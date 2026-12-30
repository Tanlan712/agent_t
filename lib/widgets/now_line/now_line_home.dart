import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/shop_time.dart';
import '../../models/current_shop.dart';
import '../../providers/catalog_provider.dart';
import '../../providers/match_history_provider.dart';
import '../../providers/match_reference_provider.dart';
import '../../providers/riot_provider.dart';
import '../../shell/nav/hub_nav.dart' show groupDigits;
import '../../theme/app_fonts.dart';
import '../../theme/app_palette.dart';
import '../../services/riot_client.dart' show ItemTypes;
import '../../providers/progress_provider.dart';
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

/// L 現在線的首頁：一條商店 24 小時時間線，下面是大圖的今日商店。
/// 沒有資料的段落整段不出現，不留空欄。
class NowLineHome extends StatefulWidget {
  final CurrentShop shop;
  final int resetHour;
  final int resetMinute;
  final DateTime Function() now;
  final List<NowLineBundle> bundles;
  final ValueChanged<String> onOpenSkin;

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
    this.sync,
  });

  @override
  State<NowLineHome> createState() => _NowLineHomeState();
}

class _NowLineHomeState extends State<NowLineHome> {
  late final Timer _tick;
  bool _askedRef = false;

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

  /// 最上面一行：登入狀態或牌位，加上唯一的動作。VP 已在頁首，這裡不重複。
  Widget _status(RiotProvider riot) {
    final p = context.palette;
    final history = context.watch<MatchHistoryProvider?>();
    final ref = context.watch<MatchReferenceProvider?>();
    final rank = riot.isLoggedIn && history?.loadedFor == riot.session?.puuid
        ? history?.rank
        : null;
    final wallet = riot.wallet;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(children: [
        Expanded(
          child: !riot.isLoggedIn
              ? Text('未登入', style: TextStyle(color: p.muted))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (rank != null && ref != null)
                      Text('${ref.tier(rank.tier).name}　${rank.rr} RR',
                          key: const ValueKey('now-line-rank'),
                          style: TextStyle(
                              color: p.text, fontWeight: FontWeight.w500)),
                    if (wallet != null)
                      Text(
                          '輻能點數 ${groupDigits(wallet.radianite)}　王國幣 ${groupDigits(wallet.kingdom)}',
                          key: const ValueKey('shop-kpi'),
                          style: TextStyle(color: p.muted, fontSize: 12)),
                  ],
                ),
        ),
        const SizedBox(width: 12),
        if (riot.isLoggedIn)
          if (widget.sync case final w?) w else const SizedBox.shrink()
        else
          FilledButton(
            key: const ValueKey('now-line-login'),
            onPressed: () => Navigator.pushNamed(context, '/riot-login'),
            child: const Text('登入 Riot'),
          ),
      ]),
    );
  }

  /// 時間線：這一輪商店的 24 小時。左端是之前，紅色走到「現在」，右端是換新商店。
  Widget _rail(DateTime now, bool wide) {
    final p = context.palette;
    final shop = widget.shop;
    final row =
        resetRows(shop, now, widget.resetHour, widget.resetMinute).first;
    final left = row.target?.difference(now) ?? Duration.zero;
    final done = (1 - left.inSeconds / Duration.secondsPerDay).clamp(0.0, 1.0);
    final events = <(Duration, String, VoidCallback?)>[
      if (isNightMarketActive(shop, now))
        (shop.nightMarketEndsAt!.difference(now), '夜市結束', null),
      for (final b in widget.bundles)
        if (b.endsAt != null && b.endsAt!.isAfter(now))
          (b.endsAt!.difference(now), '${b.name} 下架', b.onTap),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final label = TextStyle(color: p.muted, fontSize: 12);
    const markerWidth = 44.0;

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            InkWell(
              key: const ValueKey('now-line-shop-history'),
              onTap: () => Navigator.pushNamed(context, '/shop-history'),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Align(
                  widthFactor: 1,
                  alignment: Alignment.bottomLeft,
                  child: Text('‹ 之前的商店',
                      style: TextStyle(color: p.text, fontSize: 14)),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(row.estimated ? '商店更換（推算）' : '商店更換', style: label),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(_left(left),
                        key: const ValueKey('now-line-clock'),
                        style: AppFonts.numerals(TextStyle(
                            fontSize: wide ? 44 : 32,
                            height: 1.1,
                            color: p.text,
                            fontWeight: FontWeight.w500))),
                  ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 4),
          LayoutBuilder(builder: (context, c) {
            final x = (c.maxWidth * done - markerWidth / 2)
                .clamp(0.0, c.maxWidth - markerWidth);
            return SizedBox(
              height: 24,
              child: Stack(children: [
                Positioned(
                    left: 0,
                    right: 0,
                    top: 10,
                    height: 4,
                    child: ColoredBox(color: p.outline)),
                Positioned(
                    left: 0,
                    width: c.maxWidth * done,
                    top: 10,
                    height: 4,
                    child: ColoredBox(color: p.buttonFill)),
                Positioned(
                  left: x,
                  width: markerWidth,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    key: const ValueKey('now-line-marker'),
                    alignment: Alignment.center,
                    color: p.buttonFill,
                    child: Text('現在',
                        style: TextStyle(
                            color: p.onButton,
                            fontSize: 12,
                            fontWeight: FontWeight.w500)),
                  ),
                ),
              ]),
            );
          }),
          if (events.isNotEmpty)
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 16,
              children: [
                for (final e in events)
                  InkWell(
                    onTap: e.$3,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                          '${e.$1.inDays > 0 ? '${e.$1.inDays} 天後' : '${e.$1.inHours} 時後'}　${e.$2}',
                          style: label),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// 商店的一格：造型圖佔滿，名稱和價格是大字。
  Widget _tile(String uuid, int price,
      {int? original, required bool stale, required double height}) {
    final p = context.palette;
    final skin = context.watch<CatalogProvider>().skinById(uuid);
    final owned = context.watch<RiotProvider>().isOwned(uuid);
    return Material(
      key: ValueKey('now-skin-$uuid'),
      color: p.surface,
      shape: Border.all(color: p.outline),
      child: InkWell(
        onTap: () => widget.onOpenSkin(uuid),
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  // 過期的商店圖片調淡，文字維持原本對比。
                  child: Opacity(
                      opacity: stale ? 0.7 : 1,
                      child: SkinIcon(url: skin?.iconUrl)),
                ),
                const SizedBox(height: 8),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (owned)
                          Text('✓ 已擁有',
                              style: TextStyle(color: p.win, fontSize: 12)),
                        Text(skin?.name ?? '未知造型',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.text, fontSize: 16)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (original != null)
                        Text('原價 ${groupDigits(original)}',
                            style: TextStyle(color: p.muted, fontSize: 12)),
                      Text(groupDigits(price),
                          style: AppFonts.numerals(TextStyle(
                              fontSize: 32,
                              height: 1.1,
                              color: p.text,
                              fontWeight: FontWeight.w500))),
                    ],
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _grid(List<Widget> tiles, int columns) {
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += columns) {
      rows.add(Padding(
        padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
        child: Row(children: [
          for (var j = 0; j < columns; j++) ...[
            if (j > 0) const SizedBox(width: 8),
            Expanded(
                child: i + j < tiles.length ? tiles[i + j] : const SizedBox()),
          ],
        ]),
      ));
    }
    return Column(children: rows);
  }

  Widget _heading(String title,
      {String trailing = '', Color? color, Key? key, double top = 24}) {
    final p = context.palette;
    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.fromLTRB(0, top, 0, 8),
      decoration:
          BoxDecoration(border: Border(bottom: BorderSide(color: p.text))),
      child: Row(children: [
        Expanded(
            child: Text(title,
                style: TextStyle(
                    color: p.text, fontSize: 20, fontWeight: FontWeight.w500))),
        Text(trailing, style: TextStyle(color: color ?? p.muted)),
      ]),
    );
  }

  /// 打過的對戰；沒有就整段不出現。
  List<Widget> _matches() {
    final p = context.palette;
    final riot = context.watch<RiotProvider>();
    final history = context.watch<MatchHistoryProvider?>();
    final ref = context.watch<MatchReferenceProvider?>();
    final puuid = riot.isLoggedIn ? riot.session?.puuid : null;
    if (puuid == null || history == null || ref == null) return const [];
    // 換帳號後、新資料讀進來前，不能顯示上一個帳號的內容。
    final mine = history.loadedFor == puuid;
    // 登入過期時 loadedFor 會清掉，但錯誤訊息仍要顯示。
    final error = mine || history.loadedFor == null ? history.error : null;
    final entries = mine ? history.entries : const <MatchEntry>[];
    if (entries.isEmpty && error == null) return const [];
    return [
      _heading('打過的'),
      for (final e in entries) RrLineRow(entry: e, ref: ref),
      if (error != null)
        TextButton(
            onPressed: history.loadFirstPage,
            child: Text('$error（點一下重試）', style: TextStyle(color: p.loss))),
    ];
  }

  List<Widget> _accessories(DateTime now, int columns) {
    final p = context.palette;
    final shop = widget.shop;
    if (shop.accessories.isEmpty) return const [];
    final progress = context.watch<ProgressProvider?>();
    final ref = progress?.ref;
    // 配件名稱與圖示來自公開資料（valorant-api），不送 Riot 請求。
    // 商店資料可能比畫面晚到，所以在這裡要，只要一次。
    if (ref == null && !_askedRef && progress != null) {
      _askedRef = true;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => progress.ensureReference());
    }
    final end = shop.accessoryEndsAt;
    return [
      _heading('配件商店',
          trailing: end == null
              ? ''
              : end.isAfter(now)
                  ? '剩 ${end.difference(now).inDays} 天'
                  : '已過期'),
      _grid([
        for (final e in shop.accessories)
          Container(
            key: ValueKey('accessory-${e.itemId}'),
            height: 64,
            decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: p.outline))),
            child: Row(children: [
              SizedBox(
                width: 48,
                height: 48,
                child: e.itemTypeId == ItemTypes.title
                    ? Icon(Icons.text_fields, color: p.muted)
                    : SkinIcon(url: accessoryRef(e, ref)?.iconUrl),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(accessoryRef(e, ref)?.name ?? '讀取名稱中…',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.text)),
              ),
              Text('${groupDigits(e.price)} 王國幣',
                  style: TextStyle(color: p.muted, fontSize: 13)),
            ]),
          ),
      ], columns),
    ];
  }

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final now = widget.now();
    final riot = context.watch<RiotProvider>();
    final shop = widget.shop;
    final stale = shop.daily.isNotEmpty && !isDailyActive(shop, now);
    final total = shop.daily.fold<int>(0, (a, e) => a + e.price);

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 720;
      // 時間線下方有夜市或組合包事件時多一行。
      final chrome = isNightMarketActive(shop, now) ||
              widget.bundles.any((b) => b.endsAt?.isAfter(now) ?? false)
          ? 245
          : 220;
      final columns = wide ? 2 : 1;
      // 寬螢幕讓四款在第一屏看完（扣掉時間軸與標題後分成兩列）。
      final height =
          wide ? ((c.maxHeight - chrome) / 2).clamp(150.0, 280.0) : 200.0;
      return ListView(
        key: const ValueKey('now-line-home'),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _status(riot),
          _rail(now, wide),
          _heading(stale ? '上次同步的商店' : '今日商店',
              key: const ValueKey('now-line-band'),
              top: 0,
              color: stale ? p.loss : null,
              trailing: [
                if (stale) '已過期，請更新',
                if (shop.daily.isNotEmpty) '合計 ${groupDigits(total)}',
              ].join('　')),
          if (shop.daily.isEmpty)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text('還沒有同步商店', style: TextStyle(color: p.muted))),
          _grid([
            for (final e in shop.daily)
              _tile(e.skinUuid, e.price, stale: stale, height: height),
          ], columns),
          if (isNightMarketActive(shop, now)) ...[
            const SizedBox(height: 16),
            _heading('夜市', top: 0),
            _grid([
              for (final e in shop.nightMarket)
                _tile(e.skinUuid, e.discountedPrice,
                    original: e.originalPrice, stale: false, height: height),
            ], wide ? 3 : 1),
          ],
          ..._matches(),
          ..._accessories(now, columns),
        ],
      );
    });
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../logic/shop_time.dart';
import '../models/current_shop.dart';
import '../models/skin_info.dart';
import '../models/skin_options.dart';
import '../screens/details/bundle_detail_page.dart' show BundleCatalogLoader;
import '../shell/nav/hub_nav.dart' show groupDigits;
import '../theme/app_fonts.dart';
import '../theme/app_palette.dart';
import 'hud/hud.dart';
import 'reset_countdown_card.dart' show resetRows;
import 'skin_tile.dart' show SkinIcon;

/// K Avaritia 商店頁最上方：KPI 列（距離重置每秒更新）與「每日商店」標題、同步按鈕。
/// 還沒同步到實際時間時，倒數依設定的刷新時間推算、用次要字色。
class ShopHero extends StatefulWidget {
  final CurrentShop shop;
  final int resetHour;
  final int resetMinute;
  final DateTime Function() now;
  final int? walletVp;

  /// 同步按鈕；未登入時為 null（不顯示）。
  final Widget? action;

  const ShopHero({
    super.key,
    required this.shop,
    required this.resetHour,
    required this.resetMinute,
    this.now = DateTime.now,
    this.walletVp,
    this.action,
  });

  @override
  State<ShopHero> createState() => _ShopHeroState();
}

class _ShopHeroState extends State<ShopHero> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shop = widget.shop;
    final now = widget.now();
    final row =
        resetRows(shop, now, widget.resetHour, widget.resetMinute).first;
    final expired = shop.daily.isNotEmpty && !isDailyActive(shop, now);
    final left = row.target?.difference(now) ?? Duration.zero;
    String two(int n) => n.toString().padLeft(2, '0');
    final clock =
        '${two(left.inHours)}:${two(left.inMinutes % 60)}:${two(left.inSeconds % 60)}';
    final vp = widget.walletVp;
    final nightEnds = isNightMarketActive(shop, now)
        ? shop.nightMarketEndsAt!.difference(now)
        : null;
    final tiles = <Widget>[
      _Fact(
          label: '距離重置',
          value: clock,
          valueKey: const ValueKey('shop-hero-clock'),
          muted: row.estimated,
          accent: true),
      if (vp != null) _Fact(label: 'VP 餘額', value: groupDigits(vp)),
      if (shop.daily.isNotEmpty)
        _Fact(
            label: '今日合計',
            value: groupDigits(shop.daily.fold<int>(0, (a, e) => a + e.price))),
      if (nightEnds != null)
        _Fact(
            label: '夜市剩餘',
            value: '${nightEnds.inDays} 天 ${nightEnds.inHours % 24} 時'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(builder: (context, c) {
          // 手機兩欄，較寬時排成一列。
          final perRow = c.maxWidth < 600 ? 2 : tiles.length;
          const gap = 12.0;
          final width = (c.maxWidth - gap * (perRow - 1)) / perRow;
          return Wrap(spacing: gap, runSpacing: gap, children: [
            for (final t in tiles)
              SizedBox(width: width.floorToDouble(), child: t),
          ]);
        }),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('每日商店',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                        color: p.text)),
                if (expired) Text('已過期，請更新', style: TextStyle(color: p.loss)),
              ],
            ),
          ),
          if (widget.action != null) ...[
            const SizedBox(width: 12),
            widget.action!,
          ],
        ]),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  final String label;
  final String value;
  final Key? valueKey;
  final bool muted;
  final bool accent;

  const _Fact(
      {required this.label,
      required this.value,
      this.valueKey,
      this.muted = false,
      this.accent = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration:
          BoxDecoration(color: p.surface, border: Border.all(color: p.outline)),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            border: Border(
                top: BorderSide(
                    color: accent ? p.primary : Colors.transparent, width: 2))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
            SizedBox(
                height: 40,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value,
                      key: valueKey,
                      style: AppFonts.numerals(TextStyle(
                          fontSize: 28,
                          height: 1.2,
                          fontWeight: FontWeight.w500,
                          color: muted ? p.muted : p.text))),
                )),
          ],
        ),
      ),
    );
  }
}

/// 每日商店的一款造型。
class DailyPick {
  final String uuid;
  final SkinInfo? skin;
  final int price;
  final bool owned;
  final bool wished;

  const DailyPick(
      {required this.uuid,
      required this.skin,
      required this.price,
      this.owned = false,
      this.wished = false});
}

/// K Avaritia 的每日商店：左邊是選中造型的大圖、炫彩切換、買完剩多少或還差多少 VP，
/// 右邊（手機在下方）是今天幾款的清單，點一列就換大圖。
class DailyShowcase extends StatefulWidget {
  final List<DailyPick> picks;
  final int? walletVp;
  final BundleCatalogLoader loader;
  final ValueChanged<String> onOpen;

  const DailyShowcase({
    super.key,
    required this.picks,
    required this.walletVp,
    required this.loader,
    required this.onOpen,
  });

  @override
  State<DailyShowcase> createState() => _DailyShowcaseState();
}

class _DailyShowcaseState extends State<DailyShowcase> {
  String? _selected;
  int _chroma = 0;

  /// 造型 uuid → 炫彩；讀取失敗時保持空的，只顯示基本款。
  Map<String, List<SkinChromaOption>> _chromas = const {};

  @override
  void initState() {
    super.initState();
    _loadChromas();
  }

  Future<void> _loadChromas() async {
    try {
      final data = await widget.loader.load();
      if (!mounted) return;
      setState(() => _chromas = {
            for (final s in data.skins)
              s.uuid: [
                for (final c in s.chromas)
                  SkinChromaOption(
                      name: c.name, image: c.image, swatch: c.swatch),
              ],
          });
    } catch (_) {
      // 沒有炫彩資料時仍可看基本款與開啟詳細頁。
    }
  }

  void _select(String uuid) => setState(() {
        _selected = uuid;
        _chroma = 0;
      });

  @override
  Widget build(BuildContext context) {
    // 商店更新後原本選的造型可能不在了，退回第一款。
    final current = widget.picks.firstWhere((d) => d.uuid == _selected,
        orElse: () => widget.picks.first);
    final chromas = _chromas[current.uuid] ?? const <SkinChromaOption>[];
    final preview = _Preview(
      pick: current,
      chromas: chromas,
      chroma: _chroma < chromas.length ? _chroma : 0,
      walletVp: widget.walletVp,
      onChroma: (i) => setState(() => _chroma = i),
      onOpen: () => widget.onOpen(current.uuid),
    );
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 760;
      final list = _list(current.uuid);
      if (!wide) {
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [preview, const SizedBox(height: 16), list]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 8, child: preview),
        const SizedBox(width: 16),
        Expanded(flex: 4, child: list),
      ]);
    });
  }

  Widget _list(String selected) {
    final p = context.palette;
    return Container(
      decoration:
          BoxDecoration(color: p.surface, border: Border.all(color: p.outline)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < widget.picks.length; i++) ...[
            if (i > 0) Divider(height: 1, color: p.outline),
            _Row(
              key: ValueKey('shop-skin-${widget.picks[i].uuid}'),
              pick: widget.picks[i],
              selected: widget.picks[i].uuid == selected,
              onTap: () => _select(widget.picks[i].uuid),
            ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final DailyPick pick;
  final bool selected;
  final VoidCallback onTap;

  const _Row(
      {super.key,
      required this.pick,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final skin = pick.skin;
    final (tag, tagColor) = pick.owned
        ? ('已擁有', p.win)
        : pick.wished
            ? ('願望清單', p.warn)
            : (skin?.tier.label ?? '', p.muted);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: p.surface,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 84),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            // 沒選中的列用透明框，切換時內容不位移。
            decoration: BoxDecoration(
                border: Border.all(
                    color: selected ? p.primary : Colors.transparent,
                    width: 2)),
            child: Row(children: [
              SizedBox(
                  width: 80,
                  height: 44,
                  child: Center(child: SkinIcon(url: skin?.iconUrl))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(skin?.name ?? '未知造型',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: p.text, fontWeight: FontWeight.w500)),
                    if (tag.isNotEmpty)
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                            width: 8,
                            height: 8,
                            color: skin?.tier.color ?? p.outline),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(tag,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: tagColor)),
                        ),
                      ]),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text('${groupDigits(pick.price)} VP',
                  style: AppFonts.numerals(TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                      color: p.text))),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  final DailyPick pick;
  final List<SkinChromaOption> chromas;
  final int chroma;
  final int? walletVp;
  final ValueChanged<int> onChroma;
  final VoidCallback onOpen;

  const _Preview({
    required this.pick,
    required this.chromas,
    required this.chroma,
    required this.walletVp,
    required this.onChroma,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final skin = pick.skin;
    final image =
        skinImageFor(const [], chromas, 0, chroma, fallback: skin?.iconUrl);
    final vp = walletVp;
    final left = vp == null ? null : vp - pick.price;
    return PanelCard(
      key: const ValueKey('shop-preview'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 手機上清單在大圖下面，所以價格跟著大圖放，不用來回捲。
          Row(children: [
            Expanded(
              child: Text(skin?.name ?? '未知造型',
                  key: const ValueKey('shop-preview-name'),
                  style: TextStyle(color: p.text, fontWeight: FontWeight.w500)),
            ),
            const SizedBox(width: 12),
            Text('${groupDigits(pick.price)} VP',
                key: const ValueKey('shop-preview-price'),
                style: AppFonts.numerals(TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w500, color: p.text))),
          ]),
          const SizedBox(height: 12),
          Container(
            height: MediaQuery.sizeOf(context).width >= 600 ? 260 : 160,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: p.background, border: Border.all(color: p.outline)),
            child: Center(child: SkinIcon(url: image)),
          ),
          if (chromas.length > 1) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < chromas.length; i++)
                Tooltip(
                  message: chromas[i].name.isEmpty
                      ? (i == 0 ? '基本款' : '炫彩 $i')
                      : chromas[i].name,
                  child: InkWell(
                    key: ValueKey('shop-chroma-$i'),
                    onTap: () => onChroma(i),
                    child: Container(
                      width: 44,
                      height: 44,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                          border: Border.all(
                              color: i == chroma ? p.primary : p.outline,
                              width: 2)),
                      child: chromas[i].swatch == null
                          ? Center(child: Text('${i + 1}'))
                          : SkinIcon(url: chromas[i].swatch, fit: BoxFit.cover),
                    ),
                  ),
                ),
            ]),
          ],
          if (pick.owned || left != null) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: p.outline),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: Text(
                    pick.owned
                        ? '已擁有'
                        : left! < 0
                            ? '還差'
                            : '買完剩下',
                    style: TextStyle(
                        fontSize: 13, color: pick.owned ? p.win : p.muted)),
              ),
              if (!pick.owned)
                Text('${groupDigits(left!.abs())} VP',
                    key: const ValueKey('shop-preview-left'),
                    style: AppFonts.numerals(TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w500,
                        color: p.text))),
            ]),
          ],
          const SizedBox(height: 12),
          OutlinedButton(
            key: const ValueKey('shop-preview-open'),
            onPressed: onOpen,
            child: const Text('等級與影片'),
          ),
        ],
      ),
    );
  }
}

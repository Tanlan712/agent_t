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
import '../theme/web_bold.dart';
import 'hud/hud.dart';
import 'reset_countdown_card.dart' show resetRows;
import 'skin_tile.dart' show SkinIcon;

/// K Avaritia 商店頁最上方：每日商店的大倒數（每秒更新）與同步按鈕，下緣 3px 主色線。
/// 還沒同步到實際時間時，倒數依設定的刷新時間推算、用次要字色。
class ShopHero extends StatefulWidget {
  final CurrentShop shop;
  final int resetHour;
  final int resetMinute;
  final DateTime Function() now;

  /// 同步按鈕；未登入時為 null（不顯示）。
  final Widget? action;

  const ShopHero({
    super.key,
    required this.shop,
    required this.resetHour,
    required this.resetMinute,
    this.now = DateTime.now,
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
    final now = widget.now();
    final row =
        resetRows(widget.shop, now, widget.resetHour, widget.resetMinute).first;
    final expired =
        widget.shop.daily.isNotEmpty && !isDailyActive(widget.shop, now);
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final left = row.target?.difference(now) ?? Duration.zero;
    String two(int n) => n.toString().padLeft(2, '0');
    final clock =
        '${two(left.inHours)}:${two(left.inMinutes % 60)}:${two(left.inSeconds % 60)}';
    return Container(
      padding: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: p.primary, width: 3))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('每日商店',
                    style: webSafeBold(TextStyle(
                        fontSize: 15,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                        color: p.text))),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(clock,
                      key: const ValueKey('shop-hero-clock'),
                      style: AppFonts.numerals(TextStyle(
                          fontSize: wide ? 84 : 56,
                          height: 0.95,
                          fontWeight: FontWeight.w700,
                          color: row.estimated ? p.muted : p.text))),
                ),
                if (expired) ...[
                  const SizedBox(height: 4),
                  Text('已過期，請更新', style: TextStyle(color: p.loss)),
                ],
              ],
            ),
          ),
          if (widget.action != null) ...[
            const SizedBox(width: 12),
            widget.action!,
          ],
        ],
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

/// K Avaritia 的每日商店：左邊 2×2 相連的格子，點一格就在右邊（手機在下方）
/// 顯示大圖、炫彩切換，以及買完剩多少或還差多少 VP。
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
      final grid = _grid(current.uuid, wide ? 130 : 72);
      if (!wide) {
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [grid, const SizedBox(height: 16), preview]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 8, child: grid),
        const SizedBox(width: 16),
        Expanded(flex: 4, child: preview),
      ]);
    });
  }

  Widget _grid(String selected, double imageHeight) {
    final p = context.palette;
    final rows = <Widget>[];
    for (var i = 0; i < widget.picks.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 1));
      rows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var j = i; j < i + 2; j++) ...[
            if (j > i) const SizedBox(width: 1),
            Expanded(
              child: j < widget.picks.length
                  ? _Cell(
                      key: ValueKey('shop-skin-${widget.picks[j].uuid}'),
                      pick: widget.picks[j],
                      selected: widget.picks[j].uuid == selected,
                      imageHeight: imageHeight,
                      onTap: () => _select(widget.picks[j].uuid),
                    )
                  : ColoredBox(color: p.surface),
            ),
          ],
        ]),
      ));
    }
    // 底色就是格線的顏色，格子之間留 1px。
    return Container(
      decoration:
          BoxDecoration(color: p.outline, border: Border.all(color: p.outline)),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
    );
  }
}

class _Cell extends StatelessWidget {
  final DailyPick pick;
  final bool selected;
  final double imageHeight;
  final VoidCallback onTap;

  const _Cell(
      {super.key,
      required this.pick,
      required this.selected,
      required this.imageHeight,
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
        shape: RoundedRectangleBorder(
            side: selected
                ? BorderSide(color: p.primary, width: 2)
                : BorderSide.none),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Container(
                      width: 10,
                      height: 10,
                      color: skin?.tier.color ?? p.outline),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(tag,
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: tagColor)),
                  ),
                ]),
                const SizedBox(height: 8),
                SizedBox(
                    height: imageHeight,
                    child: Center(child: SkinIcon(url: skin?.iconUrl))),
                const SizedBox(height: 8),
                Text(skin?.name ?? '未知造型',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style:
                        TextStyle(color: p.text, fontWeight: FontWeight.w500)),
                Text('${groupDigits(pick.price)} VP',
                    style: AppFonts.numerals(TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: p.text))),
              ],
            ),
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
          Text(skin?.name ?? '未知造型',
              key: const ValueKey('shop-preview-name'),
              style: TextStyle(color: p.text, fontWeight: FontWeight.w500)),
          const SizedBox(height: 12),
          Container(
            height: 150,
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
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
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

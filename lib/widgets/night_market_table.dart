import 'package:flutter/material.dart';

import '../models/skin_info.dart';
import '../shell/nav/hub_nav.dart' show groupDigits;
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import 'skin_tile.dart' show SkinIcon;

/// 夜市的一列。
class NightRow {
  final String uuid;
  final SkinInfo? skin;
  final int price;
  final int originalPrice;
  final bool owned;
  final bool wished;

  const NightRow(
      {required this.uuid,
      required this.skin,
      required this.price,
      required this.originalPrice,
      this.owned = false,
      this.wished = false});

  int get discount =>
      originalPrice <= 0 ? 0 : ((1 - price / originalPrice) * 100).round();
}

enum _Sort { discount, price }

/// K Avaritia 的夜市：可依折扣或價格排序的資料表，點一列開造型詳細頁。
/// 手機不顯示原價欄。
class NightMarketTable extends StatefulWidget {
  final List<NightRow> rows;
  final ValueChanged<String> onOpen;

  const NightMarketTable({super.key, required this.rows, required this.onOpen});

  @override
  State<NightMarketTable> createState() => _NightMarketTableState();
}

class _NightMarketTableState extends State<NightMarketTable> {
  _Sort _sort = _Sort.discount;
  bool _descending = true;

  void _toggle(_Sort s) => setState(() {
        _descending = _sort == s ? !_descending : true;
        _sort = s;
      });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final rows = [...widget.rows]..sort((a, b) {
        final c = _sort == _Sort.discount
            ? a.discount.compareTo(b.discount)
            : a.price.compareTo(b.price);
        return _descending ? -c : c;
      });
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 600;
      return Container(
        decoration: BoxDecoration(
            color: p.surface, border: Border.all(color: p.outline)),
        child: Column(children: [
          SizedBox(
            height: 44,
            child: Row(children: [
              const SizedBox(width: 12),
              Expanded(child: Text('造型', style: AppText.label)),
              _header(_Sort.discount, '折扣', wide ? 72 : 52),
              if (wide)
                SizedBox(
                    width: 88,
                    child: Text('原價',
                        textAlign: TextAlign.right, style: AppText.label)),
              _header(_Sort.price, '夜市價', wide ? 100 : 80),
              const SizedBox(width: 12),
            ]),
          ),
          for (final r in rows) ...[
            Divider(height: 1, color: p.outline),
            _row(r, wide),
          ],
        ]),
      );
    });
  }

  Widget _header(_Sort sort, String label, double width) {
    final p = context.palette;
    final active = _sort == sort;
    return SizedBox(
      width: width,
      height: 44,
      child: InkWell(
        key: ValueKey('night-sort-${sort.name}'),
        onTap: () => _toggle(sort),
        child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          Text(label,
              style: AppText.label.copyWith(color: active ? p.text : p.muted)),
          Icon(
              !active
                  ? Icons.unfold_more
                  : _descending
                      ? Icons.arrow_downward
                      : Icons.arrow_upward,
              size: 14,
              color: active ? p.text : p.muted),
        ]),
      ),
    );
  }

  Widget _row(NightRow r, bool wide) {
    final p = context.palette;
    final number = AppText.tabular(TextStyle(fontSize: 13, color: p.text));
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: ValueKey('shop-night-${r.uuid}'),
        onTap: () => widget.onOpen(r.uuid),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(children: [
            const SizedBox(width: 12),
            SizedBox(
                width: wide ? 72 : 48,
                height: 32,
                child: SkinIcon(url: r.skin?.iconUrl)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(r.skin?.name ?? '未知造型',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: p.text)),
                  if (r.owned)
                    Text('已擁有', style: TextStyle(fontSize: 12, color: p.win))
                  else if (r.wished)
                    Text('願望清單', style: TextStyle(fontSize: 12, color: p.warn)),
                ],
              ),
            ),
            SizedBox(
                width: wide ? 72 : 52,
                child: Text('-${r.discount}%',
                    textAlign: TextAlign.right, style: number)),
            if (wide)
              SizedBox(
                  width: 88,
                  child: Text(groupDigits(r.originalPrice),
                      textAlign: TextAlign.right,
                      style: number.copyWith(color: p.muted))),
            SizedBox(
                width: wide ? 100 : 80,
                child: Text('${groupDigits(r.price)} VP',
                    textAlign: TextAlign.right, style: number)),
            const SizedBox(width: 12),
          ]),
        ),
      ),
    );
  }
}

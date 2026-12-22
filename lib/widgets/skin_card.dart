import 'package:flutter/material.dart';

import '../models/skin_info.dart';
import '../theme/app_style.dart';
import '../theme/app_theme.dart';
import 'skin_tile.dart' show SkinIcon;
import 'tier_badge.dart';
import '../theme/web_bold.dart';

/// 直式造型卡片（網格用）：大圖在上，名稱、武器、稀有度、價格在下。
/// [skin] 為 null 時顯示「未知造型」。
class SkinCard extends StatelessWidget {
  final SkinInfo? skin;
  final int? price;
  final int? originalPrice;
  final bool highlighted;
  final bool owned;
  final VoidCallback? onTap;
  final Widget? trailing;

  const SkinCard({
    super.key,
    required this.skin,
    this.price,
    this.originalPrice,
    this.highlighted = false,
    this.owned = false,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final skin = this.skin;
    final textTheme = Theme.of(context).textTheme;
    // K：方角、純色底（不用漸層）。
    final square = context.appStyle.card == CardVariant.square;
    // 圓角卡片，底部稀有度色條。
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius:
            BorderRadius.all(Radius.circular(square ? 0 : AppRadius.card)),
        side: highlighted
            ? BorderSide(color: AppColors.wishlistGold, width: 3)
            : BorderSide(color: AppColors.outline),
      ),
      // Ink：漸層畫在 Material 上，InkWell 的水波與焦點高亮才看得到。
      child: Ink(
        decoration: BoxDecoration(
          border: Border(
              bottom: BorderSide(
                  color: skin?.tier.color ?? AppColors.outline, width: 3)),
          gradient: skin == null || square
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    skin.tier.color.withOpacity(0.10),
                    AppColors.surface,
                  ],
                ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Center(child: SkinIcon(url: skin?.iconUrl)),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      skin?.name ?? '未知造型',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (skin != null)
                          Text(skin.weaponName,
                              style: textTheme.bodySmall
                                  ?.copyWith(color: AppColors.muted)),
                        if (skin != null) TierBadge(tier: skin.tier),
                        if (owned)
                          Text('已擁有',
                              style: webSafeBold(TextStyle(
                                  color: AppColors.owned,
                                  fontWeight: FontWeight.bold))),
                        if (highlighted)
                          Text('★ 願望清單',
                              style: webSafeBold(TextStyle(
                                  color: AppColors.wishlistGold,
                                  fontWeight: FontWeight.bold))),
                      ],
                    ),
                    if (price != null) ...[
                      const SizedBox(height: 6),
                      // 窄卡片（手機一列兩張）放不下原價＋特價時縮小，不溢出。
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          children: [
                            if (originalPrice != null) ...[
                              Text('$originalPrice',
                                  style: textTheme.bodySmall?.copyWith(
                                      color: AppColors.muted,
                                      decoration: TextDecoration.lineThrough)),
                              const SizedBox(width: 6),
                            ],
                            Text('$price',
                                style: textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold)),
                            const SizedBox(width: 4),
                            Text('VP',
                                style: textTheme.bodySmall
                                    ?.copyWith(color: AppColors.muted)),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null)
                Positioned(top: 4, right: 12, child: trailing!),
            ],
          ),
        ),
      ),
    );
  }
}

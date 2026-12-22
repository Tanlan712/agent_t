import '../models/skin_info.dart';
import '../models/tier.dart';
import 'default_price.dart';

/// 造型的 VP 價值；[estimated] 代表沒有看過實際定價，是依稀有度推估的。
typedef SkinValue = ({int vp, bool estimated});

bool isMeleeSkin(SkinInfo s) =>
    s.weaponName.contains('近戰') || s.weaponName.toLowerCase() == 'melee';

/// 近戰造型的常見定價（推估值）。
int defaultMeleePrice(Tier tier) => switch (tier) {
      Tier.select => 1750,
      Tier.deluxe => 2550,
      Tier.premium => 3550,
      Tier.exclusive => 4350,
      Tier.ultra => 4950,
    };

SkinValue skinValue(SkinInfo skin, int? realPrice) => realPrice != null
    ? (vp: realPrice, estimated: false)
    : (
        vp: isMeleeSkin(skin)
            ? defaultMeleePrice(skin.tier)
            : defaultPrice(skin.tier),
        estimated: true,
      );

/// 一批造型的合計。目錄裡沒有稀有度的造型（通行證等）查不到，呼叫端略過。
class ValueSummary {
  final int vp;
  final bool estimated;

  /// 依稀有度由高到低，只列有造型的。
  final Map<Tier, ({int count, int vp})> byTier;

  const ValueSummary(
      {this.vp = 0, this.estimated = false, this.byTier = const {}});
}

ValueSummary summarizeSkins(
    Iterable<SkinInfo> skins, int? Function(SkinInfo) priceOf) {
  var total = 0;
  var estimated = false;
  final tiers = <Tier, ({int count, int vp})>{};
  for (final s in skins) {
    final v = skinValue(s, priceOf(s));
    total += v.vp;
    estimated = estimated || v.estimated;
    final old = tiers[s.tier] ?? (count: 0, vp: 0);
    tiers[s.tier] = (count: old.count + 1, vp: old.vp + v.vp);
  }
  return ValueSummary(vp: total, estimated: estimated, byTier: {
    for (final t in Tier.values.reversed)
      if (tiers[t] case final v?) t: v,
  });
}

/// 金額加千分位；推估值前面加「約」。
String formatVp(int vp, {bool estimated = false}) {
  final digits = '${vp.abs()}';
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return '${estimated ? '約 ' : ''}${vp < 0 ? '-' : ''}$out VP';
}

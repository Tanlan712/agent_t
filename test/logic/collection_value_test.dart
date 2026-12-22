import 'package:agent_t/logic/bundle_labels.dart';
import 'package:agent_t/logic/collection_value.dart';
import 'package:agent_t/logic/match_mapper.dart';
import 'package:agent_t/models/skin_info.dart';
import 'package:agent_t/models/tier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const gun =
      SkinInfo(uuid: 'g', name: '槍', weaponName: '幻象', tier: Tier.premium);
  const knife =
      SkinInfo(uuid: 'k', name: '刀', weaponName: '近戰武器', tier: Tier.premium);

  test('有實際定價用實際；沒有就推估，近戰另計', () {
    expect(skinValue(gun, 1600), (vp: 1600, estimated: false));
    expect(skinValue(gun, null), (vp: 1775, estimated: true));
    expect(skinValue(knife, null), (vp: 3550, estimated: true));
  });

  test('合計依稀有度分組', () {
    const ultra =
        SkinInfo(uuid: 'u', name: '究', weaponName: '暴徒', tier: Tier.ultra);
    final s =
        summarizeSkins([gun, knife, ultra], (s) => s.uuid == 'g' ? 1000 : null);
    expect(s.vp, 1000 + 3550 + 2475);
    expect(s.estimated, isTrue);
    expect(s.byTier.keys.toList(), [Tier.ultra, Tier.premium]);
    expect(s.byTier[Tier.premium], (count: 2, vp: 4550));
  });

  test('VP 加千分位', () {
    expect(formatVp(875), '875 VP');
    expect(formatVp(12345, estimated: true), '約 12,345 VP');
    expect(formatVp(1234567), '1,234,567 VP');
  });

  test('同名組合包依路徑期數編號，其他維持原名', () {
    Map<String, dynamic> b(String uuid, String name, [String? path]) =>
        {'uuid': uuid, 'displayName': name, 'assetPath': path};
    expect(
        bundleLabels([
          b('a', 'RGX', 'x/StorefrontItem_Afterglow3_ThemeBundle_DataAsset'),
          b('b', 'RGX', 'x/StorefrontItem_AfterglowThemeBundle_DataAsset'),
          b('c', '凌空之志'),
          b('d', '重複'),
          b('e', '重複'),
        ]),
        {'a': 'RGX 3', 'b': 'RGX 1', 'c': '凌空之志', 'd': '重複 1', 'e': '重複 2'});
  });

  test('模式中文名稱', () {
    expect(queueName('ggteam'), '超激進戰');
    expect(queueName('swiftplay'), '超速衝點');
    expect(queueName('spikerush'), '輻能搶攻');
  });
}

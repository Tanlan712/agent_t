import 'dart:math';

import 'package:flutter/material.dart';

/// 網路圖片依實際顯示大小解碼，不用整張原圖占記憶體。
///
/// [builder] 拿到要傳給 `Image.network` 的 `cacheWidth`（實體像素，進位到 64 的倍數，
/// 視窗拉動時不會每個像素重新解碼）；寬度無限制時為 null（照原圖）。
/// `BoxFit.cover` 的圖另外給 [coverAspect]（圖片寬／高的上限），高框才不會解得太小。
/// 解碼不會放大超過原圖。
class DecodeSize extends StatelessWidget {
  final double? coverAspect;
  final Widget Function(int? cacheWidth) builder;

  const DecodeSize({super.key, this.coverAspect, required this.builder});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        var width = c.maxWidth;
        final aspect = coverAspect;
        if (aspect != null && c.maxHeight.isFinite) {
          width = max(width, c.maxHeight * aspect);
        }
        if (!width.isFinite || width <= 0) return builder(null);
        final pixels = width * MediaQuery.devicePixelRatioOf(context);
        return builder((pixels / 64).ceil() * 64);
      });
}

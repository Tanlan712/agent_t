import 'package:flutter/material.dart';

/// 網頁版的中文回退字型是第一次畫到才下載；Flutter 3.24 在字型到達後不會清掉
/// 固有寬度（intrinsic size）的快取，籌碼、分段按鈕的字會被裁掉。
/// 系統字型改變時整棵子樹換 key 重建，重新量一次。
class FontChangeRekey extends StatefulWidget {
  final Widget child;

  const FontChangeRekey({super.key, required this.child});

  @override
  State<FontChangeRekey> createState() => _FontChangeRekeyState();
}

class _FontChangeRekeyState extends State<FontChangeRekey> {
  int _generation = 0;

  void _rebuild() => setState(() => _generation++);

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_rebuild);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_rebuild);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: ValueKey(_generation), child: widget.child);
}

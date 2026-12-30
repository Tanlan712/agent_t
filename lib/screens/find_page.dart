import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/catalog_provider.dart';
import '../shell/app_shell.dart';
import '../shell/nav_items.dart';
import '../theme/app_palette.dart';
import 'details/bundle_detail_page.dart';

/// L 現在線的索引頁：所有頁面列成大字清單，下方可搜尋頁面與造型。
class FindPage extends StatefulWidget {
  const FindPage({super.key});

  @override
  State<FindPage> createState() => _FindPageState();
}

class _FindPageState extends State<FindPage> {
  String _query = '';

  static String _key(String s) => s.toLowerCase().replaceAll(' ', '');

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = _key(_query);
    final pages = [
      for (final n in navItems)
        if (n.route != '/' && _key(n.label).contains(q)) n,
    ];
    final skins = q.isEmpty
        ? const []
        : (context.watch<CatalogProvider>().catalog?.skins ?? const [])
            .where((s) => _key(s.name).contains(q))
            .take(30)
            .toList();

    Widget row(Key key, String label, double size, VoidCallback onTap) =>
        InkWell(
          key: key,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: p.outline))),
            child: Text(label,
                style: TextStyle(
                    fontSize: size,
                    color: p.text,
                    fontWeight: FontWeight.w500)),
          ),
        );

    return AppShell(
      currentRoute: '/find',
      title: '找',
      child: Column(children: [
        Expanded(
          child: ListView(
            children: [
              for (final n in pages)
                row(ValueKey('find-${n.route}'), n.label, 22,
                    () => Navigator.pushReplacementNamed(context, n.route)),
              for (final s in skins)
                row(
                    ValueKey('find-skin-${s.uuid}'),
                    s.name,
                    16,
                    () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => ShopSkinDetailPage(
                                skinUuid: s.uuid,
                                title: s.name,
                                load: sharedBundleCatalog.load)))),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: TextField(
            key: const ValueKey('find-search'),
            decoration: const InputDecoration(
                hintText: '搜尋頁面、造型', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
      ]),
    );
  }
}

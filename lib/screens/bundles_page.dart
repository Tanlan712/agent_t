import 'package:flutter/material.dart';

import '../logic/bundle_labels.dart';
import '../shell/app_shell.dart';
import 'details/bundle_detail_page.dart';
import '../shell/responsive_grid.dart';
import '../theme/app_theme.dart';
import '../theme/web_bold.dart';
import '../widgets/hud/hud.dart';
import '../widgets/skin_viewer.dart';
import 'package:agent_t/services/valorant_api_service.dart';
import '../widgets/decode_size.dart';

class BundlesPage extends StatefulWidget {
  /// 測試時注入。
  final ValorantApiService? api;
  final SkinVideoOpener playVideo;

  const BundlesPage({super.key, this.api, this.playVideo = showSkinVideo});

  @override
  State<BundlesPage> createState() => _BundlesPageState();
}

class _BundlesPageState extends State<BundlesPage> {
  late final ValorantApiService _apiService =
      widget.api ?? ValorantApiService();

  /// 主題與造型：第一次點組合包時才下載，之後重用（注入服務時各自快取）。
  late final BundleCatalogLoader _catalog = widget.api == null
      ? sharedBundleCatalog
      : BundleCatalogLoader(widget.api);
  List<Map<String, dynamic>> _bundles = [];
  bool _isLoading = true;
  String? _error;
  String _query = '';
  Map<String, String> _labels = const {};

  @override
  void initState() {
    super.initState();
    _loadBundles();
  }

  Future<void> _loadBundles() async {
    try {
      final bundles = await _apiService.getBundles();
      // 讀取完成前離開頁面時不要再更新畫面。
      if (!mounted) return;
      setState(() {
        _bundles = bundles;
        _labels = bundleLabels(bundles);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      currentRoute: '/bundles',
      title: '組合包',
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.error, size: 64, color: AppColors.error),
                      const SizedBox(height: 16),
                      Text('載入失敗: $_error'),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () {
                          setState(() {
                            _isLoading = true;
                            _error = null;
                          });
                          _loadBundles();
                        },
                        child: const Text('重試'),
                      ),
                    ],
                  ),
                )
              : _buildList(),
    );
  }

  Widget _buildList() {
    String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');
    final q = norm(_query);
    final shown = [
      for (final b in _bundles)
        if (q.isEmpty || norm(_labels[b['uuid']]!).contains(q)) b,
    ];
    return Column(
      children: [
        TextField(
          key: const ValueKey('bundle-search'),
          decoration: const InputDecoration(
              hintText: '搜尋組合包', prefixIcon: Icon(Icons.search)),
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: shown.isEmpty
              ? const EmptyState(icon: Icons.search_off, title: '找不到這個組合包')
              : ResponsiveGridView.builder(
                  minTileWidth: 340,
                  childAspectRatio: 1.7,
                  itemCount: shown.length,
                  itemBuilder: (context, index) =>
                      _buildBundleCard(shown[index]),
                ),
        ),
      ],
    );
  }

  Widget _buildBundleCard(Map<String, dynamic> bundle) {
    final displayName = bundle['displayName'] as String;
    final displayIcon = bundle['displayIcon'] as String?;

    final placeholder = ColoredBox(
      color: AppColors.surfaceHigh,
      child: const Center(child: Icon(Icons.card_giftcard, size: 48)),
    );
    return Card(
      key: ValueKey('db-bundle-${bundle['uuid']}'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
                builder: (_) => BundleDetailPage(
                    name: displayName,
                    load: _catalog.load,
                    playVideo: widget.playVideo))),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (displayIcon != null)
              DecodeSize(
                  coverAspect: 2.5,
                  builder: (cacheWidth) => Image.network(displayIcon,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => placeholder,
                      cacheWidth: cacheWidth))
            else
              placeholder,
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, AppColors.background],
                  stops: [0.5, 1],
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 10,
              child: Text(
                _labels[bundle['uuid']] ?? displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: webSafeBold(TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.text)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../theme/web_bold.dart';

import '../models/game_data.dart';
import '../shell/app_shell.dart';
import 'details/agent_detail_page.dart';
import '../shell/responsive_grid.dart';
import 'package:agent_t/services/valorant_api_service.dart';
import '../widgets/decode_size.dart';

class AgentsPage extends StatefulWidget {
  /// 測試時注入。
  final ValorantApiService? api;

  const AgentsPage({super.key, this.api});

  @override
  State<AgentsPage> createState() => _AgentsPageState();
}

class _AgentsPageState extends State<AgentsPage> {
  late final ValorantApiService _apiService =
      widget.api ?? ValorantApiService();
  List<Map<String, dynamic>> _agents = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAgents();
  }

  Future<void> _loadAgents() async {
    try {
      final agents = await _apiService.getAgents();
      // 讀取完成前離開頁面時不要再更新畫面。
      if (!mounted) return;
      setState(() {
        _agents = agents;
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
      currentRoute: '/agents',
      title: '特務',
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
                          _loadAgents();
                        },
                        child: const Text('重試'),
                      ),
                    ],
                  ),
                )
              : ResponsiveGridView.builder(
                  minTileWidth: 140,
                  childAspectRatio: 0.75,
                  itemCount: _agents.length,
                  itemBuilder: (context, index) {
                    final agent = _agents[index];
                    return _buildAgentCard(agent);
                  },
                ),
    );
  }

  Widget _buildAgentCard(Map<String, dynamic> agent) {
    final displayName = agent['displayName'] as String;
    final role = agent['role'] as Map<String, dynamic>?;
    final displayIcon = agent['displayIcon'] as String?;
    final background = agent['background'] as String?;

    return Card(
      key: ValueKey('db-agent-${agent['uuid']}'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
                builder: (_) =>
                    AgentDetailPage(agent: AgentInfo.fromJson(agent)))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (background != null)
                    DecodeSize(
                        coverAspect: 1,
                        builder: (cacheWidth) =>
                            Image.network(background, fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) {
                              return Container(
                                color: AppColors.surfaceHigh,
                                child: const Icon(Icons.person, size: 64),
                              );
                            }, cacheWidth: cacheWidth))
                  else
                    Container(
                      color: AppColors.surfaceHigh,
                      child: const Icon(Icons.person, size: 64),
                    ),
                  if (displayIcon != null)
                    Center(
                      child: DecodeSize(
                          builder: (cacheWidth) =>
                              Image.network(displayIcon, width: 80, height: 80,
                                  errorBuilder: (context, error, stackTrace) {
                                return const SizedBox.shrink();
                              }, cacheWidth: cacheWidth)),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    style: webSafeBold(TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.text,
                    )),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (role != null)
                    Text(
                      role['displayName'] as String,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

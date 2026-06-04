import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:openclaw/services/native_bridge.dart';
import 'package:openclaw/constants.dart';
import 'package:openclaw/l10n/app_strings.dart';
import 'package:openclaw/providers/gateway_provider.dart';
import 'package:openclaw/providers/node_provider.dart';
import 'package:openclaw/utils/responsive.dart';
import 'package:openclaw/widgets/gateway_controls.dart';
import 'package:openclaw/widgets/status_card.dart';
import 'node_screen.dart';
import 'configure_screen.dart';
import 'onboarding_screen.dart';
import 'terminal_screen.dart';
import 'web_dashboard_screen.dart';
import 'logs_screen.dart';
import 'packages_screen.dart';
import 'providers_screen.dart';
import 'settings_screen.dart';
import 'ssh_screen.dart';
import 'nine_router_terminal_screen.dart';
import 'nine_router_webview_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isTablet = Responsive.isTablet(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.appName),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: Responsive.constrain(
        SingleChildScrollView(
          padding: EdgeInsets.all(isTablet ? 24 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const GatewayControls(),
              const SizedBox(height: 16),
              const SystemResourcesCard(),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  AppStrings.quickActions,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              if (isTablet)
                _buildTabletGrid(context, theme)
              else
                _buildPhoneList(context, theme),
              const SizedBox(height: 24),
              Center(
                child: Column(
                  children: [
                    Text(
                      'OpenClaw v${AppConstants.version}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppStrings.footerBy(
                          AppConstants.authorName, AppConstants.orgName),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 手机：竖向列�?
  Widget _buildPhoneList(BuildContext context, ThemeData theme) {
    return Column(
      children: _buildCards(context),
    );
  }

  // 平板�?列网�?
  Widget _buildTabletGrid(BuildContext context, ThemeData theme) {
    final cards = _buildCards(context);
    final rows = <Widget>[];
    for (int i = 0; i < cards.length; i += 2) {
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: cards[i]),
            const SizedBox(width: 12),
            Expanded(
                child: i + 1 < cards.length ? cards[i + 1] : const SizedBox()),
          ],
        ),
      );
    }
    return Column(children: rows);
  }

  List<Widget> _buildCards(BuildContext context) {
    return [
      StatusCard(
        title: AppStrings.terminal,
        subtitle: AppStrings.terminalSubtitle,
        icon: Icons.terminal,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const TerminalScreen()),
        ),
      ),
      Consumer<GatewayProvider>(
        builder: (context, provider, _) {
          final url = provider.state.dashboardUrl;
          final token = url != null
              ? RegExp(r'#token=([0-9a-f]+)').firstMatch(url)?.group(1)
              : null;
          final subtitle = provider.state.isRunning
              ? (token != null
                  ? 'Token: ${token.substring(0, (token.length > 8 ? 8 : token.length))}...'
                  : AppStrings.webDashboardSubtitle)
              : AppStrings.startGatewayFirst;
          return StatusCard(
            title: AppStrings.webDashboard,
            subtitle: subtitle,
            icon: Icons.dashboard,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (token != null)
                  IconButton(
                    icon: const Icon(Icons.copy, size: 18),
                    tooltip: AppStrings.copyDashboardUrl,
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: url!));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(AppStrings.dashboardUrlCopied)),
                      );
                    },
                  ),
                const Icon(Icons.chevron_right),
              ],
            ),
            onTap: (provider.state.isRunning && url != null)
                ? () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => WebDashboardScreen(url: url),
                      ),
                    )
                : null,
          );
        },
      ),
      StatusCard(
        title: AppStrings.nineRouterTerminal,
        subtitle: AppStrings.nineRouterTerminalSubtitle,
        icon: Icons.swap_horiz,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const NineRouterTerminalScreen()),
        ),
      ),
      StatusCard(
        title: AppStrings.nineRouterConsole,
        subtitle: AppStrings.nineRouterConsoleSubtitle,
        icon: Icons.dashboard_customize,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const NineRouterWebviewScreen()),
        ),
      ),
      StatusCard(
        title: AppStrings.onboarding,
        subtitle: AppStrings.onboardingSubtitle,
        icon: Icons.vpn_key,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const OnboardingScreen()),
        ),
      ),
      StatusCard(
        title: AppStrings.configure,
        subtitle: AppStrings.configureSubtitle,
        icon: Icons.tune,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ConfigureScreen()),
        ),
      ),
      StatusCard(
        title: AppStrings.aiProviders,
        subtitle: AppStrings.aiProvidersSubtitle,
        icon: Icons.model_training,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ProvidersScreen()),
        ),
      ),
      StatusCard(
        title: AppStrings.packages,
        subtitle: AppStrings.packagesSubtitle,
        icon: Icons.extension,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const PackagesScreen()),
        ),
      ),
      StatusCard(
        title: AppStrings.sshAccess,
        subtitle: AppStrings.sshAccessSubtitle,
        icon: Icons.terminal,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SshScreen()),
        ),
      ),
      StatusCard(
        title: AppStrings.logs,
        subtitle: AppStrings.logsSubtitle,
        icon: Icons.article_outlined,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const LogsScreen()),
        ),
      ),
      StatusCard(
        title: AppStrings.snapshot,
        subtitle: AppStrings.snapshotSubtitle,
        icon: Icons.backup,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SettingsScreen()),
        ),
      ),
      Consumer<NodeProvider>(
        builder: (context, nodeProvider, _) {
          final nodeState = nodeProvider.state;
          return StatusCard(
            title: AppStrings.node,
            subtitle: nodeState.isPaired
                ? AppStrings.nodeConnected
                : nodeState.isDisabled
                    ? AppStrings.nodeCapabilities
                    : nodeState.statusText,
            icon: Icons.devices,
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NodeScreen()),
            ),
          );
        },
      ),
    ];
  }
}

class SystemResourcesCard extends StatefulWidget {
  const SystemResourcesCard({super.key});

  @override
  State<SystemResourcesCard> createState() => _SystemResourcesCardState();
}

class _SystemResourcesCardState extends State<SystemResourcesCard> {
  Timer? _timer;
  double _ramPercentage = 0.0;
  String _ramUsageText = 'Loading...';
  int _batteryPercentage = 0;
  double _batteryTemp = 0.0;
  bool _isCharging = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _updateMetrics();
    _timer = Timer.periodic(const Duration(seconds: 3), (timer) {
      _updateMetrics();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _updateMetrics() async {
    if (!mounted) return;
    try {
      final mem = await NativeBridge.getMemoryStatus();
      final battery = await NativeBridge.getBatteryStatus();
      
      final total = mem['totalMem'] as int;
      final used = mem['usedMem'] as int;
      final totalGb = (total / (1024 * 1024 * 1024)).toStringAsFixed(1);
      final usedGb = (used / (1024 * 1024 * 1024)).toStringAsFixed(1);
      
      if (!mounted) return;
      setState(() {
        _ramPercentage = (mem['percentage'] as int) / 100.0;
        _ramUsageText = '$usedGb GB / $totalGb GB (${mem['percentage']}%)';
        
        _batteryPercentage = battery['percentage'] as int;
        _batteryTemp = battery['temperatureC'] as double;
        _isCharging = battery['isCharging'] as bool;
        _hasError = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _hasError = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final ramColor = _ramPercentage > 0.85
        ? theme.colorScheme.error
        : (_ramPercentage > 0.70 ? Colors.orange : theme.colorScheme.primary);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.analytics_outlined, color: theme.colorScheme.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  AppStrings.isChinese ? '系统资源状态' : 'System Resources',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // RAM Progress
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.memory, size: 16, color: theme.colorScheme.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Text(
                      AppStrings.isChinese ? '运行内存 (RAM)' : 'Memory (RAM)',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                Text(
                  _ramUsageText,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: ramColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: _ramPercentage,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(ramColor),
                minHeight: 8,
              ),
            ),
            const SizedBox(height: 12),
            // Battery Status
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      _isCharging ? Icons.battery_charging_full : Icons.battery_std,
                      size: 16,
                      color: _isCharging ? Colors.green : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      AppStrings.isChinese ? '电量 / 温度' : 'Battery / Temp',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                Text(
                  '$_batteryPercentage% | ${_batteryTemp.toStringAsFixed(1)}°C',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

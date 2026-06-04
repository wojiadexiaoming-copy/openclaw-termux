import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart';
import 'package:openclaw/l10n/app_strings.dart';
import 'package:openclaw/services/native_bridge.dart';
import 'package:openclaw/services/nine_router_service.dart';
import 'package:openclaw/widgets/terminal_toolbar.dart';

/// 9Router 专属终端，使用独立的 NineRouterService 保活进程
class NineRouterTerminalScreen extends StatefulWidget {
  const NineRouterTerminalScreen({super.key});

  @override
  State<NineRouterTerminalScreen> createState() =>
      _NineRouterTerminalScreenState();
}

class _NineRouterTerminalScreenState extends State<NineRouterTerminalScreen> {
  final _service = NineRouterService();
  late final TerminalController _controller;
  bool _loading = true;
  String? _error;
  final _ctrlNotifier = ValueNotifier<bool>(false);
  final _altNotifier = ValueNotifier<bool>(false);

  static const _fontFallback = [
    'monospace',
    'Noto Sans Mono',
    'Noto Sans Mono CJK SC',
    'Noto Color Emoji',
    'sans-serif',
  ];

  @override
  void initState() {
    super.initState();
    _controller = TerminalController();
    _startPty();
  }

  Future<void> _startPty() async {
    try {
      if (!_service.isRunning) {
        // Ensure dirs + resolv.conf exist (#40).
        try { await NativeBridge.setupDirs(); } catch (_) {}
        try { await NativeBridge.writeResolv(); } catch (_) {}

        await _service.start(
          columns: 80, // Default for start, xterm will resize it
          rows: 24,
        );
      }

      if (!mounted) return;
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Failed to start: $e';
      });
    }
  }

  @override
  void dispose() {
    _ctrlNotifier.dispose();
    _altNotifier.dispose();
    _controller.dispose();
    // We do NOT kill the service PTY in dispose to keep it running in background
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.nineRouterTerminal),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: AppStrings.restart,
            onPressed: () {
              _service.stop();
              setState(() {
                _loading = true;
                _error = null;
              });
              _startPty();
            },
          ),
        ],
      ),
      body: _loading
          ? Center(
              child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(AppStrings.nineRouterStarting),
              ],
            ))
          : _error != null
              ? Center(
                  child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.error_outline,
                          size: 48, color: Theme.of(context).colorScheme.error),
                      const SizedBox(height: 16),
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () {
                          setState(() {
                            _loading = true;
                            _error = null;
                          });
                          _startPty();
                        },
                        icon: const Icon(Icons.refresh),
                        label: Text(AppStrings.retry),
                      ),
                    ],
                  ),
                ))
              : Column(
                  children: [
                    Expanded(
                      child: TerminalView(
                        _service.terminal,
                        controller: _controller,
                        textStyle: const TerminalStyle(
                          fontSize: 11,
                          height: 1.0,
                          fontFamily: 'DejaVuSansMono',
                          fontFamilyFallback: _fontFallback,
                        ),
                      ),
                    ),
                    TerminalToolbar(
                      pty: _service.pty,
                      ctrlNotifier: _ctrlNotifier,
                      altNotifier: _altNotifier,
                    ),
                  ],
                ),
    );
  }
}

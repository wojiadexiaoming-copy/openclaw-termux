import 'dart:convert';
import 'package:flutter_pty/flutter_pty.dart';
import 'package:xterm/xterm.dart';
import 'package:openclaw/l10n/app_strings.dart';
import 'package:openclaw/services/native_bridge.dart';
import 'package:openclaw/services/terminal_service.dart';

/// Singleton service to manage a persistent 9Router PTY session.
/// Keeps 9Router running in the background even when the UI is closed.
class NineRouterService {
  static final NineRouterService _instance = NineRouterService._internal();
  factory NineRouterService() => _instance;
  NineRouterService._internal();

  Terminal? _terminal;
  Pty? _pty;
  bool _isStarting = false;

  Terminal get terminal {
    _terminal ??= Terminal(maxLines: 5000);
    return _terminal!;
  }

  Pty? get pty => _pty;

  bool get isRunning => _pty != null;

  static const _autoCommand =
      'clear && echo -e "\\x1b[32m[9Router] Live logs from native background service (Press Ctrl+C for interactive shell):\\x1b[0m" && touch /tmp/9router.log && tail -n 100 -f /tmp/9router.log\n';

  Future<void> start({int columns = 80, int rows = 24}) async {
    if (_isStarting || isRunning) return;
    _isStarting = true;

    try {
      // Ensure NineRouterService (Android side) is running to keep the process alive
      await NativeBridge.startNineRouterService();

      final config = await TerminalService.getProotShellConfig();
      final args = TerminalService.buildProotArgs(
        config,
        columns: columns,
        rows: rows,
      );

      _pty = Pty.start(
        config['executable']!,
        arguments: args,
        environment: TerminalService.buildHostEnv(config),
        columns: columns,
        rows: rows,
      );

      _pty!.output.cast<List<int>>().listen((data) {
        terminal.write(utf8.decode(data, allowMalformed: true));
      });

      _pty!.exitCode.then((code) {
        terminal.write('\r\n[${AppStrings.processExited(code)}]\r\n');
        _pty = null;
      });

      // Set up output forward from Terminal to Pty
      terminal.onOutput = (data) {
        _pty?.write(utf8.encode(data));
      };

      terminal.onResize = (w, h, pw, ph) {
        _pty?.resize(h, w);
      };

      // Auto-start 9router after shell is ready
      await Future.delayed(const Duration(milliseconds: 1500));
      _pty?.write(utf8.encode(_autoCommand));

    } catch (e) {
      terminal.write('\r\n[ERROR] Failed to start 9Router PTY: $e\r\n');
    } finally {
      _isStarting = false;
    }
  }

  void stop() {
    _pty?.kill();
    _pty = null;
    NativeBridge.stopNineRouterService();
  }

  void write(String data) {
    _pty?.write(utf8.encode(data));
  }
}

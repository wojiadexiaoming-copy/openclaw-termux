import 'dart:io';
import 'package:dio/dio.dart';
import 'package:openclaw/constants.dart';
import 'package:openclaw/models/setup_state.dart';
import 'package:openclaw/l10n/app_strings.dart';
import 'native_bridge.dart';

class BootstrapService {
  final Dio _dio = Dio();

  void _updateSetupNotification(String text, {int progress = -1}) {
    try {
      NativeBridge.updateSetupNotification(text, progress: progress);
    } catch (_) {}
  }

  void _stopSetupService() {
    try {
      NativeBridge.stopSetupService();
    } catch (_) {}
  }

  Future<SetupState> checkStatus() async {
    try {
      final complete = await NativeBridge.isBootstrapComplete();
      final filesDir = await NativeBridge.getFilesDir();
      final nineRouterInProotPath = '/usr/local/bin/9router';
      final isNineRouterExist = File('$filesDir/rootfs/ubuntu$nineRouterInProotPath').existsSync();

      if (complete && isNineRouterExist) {
        return SetupState(
          step: SetupStep.complete,
          progress: 1.0,
          message: AppStrings.setupComplete,
        );
      }
      return SetupState(
        step: SetupStep.checkingStatus,
        progress: 0.0,
        message: AppStrings.checkingSetup,
      );
    } catch (e) {
      return SetupState(
        step: SetupStep.error,
        error: 'Failed to check status: $e',
      );
    }
  }

  Future<void> runFullSetup({
    required void Function(SetupState) onProgress,
  }) async {
    try {
      // Start foreground service to keep app alive during setup
      try {
        await NativeBridge.startSetupService();
      } catch (_) {} 

      // Step 0: Setup directories
      onProgress(SetupState(
        step: SetupStep.checkingStatus,
        progress: 0.0,
        message: AppStrings.settingUpDirectories,
      ));
      _updateSetupNotification(AppStrings.settingUpDirectories, progress: 2);
      try { await NativeBridge.setupDirs(); } catch (_) {}
      try { await NativeBridge.writeResolv(); } catch (_) {}

      final arch = await NativeBridge.getArch();
      final filesDir = await NativeBridge.getFilesDir();
      final rootfsDir = '$filesDir/rootfs/ubuntu';

      // Ensure config dir + resolv.conf exist (#40)
      const resolvContent = 'nameserver 8.8.8.8\nnameserver 8.8.4.4\n';
      try {
        final configDir = '$filesDir/config';
        final resolvFile = File('$configDir/resolv.conf');
        if (!resolvFile.existsSync()) {
          Directory(configDir).createSync(recursive: true);
          resolvFile.writeAsStringSync(resolvContent);
        }
        final rootfsResolv = File('$rootfsDir/etc/resolv.conf');
        if (!rootfsResolv.existsSync()) {
          rootfsResolv.parent.createSync(recursive: true);
          rootfsResolv.writeAsStringSync(resolvContent);
        }
      } catch (_) {}

      // Step 1: Install Ubuntu Rootfs (0-40%)
      final rootfsTarPath = '$filesDir/tmp/rootfs.tar.gz';
      final isBashExist = File('$rootfsDir/usr/bin/bash').existsSync();
      final rootfsUrl = AppConstants.getRootfsUrl(arch);

      if (!isBashExist) {
        final tarExist = File(rootfsTarPath).existsSync() && File(rootfsTarPath).lengthSync() > 10 * 1024 * 1024;
        if (!tarExist) {
          _updateSetupNotification(AppStrings.downloadingUbuntuRootfs, progress: 5);
          onProgress(SetupState(
            step: SetupStep.downloadingRootfs,
            progress: 0.0,
            message: AppStrings.downloadingUbuntuRootfs,
          ));

          await _dio.download(
            rootfsUrl,
            rootfsTarPath,
            onReceiveProgress: (received, total) {
              if (total > 0) {
                final progress = received / total;
                final mb = (received / 1024 / 1024).toStringAsFixed(1);
                final totalMb = (total / 1024 / 1024).toStringAsFixed(1);
                final notifProgress = 5 + (progress * 25).round();
                _updateSetupNotification('${AppStrings.downloadingUbuntuRootfs} $mb / $totalMb MB', progress: notifProgress);
                onProgress(SetupState(
                  step: SetupStep.downloadingRootfs,
                  progress: progress,
                  message: '${AppStrings.download}: $mb MB / $totalMb MB',
                ));
              }
            },
          );
        } else {
          onProgress(SetupState(
            step: SetupStep.downloadingRootfs,
            progress: 1.0,
            message: '${AppStrings.downloadingUbuntuRootfs} (Skipped: Existing tarball)',
          ));
        }

        // Step 2: Extract rootfs (30-45%)
        _updateSetupNotification(AppStrings.extractRootfs, progress: 30);
        onProgress(SetupState(
          step: SetupStep.extractingRootfs,
          progress: 0.0,
          message: AppStrings.extractingRootfsDetail,
        ));
        await NativeBridge.extractRootfs(rootfsTarPath);
      } else {
        onProgress(SetupState(
          step: SetupStep.extractingRootfs,
          progress: 1.0,
          message: '${AppStrings.extractRootfs} (Skipped: Existing rootfs)',
        ));
      }

      await NativeBridge.installBionicBypass();
      onProgress(SetupState(
        step: SetupStep.extractingRootfs,
        progress: 1.0,
        message: AppStrings.done,
      ));

      // Step 3: Install Node.js (45-80%)
      final isNodeExist = File('$rootfsDir/usr/local/bin/node').existsSync();
      if (!isNodeExist) {
        _updateSetupNotification(AppStrings.fixingPermissions, progress: 45);
        onProgress(SetupState(
          step: SetupStep.installingNode,
          progress: 0.0,
          message: AppStrings.fixingPermissions,
        ));
        await NativeBridge.runInProot(
          'chmod -R 755 /usr/bin /usr/sbin /bin /sbin '
          '/usr/local/bin /usr/local/sbin 2>/dev/null; '
          'chmod -R +x /usr/lib/apt/ /usr/lib/dpkg/ /usr/libexec/ '
          '/var/lib/dpkg/info/ /usr/share/debconf/ 2>/dev/null; '
          'chmod 755 /lib/*/ld-linux-*.so* /usr/lib/*/ld-linux-*.so* 2>/dev/null; '
          'mkdir -p /var/lib/dpkg/updates /var/lib/dpkg/triggers; '
          'echo permissions_fixed',
        );

        const nonInteractive = 'export DEBIAN_FRONTEND=noninteractive && ';
        const aptFlags = '-o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold"';

        _updateSetupNotification(AppStrings.fetchingPackageData, progress: 48);
        onProgress(SetupState(
          step: SetupStep.installingNode,
          progress: 0.1,
          message: AppStrings.fetchingPackageData,
        ));
        await NativeBridge.runInProot('$nonInteractive apt-get update -y');

        const basePackages = 'ca-certificates git python3 make g++ curl wget';
        await NativeBridge.runInProot(
          '$nonInteractive apt-get install -y --no-install-recommends $aptFlags $basePackages',
        );

        final nodeTarPath = '$filesDir/tmp/nodejs.tar.xz';
        final nodeTarUrl = AppConstants.getNodeTarballUrl(arch);
        onProgress(SetupState(
          step: SetupStep.installingNode,
          progress: 0.3,
          message: '${AppStrings.downloadingNodejs} ${AppConstants.nodeVersion}...',
        ));
        _updateSetupNotification(AppStrings.downloadingNodejs, progress: 55);
        await _dio.download(
          nodeTarUrl,
          nodeTarPath,
          onReceiveProgress: (received, total) {
            if (total > 0) {
              final progress = 0.3 + (received / total) * 0.4;
              final mb = (received / 1024 / 1024).toStringAsFixed(1);
              final totalMb = (total / 1024 / 1024).toStringAsFixed(1);
              final notifProgress = 55 + ((received / total) * 15).round();
              _updateSetupNotification('${AppStrings.downloadingNodejs} $mb / $totalMb MB', progress: notifProgress);
              onProgress(SetupState(
                step: SetupStep.installingNode,
                progress: progress,
                message: '${AppStrings.downloadingNodejs}: $mb MB / $totalMb MB',
              ));
            }
          },
        );

        _updateSetupNotification(AppStrings.extractingNodejsDetail, progress: 72);
        onProgress(SetupState(
          step: SetupStep.installingNode,
          progress: 0.75,
          message: AppStrings.extractingNodejsDetail,
        ));
        await NativeBridge.extractNodeTarball(nodeTarPath);
      } else {
        onProgress(SetupState(
          step: SetupStep.installingNode,
          progress: 1.0,
          message: '${AppStrings.installNode} (Skipped: Existing node)',
        ));
      }

      _updateSetupNotification(AppStrings.verifyingNodejsDetail, progress: 78);
      onProgress(SetupState(
        step: SetupStep.installingNode,
        progress: 0.9,
        message: AppStrings.verifyingNodejsDetail,
      ));
      const wrapper = '/root/.openclaw/node-wrapper.js';
      const npmCli = '/usr/local/lib/node_modules/npm/bin/npm-cli.js';
      await NativeBridge.runInProot(
        'node --version && node $wrapper $npmCli --version',
      );
      onProgress(SetupState(
        step: SetupStep.installingNode,
        progress: 1.0,
        message: AppStrings.done,
      ));

      // Step 4: Install System Dependencies (80-85%)
      _updateSetupNotification('Updating package lists...', progress: 80);
      onProgress(SetupState(
        step: SetupStep.installingOpenClaw,
        progress: 0.1,
        message: 'apt-get update',
      ));
      await NativeBridge.runInProot('apt-get update -y');

      _updateSetupNotification('Installing build dependencies...', progress: 82);
      onProgress(SetupState(
        step: SetupStep.installingOpenClaw,
        progress: 0.2,
        message: 'Installing ca-certificates, git, python3, make, g++...',
      ));
      await NativeBridge.runInProot(
        'apt-get install -y --no-install-recommends '
        'ca-certificates git python3 make g++ curl wget',
        timeout: 600,
      );

      // Step 5: Install OpenClaw (85-92%)
      final openclawBinPath = '/usr/local/bin/openclaw';
      final isOpenClawInstalled = File('$rootfsDir$openclawBinPath').existsSync();
      if (!isOpenClawInstalled) {
        _updateSetupNotification('NPM installing OpenClaw...', progress: 85);
        onProgress(SetupState(
          step: SetupStep.installingOpenClaw,
          progress: 0.5,
          message: 'npm install -g openclaw',
        ));

        final npmCli = '/usr/local/lib/node_modules/npm/bin/npm-cli.js';
        final wrapper = '/root/.openclaw/node-wrapper.js';
        
        await NativeBridge.runInProot(
          'node $wrapper $npmCli install -g openclaw',
          timeout: 1200, // npm can take time
        );
      } else {
        onProgress(SetupState(
          step: SetupStep.installingOpenClaw,
          progress: 1.0,
          message: 'OpenClaw (Skipped: Already installed)',
        ));
      }

      // Step 6: Install 9Router (92-100%)
      final nineRouterBinPath = '/usr/local/bin/9router';
      final isNineRouterInstalled = File('$rootfsDir$nineRouterBinPath').existsSync();
      if (!isNineRouterInstalled) {
        _updateSetupNotification('NPM installing 9Router...', progress: 95);
        onProgress(SetupState(
          step: SetupStep.installingNineRouter,
          progress: 0.5,
          message: 'npm install -g 9router',
        ));

        final npmCli = '/usr/local/lib/node_modules/npm/bin/npm-cli.js';
        final wrapper = '/root/.openclaw/node-wrapper.js';
        
        await NativeBridge.runInProot(
          'node $wrapper $npmCli install -g 9router',
          timeout: 900,
        );
      } else {
        onProgress(SetupState(
          step: SetupStep.installingNineRouter,
          progress: 1.0,
          message: '9Router (Skipped: Already installed)',
        ));
      }

      _updateSetupNotification(AppStrings.setupCompleteReady, progress: 100);
      onProgress(SetupState(
        step: SetupStep.complete,
        progress: 1.0,
        message: AppStrings.setupCompleteReady,
      ));

      _stopSetupService();
    } on DioException catch (e) {
      _stopSetupService();
      onProgress(SetupState(
        step: SetupStep.error,
        error: '${AppStrings.downloadFailedCheckInternet} (${e.message})',
      ));
    } catch (e) {
      _stopSetupService();
      onProgress(SetupState(
        step: SetupStep.error,
        error: 'Setup failed: $e',
      ));
    }
  }
}

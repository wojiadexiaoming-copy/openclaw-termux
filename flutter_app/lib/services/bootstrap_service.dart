import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:openclaw/constants.dart';
import 'package:openclaw/models/setup_state.dart';
import 'package:openclaw/l10n/app_strings.dart';
import 'native_bridge.dart';

class BootstrapService {
  final Dio _dio = Dio();

  Future<void> _copyAssetToFile(String assetPath, String targetPath) async {
    final byteData = await rootBundle.load(assetPath);
    final file = File(targetPath);
    if (file.existsSync()) {
      try {
        file.deleteSync();
      } catch (_) {}
    }
    file.parent.createSync(recursive: true);
    final buffer = byteData.buffer;
    await file.writeAsBytes(
      buffer.asUint8List(byteData.offsetInBytes, byteData.lengthInBytes),
      flush: true,
    );
  }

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

      // Register native extract progress handler
      NativeBridge.setProgressHandler((step, file, progress) {
        SetupStep activeStep;
        String stepLabel = '';

        switch (step) {
          case 'rootfs':
            activeStep = SetupStep.extractingRootfs;
            stepLabel = AppStrings.isChinese ? '正在解压 Ubuntu 镜像' : 'Extracting Ubuntu rootfs';
            break;
          case 'nodejs':
            activeStep = SetupStep.installingNode;
            stepLabel = AppStrings.isChinese ? '正在部署 Node.js 运行环境' : 'Extracting Node.js';
            break;
          case 'openclaw':
            activeStep = SetupStep.installingOpenClaw;
            stepLabel = AppStrings.isChinese ? '正在安装 OpenClaw' : 'Extracting OpenClaw';
            break;
          case '9router':
            activeStep = SetupStep.installingNineRouter;
            stepLabel = AppStrings.isChinese ? '正在安装 9Router' : 'Extracting 9Router';
            break;
          default:
            return;
        }

        // Clean/shorten filename if needed so it fits on screen
        String displayFile = file;
        if (displayFile.length > 40) {
          displayFile = '...' + displayFile.substring(displayFile.length - 37);
        }

        final pct = (progress * 100).toStringAsFixed(1);
        final msg = '$stepLabel ($pct%)\n$displayFile';

        _updateSetupNotification('$stepLabel ($pct%)', progress: (progress * 100).round());
        onProgress(SetupState(
          step: activeStep,
          progress: progress,
          message: msg,
        ));
      });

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

          if (arch == 'aarch64') {
            onProgress(SetupState(
              step: SetupStep.downloadingRootfs,
              progress: 0.5,
              message: AppStrings.extractingBuiltInUbuntu,
            ));
            await _copyAssetToFile('assets/env/ubuntu-arm64.tar.gz', rootfsTarPath);
          } else {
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
          }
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

      // Step 3: Configure Bionic Bypass
      _updateSetupNotification(AppStrings.configureBionicBypass, progress: 45);
      onProgress(SetupState(
        step: SetupStep.configuringBypass,
        progress: 0.0,
        message: AppStrings.isChinese ? '正在配置 Bionic Bypass 兼容层...' : 'Configuring Bionic Bypass...',
      ));
      await NativeBridge.installBionicBypass();
      onProgress(SetupState(
        step: SetupStep.configuringBypass,
        progress: 1.0,
        message: AppStrings.done,
      ));

      // Step 3: Install Node.js (45-80%)
      bool isNodeExist = File('$rootfsDir/usr/local/bin/node').existsSync();
      bool nodeReinstalled = !isNodeExist;
      if (isNodeExist) {
        try {
          final versionStr = await NativeBridge.runInProot('node -v');
          final versionMatch = RegExp(r'v(\d+)\.').firstMatch(versionStr);
          if (versionMatch != null) {
            final majorVersion = int.parse(versionMatch.group(1)!);
            if (majorVersion < 22) {
              isNodeExist = false;
              nodeReinstalled = true;
            }
          } else {
            isNodeExist = false;
            nodeReinstalled = true;
          }
        } catch (_) {
          isNodeExist = false;
          nodeReinstalled = true;
        }
      }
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

        if (arch != 'aarch64') {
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
        }

        final nodeTarPath = '$filesDir/tmp/nodejs.tar.xz';
        final nodeTarUrl = AppConstants.getNodeTarballUrl(arch);
        onProgress(SetupState(
          step: SetupStep.installingNode,
          progress: 0.3,
          message: '${AppStrings.downloadingNodejs} ${AppConstants.nodeVersion}...',
        ));
        _updateSetupNotification(AppStrings.downloadingNodejs, progress: 55);
        if (arch == 'aarch64') {
          onProgress(SetupState(
            step: SetupStep.installingNode,
            progress: 0.5,
            message: AppStrings.preparingBuiltInNode,
          ));
          await _copyAssetToFile('assets/env/node-arm64.tar.xz', nodeTarPath);
        } else {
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
        }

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

      if (arch == 'aarch64') {
        // Step 4: Install OpenClaw (80-90%)
        final openclawBinPath = '/usr/local/bin/openclaw';
        final isOpenClawInstalled = !nodeReinstalled && File('$rootfsDir$openclawBinPath').existsSync();
        if (!isOpenClawInstalled) {
          _updateSetupNotification('Copying built-in OpenClaw...', progress: 81);
          onProgress(SetupState(
            step: SetupStep.installingOpenClaw,
            progress: 0.2,
            message: AppStrings.isChinese ? '正在释放内置 OpenClaw 资产...' : 'Copying built-in OpenClaw asset...',
          ));

          Directory('$rootfsDir/tmp').createSync(recursive: true);
          await _copyAssetToFile('assets/env/openclaw.tgz', '$rootfsDir/tmp/openclaw.tgz');

          _updateSetupNotification('Installing built-in OpenClaw...', progress: 84);
          onProgress(SetupState(
            step: SetupStep.installingOpenClaw,
            progress: 0.5,
            message: AppStrings.isChinese ? '正在离线解压安装 OpenClaw...' : 'Extracting built-in OpenClaw (Offline)...',
          ));

          await NativeBridge.extractPackageTarball(
            '$rootfsDir/tmp/openclaw.tgz',
            'openclaw',
          );
        } else {
          onProgress(SetupState(
            step: SetupStep.installingOpenClaw,
            progress: 1.0,
            message: 'OpenClaw (Skipped: Already installed)',
          ));
        }

        // Step 6: Install 9Router (90-100%)
        final nineRouterBinPath = '/usr/local/bin/9router';
        final isNineRouterInstalled = !nodeReinstalled && File('$rootfsDir$nineRouterBinPath').existsSync();
        if (!isNineRouterInstalled) {
          _updateSetupNotification('Copying built-in 9Router...', progress: 91);
          onProgress(SetupState(
            step: SetupStep.installingNineRouter,
            progress: 0.2,
            message: AppStrings.isChinese ? '正在释放内置 9Router 资产...' : 'Copying built-in 9Router asset...',
          ));

          Directory('$rootfsDir/tmp').createSync(recursive: true);
          await _copyAssetToFile('assets/env/9router.tgz', '$rootfsDir/tmp/9router.tgz');

          final routerMsg = AppStrings.isChinese ? '正在离线解压安装 9Router...' : 'Extracting built-in 9Router (Offline)...';
          _updateSetupNotification(routerMsg, progress: 94);
          onProgress(SetupState(
            step: SetupStep.installingNineRouter,
            progress: 0.5,
            message: routerMsg,
          ));

          await NativeBridge.extractPackageTarball(
            '$rootfsDir/tmp/9router.tgz',
            '9router',
          );
        } else {
          onProgress(SetupState(
            step: SetupStep.installingNineRouter,
            progress: 1.0,
            message: '9Router (Skipped: Already installed)',
          ));
        }
      } else {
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

        final openclawBinPath = '/usr/local/bin/openclaw';
        final isOpenClawInstalled = !nodeReinstalled && File('$rootfsDir$openclawBinPath').existsSync();
        if (!isOpenClawInstalled) {
          _updateSetupNotification('NPM installing OpenClaw from GitHub...', progress: 85);
          onProgress(SetupState(
            step: SetupStep.installingOpenClaw,
            progress: 0.5,
            message: 'npm install -g git+https://github.com/openclaw/openclaw.git',
          ));

          final npmCli = '/usr/local/lib/node_modules/npm/bin/npm-cli.js';
          final wrapper = '/root/.openclaw/node-wrapper.js';
          
          await NativeBridge.runInProot(
            'node $wrapper $npmCli install -g git+https://github.com/openclaw/openclaw.git',
            timeout: 1800,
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
        final isNineRouterInstalled = !nodeReinstalled && File('$rootfsDir$nineRouterBinPath').existsSync();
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
      }

      _updateSetupNotification(AppStrings.setupCompleteReady, progress: 100);
      onProgress(SetupState(
        step: SetupStep.complete,
        progress: 1.0,
        message: AppStrings.setupCompleteReady,
      ));
    } on DioException catch (e) {
      onProgress(SetupState(
        step: SetupStep.error,
        error: '${AppStrings.downloadFailedCheckInternet} (${e.message})',
      ));
    } catch (e) {
      onProgress(SetupState(
        step: SetupStep.error,
        error: 'Setup failed: $e',
      ));
    } finally {
      NativeBridge.removeProgressHandler();
      _stopSetupService();
    }
  }
}

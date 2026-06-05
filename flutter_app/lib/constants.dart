import 'package:openclaw/l10n/app_strings.dart';

class AppConstants {
  static String get dnsResolvContent => AppStrings.isChinese
      ? 'nameserver 223.5.5.5\nnameserver 119.29.29.29\nnameserver 180.76.76.76\nnameserver 114.114.114.114\nnameserver 223.6.6.6\n'
      : 'nameserver 8.8.8.8\nnameserver 8.8.4.4\n';

  static const String appName = 'OpenClaw';
  static const String version = '1.8.8';
  static const String packageName = 'com.nxg.openclawproot';

  /// Matches ANSI escape sequences (e.g. color codes in terminal output).
  static final ansiEscape = RegExp(r'\x1b\[[0-9;]*[a-zA-Z]');

  static const String authorName = 'Mithun Gowda B';
  static const String authorEmail = 'mithungowda.b7411@gmail.com';
  static const String githubUrl = 'https://github.com/mithun50/openclaw-termux';
  static const String license = 'MIT';

  static const String githubApiLatestRelease =
      'https://api.github.com/repos/mithun50/openclaw-termux/releases/latest';

  // NextGenX
  static const String orgName = 'NextGenX';
  static const String orgEmail = 'nxgextra@gmail.com';
  static const String instagramUrl = 'https://www.instagram.com/nexgenxplorer_nxg';
  static const String youtubeUrl = 'https://youtube.com/@nexgenxplorer?si=UG-wBC8UIyeT4bbw';
  static const String playStoreUrl = 'https://play.google.com/store/apps/dev?id=8262374975871504599';

  static const String gatewayHost = '127.0.0.1';
  static const int gatewayPort = 18789;
  static const String gatewayUrl = 'http://$gatewayHost:$gatewayPort';

  static const String ubuntuRootfsUrl =
      'https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.3-base-';
  static const String rootfsArm64 = '${ubuntuRootfsUrl}arm64.tar.gz';
  static const String rootfsArmhf = '${ubuntuRootfsUrl}armhf.tar.gz';
  static const String rootfsAmd64 = '${ubuntuRootfsUrl}amd64.tar.gz';

  static const String nodeVersion = '22.19.0';
  static const int healthCheckIntervalMs = 5000;
  static const int maxAutoRestarts = 5;

  // Node constants
  static const int wsReconnectBaseMs = 350;
  static const double wsReconnectMultiplier = 1.7;
  static const int wsReconnectCapMs = 8000;
  static const String nodeRole = 'node';
  static const int pairingTimeoutMs = 300000;

  static const String channelName = 'com.nxg.openclawproot/native';
  static const String eventChannelName = 'com.nxg.openclawproot/gateway_logs';

  static String getRootfsUrl(String arch) {
    // Current latest point release for Noble Numbat (24.04) on the server.
    const baseUrl = 'https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.4-base-';
    final suffix = arch == 'aarch64' ? 'arm64.tar.gz' : (arch == 'x86_64' ? 'amd64.tar.gz' : 'armhf.tar.gz');
    return '$baseUrl$suffix';
  }

  static String getNodeTarballUrl(String arch) {
    const nodeVer = '22.19.0';
    final baseUrl = 'https://nodejs.org/dist/v$nodeVer/node-v$nodeVer-linux-';
    switch (arch) {
      case 'aarch64':
        return '${baseUrl}arm64.tar.xz';
      case 'arm':
        return '${baseUrl}armv7l.tar.xz';
      case 'x86_64':
        return '${baseUrl}x64.tar.xz';
      default:
        return '${baseUrl}arm64.tar.xz';
    }
  }

  static String getOpenClawUrl() {
    return 'https://registry.npmjs.org/openclaw/-/openclaw-$version.tgz';
  }

  static String getNineRouterNpmUrl() {
    // Official NPM tarball for decolua/9router
    return 'https://registry.npmjs.org/9router/-/9router-0.3.69.tgz';
  }
}

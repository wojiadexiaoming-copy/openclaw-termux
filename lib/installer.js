/**
 * OpenClaw Installer - Handles environment setup for Termux
 */

import { execSync, spawn } from 'child_process';
import fs from 'fs';
import path from 'path';
import { installBypass, getBypassScriptPath, getNodeOptions } from './bionic-bypass.js';

const HOME = process.env.HOME || '/data/data/com.termux/files/home';
const BASHRC = path.join(HOME, '.bashrc');
const ZSHRC = path.join(HOME, '.zshrc');
const PROOT_DISTRO_DIR = '/data/data/com.termux/files/usr/var/lib/proot-distro';
const ASSETS_ENV = path.join(process.cwd(), 'assets', 'env');

function getArch() {
  const arch = process.arch;
  if (arch === 'arm64') return 'aarch64';
  if (arch === 'x64') return 'x86_64';
  return arch; // arm, ia32 etc mapping might differ
}

export function checkDependencies() {
  const deps = {
    node: false,
    npm: false,
    git: false,
    proot: false
  };

  try {
    execSync('node --version', { stdio: 'pipe' });
    deps.node = true;
  } catch { /* not installed */ }

  try {
    execSync('npm --version', { stdio: 'pipe' });
    deps.npm = true;
  } catch { /* not installed */ }

  try {
    execSync('git --version', { stdio: 'pipe' });
    deps.git = true;
  } catch { /* not installed */ }

  try {
    execSync('command -v proot-distro', { stdio: 'pipe' });
    deps.proot = true;
  } catch { /* not installed */ }

  return deps;
}

export function installTermuxDeps() {
  console.log('Installing Termux dependencies...');

  const packages = ['nodejs-lts', 'git', 'openssh'];

  try {
    execSync('pkg update -y', { stdio: 'inherit' });
    execSync(`pkg install -y ${packages.join(' ')}`, { stdio: 'inherit' });
    return true;
  } catch (err) {
    console.error('Failed to install Termux packages:', err.message);
    return false;
  }
}

export function setupBionicBypass() {
  console.log('Setting up Bionic Bypass...');

  const scriptPath = installBypass();
  const nodeOptions = getNodeOptions();
  const exportLine = `export NODE_OPTIONS="${nodeOptions}"`;

  // Add to shell configs
  for (const rcFile of [BASHRC, ZSHRC]) {
    if (fs.existsSync(rcFile)) {
      const content = fs.readFileSync(rcFile, 'utf8');
      if (!content.includes('bionic-bypass')) {
        fs.appendFileSync(rcFile, `\n# OpenClaw Bionic Bypass\n${exportLine}\n`);
        console.log(`Updated ${path.basename(rcFile)}`);
      }
    }
  }

  // Also set for current session
  process.env.NODE_OPTIONS = nodeOptions;

  return scriptPath;
}

export function installOpenClaw() {
  console.log('Installing OpenClaw...');

  try {
    execSync('npm install -g openclaw@2026.5.28', { stdio: 'inherit' });
    return true;
  } catch (err) {
    console.error('Failed to install OpenClaw:', err.message);
    console.log('You may need to install it manually: npm install -g openclaw@2026.5.28');
    return false;
  }
}

export function configureTermux() {
  console.log('Configuring Termux for background operation...');

  // Create wake-lock script
  const wakeLockScript = path.join(HOME, '.openclaw', 'wakelock.sh');
  const wakeLockContent = `#!/bin/bash
# Keep Termux awake while OpenClaw runs
termux-wake-lock
trap "termux-wake-unlock" EXIT
exec "$@"
`;

  fs.writeFileSync(wakeLockScript, wakeLockContent, 'utf8');
  fs.chmodSync(wakeLockScript, '755');

  console.log('Wake-lock script created');
  console.log('');
  console.log('IMPORTANT: Disable battery optimization for Termux in Android settings!');

  return true;
}

export function getInstallStatus() {
  // Check proot-distro
  let hasProot = false;
  try {
    execSync('command -v proot-distro', { stdio: 'pipe' });
    hasProot = true;
  } catch { /* not installed */ }

  // Check if ubuntu is installed by checking rootfs directory
  let hasUbuntu = false;
  try {
    hasUbuntu = fs.existsSync(path.join(PROOT_DISTRO_DIR, 'installed-rootfs', 'ubuntu'));
  } catch { /* check failed */ }

  // Check if openclaw exists in proot ubuntu
  let hasOpenClawInProot = false;
  if (hasUbuntu) {
    try {
      const openclawPkg = path.join(PROOT_DISTRO_DIR, 'installed-rootfs', 'ubuntu', 'usr', 'local', 'lib', 'node_modules', 'openclaw', 'package.json');
      const hasNode = fs.existsSync(path.join(PROOT_DISTRO_DIR, 'installed-rootfs', 'ubuntu', 'usr', 'local', 'bin', 'node'));
      hasOpenClawInProot = fs.existsSync(openclawPkg) && hasNode;
    } catch { /* check failed */ }

    // Fallback: proot exec
    if (!hasOpenClawInProot) {
      try {
        execSync('proot-distro login ubuntu -- bash -lc "command -v openclaw"', { stdio: 'pipe', timeout: 30000 });
        hasOpenClawInProot = true;
      } catch { /* not installed */ }
    }
  }

  // Check bionic bypass in proot
  let hasBionicBypassInProot = false;
  try {
    const prootBypassPath = path.join(PROOT_DISTRO_DIR, 'installed-rootfs', 'ubuntu', 'root', '.openclaw', 'bionic-bypass.js');
    hasBionicBypassInProot = fs.existsSync(prootBypassPath);
  } catch { /* check failed */ }

  return {
    proot: hasProot,
    ubuntu: hasUbuntu,
    openClawInProot: hasOpenClawInProot,
    bionicBypassInProot: hasBionicBypassInProot,
    bionicBypass: fs.existsSync(getBypassScriptPath()),
    nodeOptions: process.env.NODE_OPTIONS?.includes('bionic-bypass') || false,
    openClaw: (() => {
      try {
        execSync('command -v openclaw', { stdio: 'pipe' });
        return true;
      } catch { return false; }
    })()
  };
}

export function installProot() {
  const arch = getArch();
  const projectRoot = process.cwd();
  const parentDir = path.dirname(projectRoot);
  
  // Search for local debs in project root or parent dir
  const prootDeb = [`proot_5.1.107-70_${arch}.deb`, `libtalloc_2.4.3_${arch}.deb`].map(f => {
    if (fs.existsSync(path.join(projectRoot, f))) return path.join(projectRoot, f);
    if (fs.existsSync(path.join(parentDir, f))) return path.join(parentDir, f);
    return null;
  }).filter(f => f !== null);

  if (prootDeb.length === 2) {
    console.log(`Using local packages for proot installation: ${prootDeb.map(f => path.basename(f)).join(', ')}`);
    try {
      execSync(`dpkg -i ${prootDeb.join(' ')}`, { stdio: 'inherit' });
      return true;
    } catch (err) {
      console.warn('Failed to install local debs, falling back to pkg:', err.message);
    }
  }

  console.log('Installing proot-distro via pkg...');
  try {
    execSync('pkg install -y proot-distro', { stdio: 'inherit' });
    return true;
  } catch (err) {
    console.error('Failed to install proot-distro:', err.message);
    return false;
  }
}

export function installUbuntu() {
  const arch = process.arch === 'arm64' ? 'arm64' : (process.arch === 'x64' ? 'amd64' : 'arm');
  const localImage = path.join(ASSETS_ENV, `ubuntu-${arch}.tar.gz`);

  if (fs.existsSync(localImage)) {
    console.log(`Using local Ubuntu image: ${path.basename(localImage)}`);
    try {
      // Use restore command for offline installation
      execSync(`proot-distro restore ${localImage}`, { stdio: 'inherit' });
      return true;
    } catch (err) {
      console.warn('Failed to restore local image, falling back to network install:', err.message);
    }
  }

  console.log('Installing Ubuntu in proot via network...');
  try {
    execSync('proot-distro install ubuntu', { stdio: 'inherit' });
    return true;
  } catch (err) {
    console.error('Failed to install Ubuntu:', err.message);
    return false;
  }
}

export function setupProotUbuntu() {
  const arch = process.arch === 'arm64' ? 'arm64' : (process.arch === 'x64' ? 'x64' : 'arm');
  const localNode = path.join(ASSETS_ENV, `node-${arch}.tar.xz`);
  const localOpenClaw = path.join(ASSETS_ENV, 'openclaw.tgz');

  if (fs.existsSync(localNode) && fs.existsSync(localOpenClaw)) {
    console.log('Detected offline assets for Node.js and OpenClaw. Starting offline setup...');
    
    try {
      const UBUNTU_USR_LOCAL = path.join(PROOT_DISTRO_DIR, 'installed-rootfs', 'ubuntu', 'usr', 'local');
      const UBUNTU_ROOT = path.join(PROOT_DISTRO_DIR, 'installed-rootfs', 'ubuntu', 'root');

      // 1. Install Node.js
      console.log('  Deploying Node.js...');
      execSync(`tar -xJf ${localNode} -C ${UBUNTU_USR_LOCAL} --strip-components=1`, { stdio: 'inherit' });

      // 2. Install OpenClaw
      console.log('  Deploying OpenClaw...');
      const openclawDir = path.join(UBUNTU_USR_LOCAL, 'lib', 'node_modules', 'openclaw');
      if (!fs.existsSync(openclawDir)) fs.mkdirSync(openclawDir, { recursive: true });
      execSync(`tar -xzf ${localOpenClaw} -C ${openclawDir} --strip-components=1`, { stdio: 'inherit' });

      // 3. Create symlink
      console.log('  Creating symlinks...');
      execSync(`proot-distro login ubuntu -- ln -sf /usr/local/lib/node_modules/openclaw/bin/openclaw /usr/local/bin/openclaw`, { stdio: 'inherit' });

      console.log('✓ Offline setup completed successfully');
      return true;
    } catch (err) {
      console.warn('Offline setup failed, falling back to online setup:', err.message);
    }
  }

  console.log('Starting online setup for Node.js and OpenClaw...');
  const setupScript = `
    apt update && apt upgrade -y
    apt install -y curl wget git
    curl -fsSL https://deb.nodesource.com/setup_22.x | bash -
    apt install -y nodejs
    npm install -g openclaw@2026.5.28
  `;

  try {
    execSync(`proot-distro login ubuntu -- bash -c '${setupScript}'`, { stdio: 'inherit' });
    return true;
  } catch (err) {
    console.error('Failed to setup Ubuntu:', err.message);
    return false;
  }
}

export function setupBionicBypassInProot() {
  console.log('Setting up Bionic Bypass in proot Ubuntu...');

  const bypassScript = `
const os = require('os');
const originalNetworkInterfaces = os.networkInterfaces;
os.networkInterfaces = function() {
  try {
    const interfaces = originalNetworkInterfaces.call(os);
    if (interfaces && Object.keys(interfaces).length > 0) {
      return interfaces;
    }
  } catch (e) {}
  return {
    lo: [{
      address: '127.0.0.1',
      netmask: '255.0.0.0',
      family: 'IPv4',
      mac: '00:00:00:00:00:00',
      internal: true,
      cidr: '127.0.0.1/8'
    }]
  };
};
`;

  const prootBypassPath = path.join(PROOT_UBUNTU_ROOT, '.openclaw', 'bionic-bypass.js');
  const prootBypassDir = path.dirname(prootBypassPath);

  try {
    if (!fs.existsSync(prootBypassDir)) {
      fs.mkdirSync(prootBypassDir, { recursive: true });
    }
    fs.writeFileSync(prootBypassPath, bypassScript, 'utf8');

    // Add to bashrc in proot
    const prootBashrc = path.join(PROOT_UBUNTU_ROOT, '.bashrc');
    const exportLine = 'export NODE_OPTIONS="--require /root/.openclaw/bionic-bypass.js"';

    let bashrcContent = '';
    if (fs.existsSync(prootBashrc)) {
      bashrcContent = fs.readFileSync(prootBashrc, 'utf8');
    }

    if (!bashrcContent.includes('bionic-bypass')) {
      fs.appendFileSync(prootBashrc, `\n# OpenClaw Bionic Bypass\n${exportLine}\n`);
    }

    console.log('Bionic Bypass configured in proot Ubuntu');
    return true;
  } catch (err) {
    console.error('Failed to setup Bionic Bypass in proot:', err.message);
    return false;
  }
}

export function runInProot(command) {
  const nodeOptions = '--require /root/.openclaw/bionic-bypass.js';
  return spawn('proot-distro', ['login', 'ubuntu', '--', 'bash', '-c', `export NODE_OPTIONS="${nodeOptions}" && ${command}`], {
    stdio: 'inherit'
  });
}

export function runInProotWithCallback(command, onFirstOutput) {
  const nodeOptions = '--require /root/.openclaw/bionic-bypass.js';
  let firstOutput = true;

  const proc = spawn('proot-distro', ['login', 'ubuntu', '--', 'bash', '-c', `export NODE_OPTIONS="${nodeOptions}" && ${command}`], {
    stdio: ['inherit', 'pipe', 'pipe']
  });

  proc.stdout.on('data', (data) => {
    if (firstOutput) {
      firstOutput = false;
      onFirstOutput();
    }
    process.stdout.write(data);
  });

  proc.stderr.on('data', (data) => {
    if (firstOutput) {
      firstOutput = false;
      onFirstOutput();
    }
    // Filter out harmless proot warnings
    const str = data.toString();
    if (!str.includes('proot warning') && !str.includes("can't sanitize")) {
      process.stderr.write(data);
    }
  });

  return proc;
}

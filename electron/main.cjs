const { app, BrowserWindow, shell, dialog } = require('electron');
const { appendFileSync, mkdirSync } = require('node:fs');
const path = require('node:path');
const { pathToFileURL } = require('node:url');

function logStartup(msg) {
  try {
    const dir = app.getPath('userData');
    mkdirSync(dir, { recursive: true });
    appendFileSync(path.join(dir, 'startup.log'), `[${new Date().toISOString()}] ${msg}\n`, 'utf8');
  } catch {
    // ignore
  }
}

let mainWindow = null;
let serverHandle = null;

// Single-instance lock (clicking desktop icon again brings existing window to front)
const gotLock = app.requestSingleInstanceLock();
if (!gotLock) {
  app.quit();
} else {
  app.on('second-instance', () => {
    if (mainWindow) {
      if (mainWindow.isMinimized()) mainWindow.restore();
      mainWindow.focus();
    }
  });
}

async function bootBackend() {
  const isPackaged = app.isPackaged;
  const appRoot = path.resolve(__dirname, '..');

  // Writable sessions directory (AppData\Roaming\LeanHardware\sessions when packaged)
  process.env.LEAN4DV_SESSIONS_DIR = isPackaged
    ? path.join(app.getPath('userData'), 'sessions')
    : path.join(appRoot, 'sessions');

  // Unpacked LeanSpecCore library directory (lean.exe cannot read inside app.asar)
  process.env.LEAN4DV_LEAN_LIB_DIR = isPackaged
    ? path.join(process.resourcesPath, 'lean')
    : path.join(appRoot, 'lean');

  // Built React frontend directory
  process.env.LEAN4DV_DIST_DIR = path.join(appRoot, 'dist');

  const serverEntryUrl = pathToFileURL(path.join(appRoot, 'server', 'index.js')).href;
  const mod = await import(serverEntryUrl);
  return await mod.startServer({ preferredPort: 3847 });
}

function createWindow(url) {
  const iconPath = path.resolve(__dirname, '..', 'build', 'icon.ico');
  mainWindow = new BrowserWindow({
    width: 1440,
    height: 900,
    minWidth: 1024,
    minHeight: 680,
    title: 'LeanHardware · Stage 1 Formal Spec Workbench',
    icon: iconPath,
    backgroundColor: '#0a0d11',
    autoHideMenuBar: true,
    show: false,
    webPreferences: {
      contextIsolation: true,
      nodeIntegration: false,
    },
  });

  mainWindow.once('ready-to-show', () => {
    mainWindow.show();
  });

  mainWindow.webContents.setWindowOpenHandler(({ url: targetUrl }) => {
    if (targetUrl.startsWith('http://') || targetUrl.startsWith('https://')) {
      shell.openExternal(targetUrl);
    }
    return { action: 'deny' };
  });

  mainWindow.on('closed', () => {
    mainWindow = null;
  });

  mainWindow.loadURL(url);
}

app.whenReady().then(async () => {
  try {
    logStartup(`App ready (isPackaged=${app.isPackaged})`);
    serverHandle = await bootBackend();
    logStartup(`Backend started at ${serverHandle.url}`);
    createWindow(serverHandle.url);
  } catch (err) {
    logStartup(`ERROR: ${err?.stack || err?.message || String(err)}`);
    dialog.showErrorBox(
      'LeanHardware 启动失败',
      `内嵌验证服务启动出错：\n${err?.stack || err?.message || String(err)}`
    );
    app.quit();
  }

  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0 && serverHandle?.url) {
      createWindow(serverHandle.url);
    }
  });
});

app.on('window-all-closed', () => {
  if (serverHandle?.server) {
    try {
      serverHandle.server.close();
    } catch {
      // ignore
    }
  }
  if (process.platform !== 'darwin') {
    app.quit();
  }
});

const { app, BrowserWindow, net, session, shell, dialog } = require("electron");
const { randomUUID } = require("node:crypto");
const { stat } = require("node:fs/promises");
const path = require("node:path");
const { fileURLToPath, pathToFileURL } = require("node:url");

const origin = "https://excalidraw.com";
const webRoot = path.join(__dirname, "web");
const fileRoute = "/__desktop_open__/";
const pendingFiles = new Map();
let mainWindow;
let initialFile = selectedFile(process.argv.slice(app.isPackaged ? 1 : 2), process.cwd());

function selectedFile(args, cwd) {
  for (const arg of args) {
    if (arg.startsWith("-")) continue;
    let file = arg;
    try {
      if (arg.startsWith("file:")) file = fileURLToPath(arg);
      else if (/^[a-z][a-z\d+.-]*:/i.test(arg)) continue;
    } catch {
      continue;
    }
    if (path.extname(file).toLowerCase() === ".excalidraw") return path.resolve(cwd, file);
  }
}

async function sceneURL(file) {
  try {
    if (!(await stat(file)).isFile()) throw new Error("Not a regular file");
    const route = `${fileRoute}${randomUUID()}`;
    pendingFiles.set(route, file);
    setTimeout(() => pendingFiles.delete(route), 60000).unref();
    return `${origin}/#url=${encodeURIComponent(`${origin}${route}`)}`;
  } catch (error) {
    dialog.showErrorBox("Could not open drawing", `${path.basename(file)}\n${error.message}`);
    return `${origin}/`;
  }
}

function openExternal(url) {
  if (["https:", "http:", "mailto:"].includes(new URL(url).protocol)) {
    shell.openExternal(url).catch(console.error);
  }
}

async function start() {
  app.on("second-instance", (_event, argv, cwd) => {
    const file = selectedFile(argv.slice(app.isPackaged ? 1 : 2), cwd);
    if (!mainWindow) {
      if (file) initialFile = file;
      return;
    }
    if (mainWindow.isMinimized()) mainWindow.restore();
    mainWindow.focus();
    if (file) {
      sceneURL(file).then((url) => {
        if (url !== `${origin}/` && !mainWindow.isDestroyed()) return mainWindow.loadURL(url);
      }).catch(console.error);
    }
  });
  await app.whenReady();
  const desktop = session.defaultSession;
  await desktop.protocol.handle("https", async (request) => {
    const url = new URL(request.url);
    if (url.origin !== origin) {
      return desktop.fetch(request, { bypassCustomProtocolHandlers: true });
    }
    if (request.method !== "GET") {
      return new Response(null, { status: 405 });
    }

    if (url.pathname.startsWith(fileRoute)) {
      const file = pendingFiles.get(url.pathname);
      if (!file) return new Response(null, { status: 404 });
      pendingFiles.delete(url.pathname);
      try {
        const response = await net.fetch(pathToFileURL(file).href);
        return new Response(response.body, {
          headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
        });
      } catch {
        return new Response(null, { status: 404 });
      }
    }

    const file = path.resolve(webRoot, `.${decodeURIComponent(url.pathname)}`);
    if (file !== webRoot && !file.startsWith(`${webRoot}${path.sep}`)) {
      return new Response(null, { status: 404 });
    }
    return net.fetch(pathToFileURL(file === webRoot ? path.join(webRoot, "index.html") : file).href);
  });

  const window = new BrowserWindow({
    width: 1280,
    height: 800,
    autoHideMenuBar: true,
    icon: path.join(webRoot, "android-chrome-512x512.png"),
    webPreferences: { sandbox: true, contextIsolation: true, nodeIntegration: false },
  });
  window.webContents.on("will-navigate", (event) => {
    const { url } = event;
    if (new URL(url).origin !== origin) {
      event.preventDefault();
      openExternal(url);
    }
  });
  window.webContents.setWindowOpenHandler(({ url }) => {
    openExternal(url);
    return { action: "deny" };
  });
  mainWindow = window;
  await window.loadURL(initialFile ? await sceneURL(initialFile) : `${origin}/`);
}

if (app.requestSingleInstanceLock()) {
  app.on("window-all-closed", () => app.quit());
  start().catch((error) => {
    console.error(error);
    app.exit(1);
  });
} else {
  app.quit();
}

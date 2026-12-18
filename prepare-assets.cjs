const fs = require("node:fs");
const path = require("node:path");

const web = path.join(__dirname, "desktop/web");
const assets = path.join(web, "assets");
const cdn = "https://excalidraw.nyc3.cdn.digitaloceanspaces.com/oss/";
const html = path.join(web, "index.html");
const index = fs.readFileSync(html, "utf8")
  .replace(/window\.EXCALIDRAW_ASSET_PATH = \[[\s\S]*?\];/, 'window.EXCALIDRAW_ASSET_PATH = "/";')
  .replaceAll(cdn, "/")
  .replace(/<script>\/\/ need to load this script dynamically[\s\S]*?<\/script>/, "");
fs.writeFileSync(html, index);

const assistant = path.join(__dirname, "upstream/packages/excalidraw/fonts/Assistant");
const fonts = path.join(web, "fonts/Assistant");
fs.cpSync(assistant, fonts, { recursive: true, filter: (file) => file === assistant || file.endsWith(".woff2") });
for (const name of fs.readdirSync(assets).filter((name) => name.endsWith(".css"))) {
  const css = path.join(assets, name);
  const contents = fs.readFileSync(css, "utf8")
    .replaceAll(cdn, "/")
    .replace(/,url\(\.\/Assistant-[^)]+\) format\("woff2"\)/g, "");
  fs.writeFileSync(css, contents);
}

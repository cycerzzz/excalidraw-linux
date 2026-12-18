# Excalidraw for Linux

Unofficial Linux desktop packaging for [Excalidraw](https://github.com/excalidraw/excalidraw), the open-source whiteboard. The editor runs offline for drawing, autosave, and local files. Live collaboration and share links need internet access.

## Download

Choose a package from [GitHub Releases](https://github.com/cycerzzz/excalidraw-linux/releases):

| Package | Use it on |
| --- | --- |
| `.AppImage` | Most desktop Linux distros. Make it executable or import it into Gear Lever. |
| `.deb` | Debian or Ubuntu: `sudo apt install ./<file>.deb` |
| `.rpm` | Fedora: `sudo dnf install ./<file>.rpm` |

Use `x86_64` or `amd64` for Intel and AMD PCs. Use `arm64` or `aarch64` for 64-bit ARM. The x86-64 builds were tested on Fedora; ARM64 packages were built and inspected.

## Build from source

From this directory, build the latest stable Excalidraw release or select a release tag:

```bash
bash build-appimage.sh
bash build-appimage.sh v0.18.1
bash build-appimage.sh --arch arm64
bash build-appimage.sh --format deb
bash build-appimage.sh --format rpm --arch arm64 --output-dir ./dist
```

Use `--format appimage`, `--format deb` (Debian/Ubuntu), or `--format rpm` (Fedora) with `--arch x64` (Intel/AMD) or `--arch arm64`. The defaults are AppImage and x64.

The builder uses Git, curl, Node.js, npm, and Corepack on Linux. It also needs `readelf` for AppImage, `ar` and `xz` for `.deb`, or `rpm`, `rpmbuild`, and `xz` for `.rpm`. Electron Builder's packaging tool needs `libcrypt.so.1` for `.deb` and `.rpm` builds. On Fedora, it comes from `libxcrypt-compat`; on Debian/Ubuntu, from `libcrypt1`.

The script builds in a temporary directory and saves the package to Downloads unless you set `--output-dir`. If a file already exists, press Enter to skip or type `o` to overwrite it after a successful build. Without a terminal, the builder skips existing files.

If `/tmp` has a small quota, set `TMPDIR` to a directory on a disk with more free space.

Close the running editor, then use Gear Lever to replace the old AppImage. The builder uses the same Excalidraw profile for autosave across versions.

If your file manager does not recognize `.excalidraw` as a drawing on another machine, register the file type for your account:

```bash
xdg-mime install --mode user ./excalidraw-mime.xml
```

Then choose Excalidraw as the default app for a drawing in your file manager.

## Release automation

GitHub Actions checks the latest stable upstream release daily. When its tag is new to this repository, it builds all six packages and publishes them together with SHA-256 checksums. You can also run **Build Linux release** manually from the Actions tab.

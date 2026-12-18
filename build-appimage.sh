#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf 'Usage: %s [vMAJOR.MINOR.PATCH] [--format appimage|deb|rpm] [--arch x64|arm64] [--output-dir DIR]\n' "$0"
  printf 'Defaults: latest stable release, AppImage, x64, Downloads.\n'
}

tag=
format=appimage
arch=x64
output=
while (( $# )); do
  case $1 in
    --help) usage; exit 0 ;;
    --format|--arch|--output-dir)
      if [[ -z ${2:-} || $2 == --* ]]; then usage >&2; exit 2; fi
      case $1 in
        --format) format=$2 ;;
        --arch) arch=$2 ;;
        --output-dir) output=$2 ;;
      esac
      shift
      ;;
    v*)
      if [[ -n $tag ]]; then usage >&2; exit 2; fi
      tag=$1
      ;;
    *) usage >&2; exit 2 ;;
  esac
  shift
done

case "$format:$arch" in
  appimage:x64) extension=AppImage; package_arch=x86_64 ;;
  appimage:arm64) extension=AppImage; package_arch=arm64 ;;
  deb:x64) extension=deb; package_arch=amd64 ;;
  deb:arm64) extension=deb; package_arch=arm64 ;;
  rpm:x64) extension=rpm; package_arch=x86_64 ;;
  rpm:arm64) extension=rpm; package_arch=aarch64 ;;
  *) usage >&2; exit 2 ;;
esac

host_arch=$(uname -m)
if [[ $(uname -s) != Linux || ( $host_arch != x86_64 && $host_arch != aarch64 ) ]]; then
  printf 'Run this builder on Linux x86-64 or ARM64.\n' >&2
  exit 1
fi

tools=(curl git node npm corepack)
case $format in
  appimage) tools+=(readelf) ;;
  deb) tools+=(ar xz) ;;
  rpm) tools+=(rpm rpmbuild xz) ;;
esac
for tool in "${tools[@]}"; do
  if ! command -v "$tool" >/dev/null; then
    printf 'Required command missing: %s\n' "$tool" >&2
    exit 1
  fi
done

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
if [[ -z $tag ]]; then
  tag=$(curl -fsSL --retry 2 --max-time 30 https://api.github.com/repos/excalidraw/excalidraw/releases/latest |
    node -p 'JSON.parse(require("node:fs").readFileSync(0, "utf8")).tag_name')
fi
if [[ ! $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  printf 'Expected a stable release tag such as v0.18.1; got %s\n' "$tag" >&2
  exit 2
fi

if [[ -z $output ]]; then
  output=$(xdg-user-dir DOWNLOAD 2>/dev/null || printf '%s\n' "$HOME/Downloads")
fi
mkdir -p -- "$output"
name="Excalidraw-${tag#v}-desktop.2-$package_arch.$extension"
destination="$output/$name"
overwrite=false
if [[ -e $destination || -L $destination ]]; then
  printf 'Already exists: %s\n' "$destination"
  if [[ -t 0 ]] && read -r -p 'Overwrite or skip? [o/S] ' choice &&
    [[ ${choice,,} == o || ${choice,,} == overwrite ]]; then
    overwrite=true
  else
    printf 'Skipped.\n'
    exit 0
  fi
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/excalidraw-build.XXXXXXXX")
staged=
cleanup() {
  if [[ -n $staged ]]; then rm -f -- "$staged"; fi
  rm -rf -- "$work"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir "$work/desktop" "$work/tooling" "$work/tmp"
export TMPDIR="$work/tmp"
cp -- "$root/desktop/"{main.cjs,package.json} "$work/desktop/"
cp -- "$root/tooling/"{package.json,package-lock.json} "$work/tooling/"
cp -- "$root/prepare-assets.cjs" "$work/"

printf 'Building Excalidraw %s (%s, %s)\n' "$tag" "$extension" "$arch"
git clone --quiet --depth 1 --branch "$tag" https://github.com/excalidraw/excalidraw.git "$work/upstream"
git -C "$work/upstream" show-ref --verify --quiet "refs/tags/$tag"
(
  cd "$work/upstream"
  corepack yarn install --frozen-lockfile --non-interactive
  corepack yarn --cwd excalidraw-app build:app:docker
)
cp -R -- "$work/upstream/excalidraw-app/build" "$work/desktop/web"
cp -- "$work/upstream/LICENSE" "$work/desktop/"
node "$work/prepare-assets.cjs"
npm --prefix "$work/tooling" ci --no-audit --no-fund
(
  cd "$work/desktop"
  npm pkg set "version=${tag#v}"
  ../tooling/node_modules/.bin/electron-builder --linux "$extension" "--$arch" --publish never
)

package="$work/dist/$name"
mode=0644
case $format in
  appimage)
    mode=0755
    machine='Advanced Micro Devices X86-64'
    if [[ $arch == arm64 ]]; then machine=AArch64; fi
    LC_ALL=C readelf -h "$package" | grep -E "Machine:[[:space:]]+$machine$" >/dev/null
    if [[ $arch:$host_arch == x64:x86_64 || $arch:$host_arch == arm64:aarch64 ]]; then
      "$package" --appimage-version >/dev/null
    fi
    ;;
  deb) [[ $(ar p "$package" debian-binary) == 2.0 ]] ;;
  rpm) [[ $(rpm -qp --qf '%{ARCH}' "$package") == "$package_arch" ]] ;;
esac
staged=$(mktemp -- "$output/.excalidraw-build.XXXXXXXX")
install -m "$mode" -- "$package" "$staged"
if "$overwrite"; then
  mv -fT -- "$staged" "$destination"
else
  ln -T -- "$staged" "$destination"
fi
printf 'Built: %s\n' "$destination"

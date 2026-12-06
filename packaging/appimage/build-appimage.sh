#!/usr/bin/env bash
# Empacota o executável Linux exportado pelo Godot num AppImage.
#
# Uso: packaging/appimage/build-appimage.sh <executavel> <saida.AppImage>
#   ex.: packaging/appimage/build-appimage.sh build/lojas/SinucaDoZe.x86_64 build/SinucaDoZe-x86_64.AppImage
#
# Precisa do appimagetool no PATH (ou na variável APPIMAGETOOL).
# https://github.com/AppImage/appimagetool/releases
set -euo pipefail

bin="${1:?informe o executável exportado (ex.: build/lojas/SinucaDoZe.x86_64)}"
out="${2:?informe o arquivo de saída (ex.: build/SinucaDoZe-x86_64.AppImage)}"
tool="${APPIMAGETOOL:-appimagetool}"

root="$(cd "$(dirname "$0")/../.." && pwd)"
id="io.github.LostBoyzStudio.Sinuca-Do_Ze"
appdir="$(mktemp -d)/SinucaDoZe.AppDir"
trap 'rm -rf "$(dirname "$appdir")"' EXIT

# Estrutura do AppDir: o executável, o atalho, o ícone e a ficha da loja (AppStream).
install -Dm755 "$bin" "$appdir/usr/bin/sinuca-do-ze"
install -Dm644 "$root/packaging/$id.desktop" "$appdir/usr/share/applications/$id.desktop"
install -Dm644 "$root/packaging/$id.png" "$appdir/usr/share/icons/hicolor/512x512/apps/$id.png"
install -Dm644 "$root/packaging/$id.metainfo.xml" "$appdir/usr/share/metainfo/$id.appdata.xml"

# O appimagetool exige o atalho e o ícone também na raiz do AppDir.
ln -s "usr/share/applications/$id.desktop" "$appdir/$id.desktop"
ln -s "usr/share/icons/hicolor/512x512/apps/$id.png" "$appdir/$id.png"
ln -s "$id.png" "$appdir/.DirIcon"

cat > "$appdir/AppRun" <<'EOF'
#!/bin/sh
HERE="$(dirname "$(readlink -f "$0")")"
exec "$HERE/usr/bin/sinuca-do-ze" "$@"
EOF
chmod +x "$appdir/AppRun"

mkdir -p "$(dirname "$out")"
ARCH=x86_64 "$tool" --no-appstream "$appdir" "$out"
echo "AppImage gerado: $out"

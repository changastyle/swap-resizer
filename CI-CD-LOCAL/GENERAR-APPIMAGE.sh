#!/usr/bin/env bash
# ============================================================================
#  GENERAR-APPIMAGE.sh — build LOCAL de Swap Resizer
#  Produce OUT/SwapResizer-x86_64.AppImage (PyInstaller onefile + AppDir).
#  El mismo script corre .github/workflows/release.yml en la nube.
#  Requisitos: python3 + pip + curl (appimagetool se descarga solo).
# ============================================================================
set -euo pipefail
cd "$(dirname "$0")/.."

# Si hay .venv usarla; si no, el python3 del PATH (= setup-python en CI)
PYBIN="python3"
if [ -x .venv/bin/python ]; then
    PYBIN=".venv/bin/python"
fi

echo "==> Dependencias python"
"$PYBIN" -m pip install -q --upgrade pip
"$PYBIN" -m pip install -q -r requirements.txt pyinstaller

echo "==> PyInstaller (onefile, ventana)"
# apply_swap.sh va embebido: en runtime __file__ apunta al _MEIPASS y
# APPLY_SCRIPT (SCRIPT_DIR/apply_swap.sh) resuelve dentro del bundle.
"$PYBIN" -m PyInstaller --noconfirm --clean \
    --onefile --windowed \
    --name SwapResizer \
    --add-data "apply_swap.sh:." \
    swap_resizer.py

# Compatibilidad glibc: los binarios solo corren en glibc >= la del build.
# Si el binario pide una glibc más nueva que el objetivo, el AppImage
# fallará en distros viejas -> hay que compilar en una distro más vieja
# (en CI: ubuntu-24.04, NUNCA ubuntu-latest).
MAX_GLIBC="2.39"
REQ=$(objdump -T dist/SwapResizer \
    | grep -oE 'GLIBC_[0-9]+\.[0-9]+' | sort -uV | tail -1 | sed 's/GLIBC_//')
if [ -n "$REQ" ] && \
   [ "$(printf '%s\n%s\n' "$MAX_GLIBC" "$REQ" | sort -V | tail -1)" != "$MAX_GLIBC" ]; then
    echo "ERROR: el binario requiere GLIBC_$REQ > GLIBC_$MAX_GLIBC." >&2
    echo "Compila en una distro más vieja (ubuntu-24.04 en CI)." >&2
    exit 1
fi
echo "    GLIBC máxima requerida: ${REQ:-ninguna} (objetivo <= $MAX_GLIBC)"

echo "==> AppDir"
APPDIR="OUT/AppDir"
rm -rf OUT
mkdir -p "$APPDIR/usr/bin" "$APPDIR/usr/lib"
cp dist/SwapResizer "$APPDIR/usr/bin/"

# Qt >= 6.5 exige libxcb-cursor en X11: la empaquetamos para que el
# AppImage no dependa de que el host la tenga instalada.
CURSOR_LIB="$(ldconfig -p | awk '/libxcb-cursor\.so\.0/{print $NF; exit}')"
if [ -z "$CURSOR_LIB" ]; then
    echo "ERROR: falta libxcb-cursor0 para compilar" >&2
    echo "       (sudo apt install libxcb-cursor0)" >&2
    exit 1
fi
cp -L "$CURSOR_LIB" "$APPDIR/usr/lib/libxcb-cursor.so.0"

cat > "$APPDIR/swap-resizer.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Swap Resizer
Comment=Monitoriza y redimensiona el swapfile
Exec=SwapResizer
Icon=swap-resizer
Categories=System;Utility;
Terminal=false
EOF

cp readme/readme.png "$APPDIR/swap-resizer.png"

cat > "$APPDIR/AppRun" <<'EOF'
#!/bin/sh
HERE="$(dirname "$(readlink -f "$0")")"
export LD_LIBRARY_PATH="$HERE/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec "$HERE/usr/bin/SwapResizer" "$@"
EOF
chmod +x "$APPDIR/AppRun"

echo "==> appimagetool"
CACHEDIR="${XDG_CACHE_HOME:-$HOME/.cache}/swap-resizer-build"
mkdir -p "$CACHEDIR"
TOOL="$CACHEDIR/appimagetool-x86_64.AppImage"
if [ ! -f "$TOOL" ]; then
    curl -fSL -o "$TOOL" \
        "https://github.com/AppImage/AppImageKit/releases/download/continuous/appimagetool-x86_64.AppImage"
fi
chmod +x "$TOOL"

echo "==> AppImage"
# --appimage-extract-and-run: en CI no hay FUSE
ARCH=x86_64 "$TOOL" --appimage-extract-and-run \
    "$APPDIR" "OUT/SwapResizer-x86_64.AppImage"

echo "OK: OUT/SwapResizer-x86_64.AppImage"

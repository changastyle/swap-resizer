#!/usr/bin/env bash
# ============================================================================
#  run.sh — lanza Swap Resizer sin preparación manual.
#  - Crea .venv e instala requirements.txt si hace falta.
#  - En X11, si falta libxcb-cursor0 (Qt >= 6.5 la exige), la descarga y la
#    extrae en ~/.local sin sudo.
# ============================================================================
set -euo pipefail
cd "$(dirname "$0")"

# --- venv + dependencias python ---
if [ ! -x .venv/bin/python ]; then
    echo "Creando .venv..."
    python3 -m venv .venv
fi
.venv/bin/pip install -q -r requirements.txt

# --- libxcb-cursor0 (solo si la sesión es X11 y el sistema no la tiene) ---
if [ "${XDG_SESSION_TYPE:-}" = "x11" ] && ! ldconfig -p 2>/dev/null | grep -q "libxcb-cursor\.so"; then
    LIBROOT="$HOME/.local/lib/swap-resizer"
    LIBDIR="$LIBROOT/usr/lib/x86_64-linux-gnu"
    if [ ! -f "$LIBDIR/libxcb-cursor.so.0" ]; then
        if command -v apt-get >/dev/null && command -v dpkg-deb >/dev/null; then
            echo "libxcb-cursor0 no instalada: descargándola a ~/.local (sin sudo)..."
            mkdir -p "$LIBROOT"
            TMP="$(mktemp -d)"
            (cd "$TMP" && apt-get download libxcb-cursor0 >/dev/null 2>&1 \
                && dpkg-deb -x libxcb-cursor0_*.deb "$LIBROOT")
            rm -rf "$TMP"
        else
            echo "AVISO: falta libxcb-cursor0; instálala con tu gestor de" \
                 "paquetes (xcb-util-cursor en Arch/Fedora)." >&2
        fi
    fi
    if [ -f "$LIBDIR/libxcb-cursor.so.0" ]; then
        export LD_LIBRARY_PATH="$LIBDIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    fi
fi

exec .venv/bin/python swap_resizer.py "$@"

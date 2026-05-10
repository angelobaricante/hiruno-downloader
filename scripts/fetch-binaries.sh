#!/usr/bin/env bash
# Downloads yt-dlp_macos and a static ffmpeg into HirunoDownloader/Resources/
# Idempotent: re-running only re-downloads if the file is missing or older than MAX_AGE_DAYS.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
RESOURCES_DIR="$PROJECT_ROOT/HirunoDownloader/Resources"
MAX_AGE_DAYS="${MAX_AGE_DAYS:-7}"

mkdir -p "$RESOURCES_DIR"

needs_refresh() {
    local file="$1"
    [[ ! -f "$file" ]] && return 0
    local mtime
    mtime=$(stat -f %m "$file")
    local now
    now=$(date +%s)
    local age=$(( (now - mtime) / 86400 ))
    [[ "$age" -ge "$MAX_AGE_DAYS" ]]
}

# --- yt-dlp_macos -----------------------------------------------------------
YTDLP="$RESOURCES_DIR/yt-dlp_macos"
if needs_refresh "$YTDLP"; then
    echo "Downloading yt-dlp_macos…"
    curl -fL --progress-bar \
        -o "$YTDLP" \
        "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos"
    chmod +x "$YTDLP"
else
    echo "yt-dlp_macos is fresh ($(date -r "$(stat -f %m "$YTDLP")")) — skipping."
fi

# --- ffmpeg -----------------------------------------------------------------
FFMPEG="$RESOURCES_DIR/ffmpeg"
if needs_refresh "$FFMPEG"; then
    echo "Downloading ffmpeg…"
    TMP_DIR="$(mktemp -d)"
    trap 'rm -rf "$TMP_DIR"' EXIT
    ZIP="$TMP_DIR/ffmpeg.zip"
    curl -fL --progress-bar \
        -o "$ZIP" \
        "https://evermeet.cx/ffmpeg/getrelease/zip"
    unzip -q -o "$ZIP" -d "$TMP_DIR"
    if [[ ! -f "$TMP_DIR/ffmpeg" ]]; then
        echo "ffmpeg binary not found in archive" >&2
        exit 1
    fi
    mv "$TMP_DIR/ffmpeg" "$FFMPEG"
    chmod +x "$FFMPEG"
else
    echo "ffmpeg is fresh ($(date -r "$(stat -f %m "$FFMPEG")")) — skipping."
fi

echo
echo "Resources ready:"
ls -lh "$YTDLP" "$FFMPEG"

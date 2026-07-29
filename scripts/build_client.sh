#!/bin/sh
# Build the Flutter web app for Cloudflare Pages deployment.
# Reads dart-defines from .env (API_BASE_URL, SUPABASE_URL, ...).
#
# Output lands in build/web/ which Cloudflare Pages serves from root (/).
# Locally: sh scripts/build_client.sh
# CI:      called by the GitHub Actions deploy workflow.
set -e

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO_DIR=$(dirname "$SCRIPT_DIR")

# Turn .env into --dart-define flags
DEFINES=""
if [ -f "$REPO_DIR/.env" ]; then
    while IFS= read -r line; do
        case "$line" in
            ''|\#*) continue ;;
        esac
        DEFINES="$DEFINES --dart-define=$line"
    done < "$REPO_DIR/.env"
fi

echo "==> flutter build web"
cd "$REPO_DIR"
# Cloudflare Pages serves from root (/), so no --base-href override needed
# (Flutter defaults to base-href="/").
# shellcheck disable=SC2086
flutter build web --release --tree-shake-icons $DEFINES

echo "==> Build ready at build/web/"
echo "    Cloudflare Pages CI will publish this directory automatically."
echo "    To preview locally: cd build/web && python3 -m http.server 8080"

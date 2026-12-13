#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

mise_version=2026.12.6
mise_sha256=073b574ef96a105ce36b0a7cfd714f5f2030b4da6639a5189e08cf95d32377a8
mise_dir="$PWD/build/mise-bootstrap"
site_path="$PWD/build/cloudflare-site-path"

case "${1:-}" in
  build)
    mkdir -p "$mise_dir"
    archive="$mise_dir/mise.tar.gz"
    curl --fail --silent --show-error --location --retry 3 --max-time 120 \
      --proto '=https' \
      "https://github.com/jdx/mise/releases/download/v$mise_version/mise-v$mise_version-linux-x64.tar.gz" \
      --output "$archive"
    printf '%s  %s\n' "$mise_sha256" "$archive" | sha256sum --check --status
    tar -xzf "$archive" -C "$mise_dir" --strip-components=2 mise/bin/mise

    "$mise_dir/mise" trust ./mise.toml
    MISE_LOCKED_SCOPES=project "$mise_dir/mise" install --locked node flutter d2 resvg
    "$mise_dir/mise" exec -- npm ci
    "$mise_dir/mise" exec -- dart pub get --enforce-lockfile
    "$mise_dir/mise" exec -- node scripts/build-site.mjs > "$site_path"
    ;;
  deploy)
    IFS= read -r site_dir < "$site_path"
    if [[ "$(dirname "$site_dir")" != "$PWD/build" || "$(basename "$site_dir")" != blog-* || ! -f "$site_dir/index.html" ]]; then
      echo "Expected a staged site in $PWD/build." >&2
      exit 1
    fi
    "$mise_dir/mise" exec -- ./node_modules/.bin/cf deploy "$site_dir" --no-provision --dry-run
    "$mise_dir/mise" exec -- ./node_modules/.bin/cf deploy "$site_dir" --no-provision
    ;;
  *)
    echo "Usage: bash scripts/cloudflare-build.sh {build|deploy}" >&2
    exit 2
    ;;
esac

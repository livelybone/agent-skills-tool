#!/usr/bin/env bash
# export.sh <fileKey> <nodes-or-manifest.json> <output_dir> [tinify_skill_dir]
# The optional fourth argument opts only this export into external compression.
set -euo pipefail
umask 077

if [[ $# -lt 3 || $# -gt 4 ]]; then
  echo "usage: $0 <fileKey> <nodes-or-manifest.json> <output_dir> [tinify_skill_dir]" >&2
  exit 2
fi

FILE_KEY="$1"
INPUT_JSON="$2"
OUTPUT_DIR="$3"
TINIFY_SKILL_DIR="${4:-}"
MANIFEST="$(cd "$(dirname "$0")" && pwd)/manifest.py"
OUTPUT_SUFFIX='@2x'

if [[ ! -f "$INPUT_JSON" || -L "$INPUT_JSON" || -z "$OUTPUT_DIR" ]]; then
  echo '{"error":"a regular input file and output directory are required"}' >&2
  exit 2
fi
[[ "$INPUT_JSON" = /* ]] || INPUT_JSON="$PWD/$INPUT_JSON"

# Resolve the token without sourcing project data or revealing it in command arguments.
FIGMA_TOKEN="${FIGMA_TOKEN:-}"
if [[ -z "$FIGMA_TOKEN" ]]; then
  PROJECT_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || echo "$PWD")
  if [[ -f "$PROJECT_ROOT/.env" ]]; then
    FIGMA_TOKEN=$(grep -m 1 '^FIGMA_TOKEN=' "$PROJECT_ROOT/.env" | cut -d= -f2- | tr -d '"' || true)
  fi
fi
if [[ -z "$FIGMA_TOKEN" && -f "$HOME/.config/figma/token" ]]; then
  FIGMA_TOKEN=$(tr -d '[:space:]' < "$HOME/.config/figma/token")
fi
if [[ -z "$FIGMA_TOKEN" || "$FIGMA_TOKEN" == *$'\n'* || "$FIGMA_TOKEN" == *$'\r'* ]]; then
  echo '{"error":"FIGMA_TOKEN missing or malformed"}' >&2
  exit 1
fi

# Keep downloads on the output filesystem for atomic moves. Never glob the user's assets.
mkdir -p -- "$OUTPUT_DIR"
WORK=$(mktemp -d "$OUTPUT_DIR/.figma-export.XXXXXXXX")
trap 'rm -rf -- "$WORK"' EXIT
IDS=$(python3 -I -B "$MANIFEST" prepare "$WORK" "$INPUT_JSON" "$FILE_KEY")
API_URL="https://api.figma.com/v1/images/$FILE_KEY?ids=$IDS&format=png&scale=2"
HTTP_CODE=$(printf 'X-Figma-Token: %s\n' "$FIGMA_TOKEN" |
  curl -q -gs --max-time 60 -o "$WORK/api.json" -w '%{http_code}' -H @- -- "$API_URL") || HTTP_CODE=000
unset FIGMA_TOKEN
if [[ "$HTTP_CODE" != "200" ]]; then
  printf '{"error":"Figma API failed (HTTP %s)"}\n' "$HTTP_CODE" >&2
  exit 1
fi
python3 -I -B "$MANIFEST" downloads "$WORK" > "$WORK/downloads"
FAILED_NAMES=""
CONVERTED=0
COMPRESSED=0

has_png_header() {
  [[ -s "$1" && "$(head -c 8 "$1" | xxd -p)" == "89504e470d0a1a0a" ]]
}

convert_svg() {
  local image="$1" source="${1%.png}.tmp.svg"
  mv "$image" "$source"
  if command -v qlmanage >/dev/null && qlmanage -t -s 512 -o "$WORK" "$source" >/dev/null 2>&1 &&
    has_png_header "$source.png"; then
    mv "$source.png" "$image"
  elif command -v rsvg-convert >/dev/null && rsvg-convert "$source" -o "$image" 2>/dev/null &&
    has_png_header "$image"; then
    return 0
  else
    mv "$source" "${image%.png}.svg"
    return 1
  fi
}

validate_download() {
  local image="$1" name="$2"
  if [[ ! -s "$image" ]]; then
    FAILED_NAMES+=" $name(empty_file)"
  elif has_png_header "$image"; then
    return 0
  elif head -c 200 "$image" | grep -Eq '<svg|<\?xml'; then
    if convert_svg "$image"; then
      CONVERTED=$((CONVERTED + 1))
      return 0
    fi
    FAILED_NAMES+=" $name(svg_convert)"
  else
    FAILED_NAMES+=" $name(unknown_format)"
  fi
  return 1
}

compress_download() {
  local image="$1" candidate="$1.compressed.png"
  [[ -n "$TINIFY_SKILL_DIR" && -f "$TINIFY_SKILL_DIR/scripts/compress.py" ]] || return 0
  if python3 -I -B "$TINIFY_SKILL_DIR/scripts/compress.py" "$image" "$candidate" >/dev/null 2>&1 &&
    has_png_header "$candidate"; then
    mv "$candidate" "$image"
    COMPRESSED=$((COMPRESSED + 1))
  else
    # Keep the original and avoid retrying an unavailable remote service for every item.
    TINIFY_SKILL_DIR=""
  fi
}

# Only the selected IDs can enter this list, including when the response has extra keys.
declare -a DL_NAMES=() DL_PIDS=()
while IFS=$'\t' read -r name url; do
  if [[ "$url" == "__NULL__" ]]; then
    FAILED_NAMES+=" $name(no_render_url)"
    continue
  fi
  curl -q -gsL --fail --max-time 60 --proto '=https' --proto-redir '=https' \
    -o "$WORK/$name$OUTPUT_SUFFIX.png" -- "$url" &
  DL_NAMES+=("$name")
  DL_PIDS+=($!)
done < "$WORK/downloads"

for i in "${!DL_PIDS[@]}"; do
  name="${DL_NAMES[$i]}"
  image="$WORK/$name$OUTPUT_SUFFIX.png"
  if ! wait "${DL_PIDS[$i]}"; then
    FAILED_NAMES+=" $name(download)"
  elif validate_download "$image" "$name"; then
    compress_download "$image"
  fi
done

python3 -I -B "$MANIFEST" finish "$WORK" "$INPUT_JSON" "$OUTPUT_DIR" "$FAILED_NAMES" \
  "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$CONVERTED" "$COMPRESSED"

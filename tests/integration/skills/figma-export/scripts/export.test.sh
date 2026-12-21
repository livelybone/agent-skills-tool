#!/usr/bin/env bash
# Offline regression. All network and compression operations are local stand-ins.
set -euo pipefail
root="$(cd "$(dirname "$0")/../../../../.." && pwd)"
script="$root/skills/figma-export/scripts/export.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"
mkdir -p bin images compressor/scripts home
export PATH="$work/bin:$PATH" HOME="$work/home"
export FIGMA_TOKEN="synthetic-$(basename "$work")" TINIFY_API_KEY="fixture"
unset GIT_DIR GIT_WORK_TREE

cat > bin/curl <<'SH'
#!/usr/bin/env bash
set -eu
destination=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -o) shift; destination="$1" ;;
    https://*) url="$1" ;;
    -H) shift; if [ "$1" = '@-' ]; then cat >/dev/null; fi ;;
  esac
  shift
done
case "$url" in
  https://api.figma.com/*)
    cat response.json > "$destination"
    printf '200'
    ;;
  https://fixture.invalid/selected)
    printf '\211PNG\r\n\032\nfixture' > "$destination"
    ;;
  https://fixture.invalid/invalid)
    printf 'not a PNG' > "$destination"
    ;;
  *) exit 22 ;;
esac
SH
chmod +x bin/curl

cat > compressor/scripts/compress.py <<'PY'
import sys
from pathlib import Path
src = Path(sys.argv[1])
with Path("upload.log").open("a") as log:
    print(src.name, file=log)
Path(sys.argv[2]).write_bytes(src.read_bytes())
print("compression progress")
PY

printf '\211PNG\r\n\032\nprivate' > images/unrelated@2x.png
cp images/unrelated@2x.png original.png
cat > nodes.json <<'JSON'
{"source":{"fileKey":"design"},"nodes":[
  {"id":"1:1","export":{"selected":true,"fileName":"selected"}},
  {"id":"1:2","export":{"selected":false,"fileName":"unrelated"}}
]}
JSON
printf '%s\n' '{"images":{"1:1":"https://fixture.invalid/selected"}}' > response.json

# Export alone never opts the files into compression, even with a key available.
bash "$script" design nodes.json images > result.json
test ! -e upload.log
bash "$script" design nodes.json images "$work/compressor" > result.json
test "$(cat upload.log)" = 'selected@2x.png'
cmp original.png images/unrelated@2x.png
python3 -I -B - <<'PY'
import json
from pathlib import Path
result = json.loads(Path('result.json').read_text())
assert result['total'] == result['saved'] == result['compressed'] == 1
assert [f['file'] for f in result['files']] == ['selected@2x.png']
a, b = json.loads(Path('nodes.json').read_text())['nodes']
assert a['export']['status'] == 'exported' and 'status' not in b['export']
PY

# A missing node must not reuse or upload a file left over from the previous run.
printf '%s\n' '{"images":{"1:2":"https://fixture.invalid/selected"}}' > response.json
cp images/selected@2x.png before.png
bash "$script" design nodes.json images "$work/compressor" > result.json
cmp before.png images/selected@2x.png
test "$(cat upload.log)" = 'selected@2x.png'
python3 -I -B - <<'PY'
import json
from pathlib import Path
result = json.loads(Path('result.json').read_text())
assert not result['files'] and not result['saved'] and 'selected' in result['failed']
assert json.loads(Path('nodes.json').read_text())['nodes'][0]['export']['status'] == 'failed'
PY

# Legacy input must reject bad output and duplicate targets, preserving unrelated images.
printf '%s\n' '[{"id":"1:1","name":"selected"}]' > legacy.json
printf '%s\n' '{"images":{"1:1":"https://fixture.invalid/invalid"}}' > response.json
bash "$script" design legacy.json images > result.json
cmp before.png images/selected@2x.png
python3 -I -B - <<'PY'
import json
from pathlib import Path
result = json.loads(Path("result.json").read_text())
assert result["input"]["mode"] == "legacy_manifest"
assert not result["files"] and "unknown_format" in result["failed"]
PY
printf '%s\n' '[{"id":"1:1","name":"dup"},{"id":"1:2","name":"dup"}]' > legacy.json
if bash "$script" design legacy.json images > result.json 2> error.json; then
  echo 'duplicate targets accepted' >&2
  exit 1
fi
printf 'PASS: scoped export, optional compression, stale results, invalid PNG, duplicate names\n'

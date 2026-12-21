#!/usr/bin/env bash
# Release web build with cache-busted file names. Deploy the output in build/web.
set -euo pipefail
cd "$(dirname "$0")/.."

# Use the Flutter version pinned in .fvmrc when FVM is installed.
FLUTTER=(flutter)
if [[ -f .fvmrc ]] && command -v fvm >/dev/null; then FLUTTER=(fvm flutter); fi

# Start clean so no file from an earlier build (or its .gz copy) is deployed.
rm -rf build/web

"${FLUTTER[@]}" build web --release --no-web-resources-cdn \
  --dart-define-from-file=dart_defines.json "$@"

python3 - <<'PY'
import gzip, hashlib, json, pathlib, re

web = pathlib.Path("build/web")
index, boot = web / "index.html", web / "flutter_bootstrap.js"

# Changes whenever any startup file changes, so phones never reuse a stale copy.
digest = hashlib.sha256()
for name in ("main.dart.js", "flutter_bootstrap.js", "superapp.js"):
    digest.update((web / name).read_bytes())
v = digest.hexdigest()[:10]

# CanvasKit only changes with the Flutter engine: give it a per-engine folder.
engine = json.loads((web / "version.json").read_text()).get("engine_revision", "")
js = boot.read_text()
match = re.search(r'"engineRevision":"([0-9a-f]+)"', js)
ck = "canvaskit-" + (match.group(1) if match else engine or v)[:10]
(web / "canvaskit").rename(web / ck)

def replace(text, old, new):
    if old not in text:
        raise SystemExit(f"build_web: expected {old!r} in the build output")
    return text.replace(old, new)

js = replace(js, '"mainJsPath":"main.dart.js"', f'"mainJsPath":"main.dart.js?v={v}"')
js = replace(js, '"canvaskit/"', f'"{ck}/"')
boot.write_text(js)

html = index.read_text()
html = replace(html, 'href="main.dart.js"', f'href="main.dart.js?v={v}"')
html = replace(html, 'src="flutter_bootstrap.js"', f'src="flutter_bootstrap.js?v={v}"')
html, count = re.subn(r'src="superapp\.js(\?v=[^"]*)?"', f'src="superapp.js?v={v}"', html)
if not count:
    raise SystemExit("build_web: superapp.js tag not found")
index.write_text(html)

# Pre-compressed copies for nginx "gzip_static on".
for f in web.rglob("*"):
    if f.is_file() and f.suffix in {".js", ".wasm", ".json", ".ttf", ".otf", ".html"}:
        f.with_name(f.name + ".gz").write_bytes(gzip.compress(f.read_bytes(), 9))

print(f"build_web: version {v}, engine folder {ck}")
PY

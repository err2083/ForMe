#!/bin/bash
# 사용법: Kubernetes/images/render.sh 02
# images/02/*.mmd 를 PNG 로 변환하고, 확인용 모아보기 이미지의 경로를 출력한다.
set -euo pipefail
VERSION=12.2.0   # 장마다 그림 모양이 달라지지 않게 고정
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
DIR="$(cd "$(dirname "$0")" && pwd)/${1:?장 번호를 두 자리로 입력 (예: 02)}"
CACHE="$HOME/.cache/mermaid-cli-$VERSION"
MMDC="$CACHE/node_modules/.bin/mmdc"
ls "$DIR"/*.mmd >/dev/null

if [ ! -x "$MMDC" ]; then
  mkdir -p "$CACHE"
  PUPPETEER_SKIP_DOWNLOAD=1 npm i --prefix "$CACHE" --no-audit --no-fund --silent "@mermaid-js/mermaid-cli@$VERSION"
fi
TMP="$(mktemp -d)"
# 여러 세션이 동시에 실행하면 차례를 기다린다 (최대 90초)
LOCK="${TMPDIR:-/tmp}/kubernetes-render.lock"
for _ in $(seq 90); do mkdir "$LOCK" 2>/dev/null && { trap 'rmdir "$LOCK" 2>/dev/null' EXIT; break; }; sleep 1; done
printf '{"executablePath":"%s"}' "$CHROME" > "$TMP/pp.json"

export MMDC TMP
printf '%s\0' "$DIR"/*.mmd | xargs -0 -P 4 -I{} sh -c '"$MMDC" -q -p "$TMP/pp.json" -b white -s 2 -i "$1" -o "${1%.mmd}.png"' _ {}

{
  echo '<meta charset="utf-8"><body style="margin:8px;display:grid;grid-template-columns:repeat(4,1fr);gap:8px;background:#fff">'
  for f in "$DIR"/*.png; do
    echo "<div style='border:1px solid #ccc'>$(basename "$f")<br><img src='file://$f' style='max-width:100%;max-height:540px'></div>"
  done
} > "$TMP/sheet.html"
"$CHROME" --headless --user-data-dir="$TMP/profile" --screenshot="$TMP/sheet.png" --window-size=1600,1750 "file://$TMP/sheet.html" >/dev/null 2>&1 &
PID=$!
for _ in $(seq 40); do [ -s "$TMP/sheet.png" ] && break; sleep 0.5; done
sleep 0.5; kill "$PID" 2>/dev/null || true
[ -s "$TMP/sheet.png" ] || { echo "모아보기 생성 실패 (PNG 는 생성됨)" >&2; exit 1; }
echo "모아보기: $TMP/sheet.png"

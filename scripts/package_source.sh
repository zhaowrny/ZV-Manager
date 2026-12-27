#!/usr/bin/env bash
# 一键打包 ZV Manager 源码供打包者构建。
# 用法: ./scripts/package_source.sh [标签] [输出目录]
# 例:   ./scripts/package_source.sh fix_filepicker /workspace
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJ_DIR="$(basename "$ROOT")"
TAG="${1:-}"
OUT_DIR="${2:-$(dirname "$ROOT")}"

VERSION="$(sed -n 's/^version:[[:space:]]*//p' "$ROOT/pubspec.yaml" | head -1 | tr -d '\r')"
if [[ -z "$VERSION" ]]; then
  echo "ERROR: 无法从 pubspec.yaml 读取 version" >&2
  exit 1
fi
NAME="${VERSION%%+*}"
SUFFIX="${TAG:+_$TAG}"
OUT="$OUT_DIR/${PROJ_DIR}_v${NAME}${SUFFIX}.zip"

mkdir -p "$OUT_DIR"
rm -f "$OUT"

EXCLUDES=(
  "${PROJ_DIR}/.dart_tool/*"
  "${PROJ_DIR}/.git/*"
  "${PROJ_DIR}/build/*"
  "${PROJ_DIR}/.idea/*"
  "${PROJ_DIR}/*.iml"
  "${PROJ_DIR}/.flutter-plugins-dependencies"
  "${PROJ_DIR}/.packages"
  "${PROJ_DIR}/.pub-cache/*"
)

(cd "$(dirname "$ROOT")" && zip -rq "$OUT" "$PROJ_DIR" -x "${EXCLUDES[@]}")

# 校验（先缓存列表，避免 pipefail 下 grep -q 早退触发 SIGPIPE 误判）
LIST="$(unzip -l "$OUT")"
if printf '%s\n' "$LIST" | grep -qE '\.dart_tool/|\.git/|/build/|\.idea/'; then
  echo "ERROR: 包内混入缓存目录" >&2
  exit 1
fi
for f in pubspec.yaml README.md lib/main.dart docs/CHANGELOG.md docs/ROADMAP.md docs/BUILD_GUIDE.md scripts/package_source.sh; do
  if ! printf '%s\n' "$LIST" | grep -q " ${PROJ_DIR}/${f}$"; then
    echo "ERROR: 缺少关键文件 $f" >&2
    exit 1
  fi
done
OLD_API="$(unzip -p "$OUT" "${PROJ_DIR}/lib/*" 2>/dev/null | grep -c 'FilePicker\.pickFile' || true)"
if [[ "$OLD_API" != "0" ]]; then
  echo "ERROR: 包内残留已废弃的 FilePicker.pickFile 调用 (${OLD_API} 处)" >&2
  exit 1
fi

echo "OK: $OUT"
unzip -l "$OUT" | tail -1
echo "--- 最近变更 ---"
grep -m1 '^[|] 20' "$ROOT/docs/CHANGELOG.md" || true

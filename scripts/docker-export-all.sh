#!/usr/bin/env bash
set -euo pipefail

# ============================
# Docker Export-All Backup
# - Exports all CONTAINERS via `docker export` into separate .tar files
# - Exports all IMAGES via `docker save` into separate .tar files
# - Organizes output under backup_docker_TIMESTAMP/{containers,images}
# - Optional gzip compression with -z
# ============================

usage() {
  cat <<EOF
Usage: $(basename "$0") [-z] [-o OUTPUT_DIR]

Options:
  -z              Compress each .tar to .tar.gz using gzip (uses pigz if available)
  -o OUTPUT_DIR   Custom base output directory (default: ./backup_docker_YYYYmmdd_HHMMSS)

Examples:
  $(basename "$0")
  $(basename "$0") -z
  $(basename "$0") -z -o /path/to/backups
EOF
}

COMPRESS=0
CUSTOM_OUTDIR=""
while getopts ":zo:h" opt; do
  case $opt in
    z) COMPRESS=1 ;;
    o) CUSTOM_OUTDIR="$OPTARG" ;;
    h|\?) usage; exit 0 ;;
  esac
done

if ! command -v docker >/dev/null 2>&1; then
  echo "❌ Docker غير مثبت أو غير متاح في PATH." >&2
  exit 1
fi

if ! docker info >/dev/null 2>&1; then
  echo "ℹ️  لا يمكن الوصول إلى daemon. جرّب إعادة التشغيل أو التنفيذ مع sudo:" >&2
  echo "    sudo $0 $*" >&2
  exit 1
fi

timestamp() { date +"%Y%m%d_%H%M%S"; }

sanitize() {
  local s="${1//\//_}"
  s="${s//:/_}"
  s="${s//@/_}"
  s="${s// /_}"
  s="$(echo -n "$s" | tr -cd '[:alnum:]_.-')"
  echo "$s" | sed -E 's/_+/_/g' | sed -E 's/^_+|_+$//g'
}

TS="$(timestamp)"
BASE_DIR="${CUSTOM_OUTDIR:-./backup_docker_${TS}}"
CONTAINERS_DIR="${BASE_DIR}/containers"
IMAGES_DIR="${BASE_DIR}/images"
META_DIR="${BASE_DIR}/meta"

mkdir -p "$CONTAINERS_DIR" "$IMAGES_DIR" "$META_DIR"

echo "📋 حفظ معلومات تعريفية…"
docker version > "${META_DIR}/docker_version.txt" 2>&1 || true
docker info > "${META_DIR}/docker_info.txt" 2>&1 || true
docker images --digests --no-trunc > "${META_DIR}/images_list.txt" 2>&1 || true
docker ps -a --no-trunc > "${META_DIR}/containers_list.txt" 2>&1 || true

compress_file() {
  local f="$1"
  if [ $COMPRESS -eq 1 ]; then
    if command -v pigz >/dev/null 2>&1; then
      pigz -f "$f"
    else
      gzip -f "$f"
    fi
  fi
}

echo "📦 تصدير الحاويات إلى: $CONTAINERS_DIR"
CONTAINER_IDS="$(docker ps -aq || true)"
if [ -z "$CONTAINER_IDS" ]; then
  echo "  (لا توجد حاويات)"
else
  while IFS= read -r cid; do
    [ -z "$cid" ] && continue
    cname="$(docker inspect --format='{{.Name}}' "$cid" 2>/dev/null || echo "$cid")"
    cname="${cname#/}"
    [ -z "$cname" ] && cname="$cid"
    safe_name="$(sanitize "$cname")"
    short_id="$(echo "$cid" | cut -c1-12)"
    out="${CONTAINERS_DIR}/${safe_name}_${short_id}.tar"
    echo "  ▸ Exporting container ${cname} (${short_id}) → $(basename "$out")"
    docker export "$cid" -o "$out"
    compress_file "$out"
  done <<< "$CONTAINER_IDS"
fi

echo "🖼️  تصدير الصور إلى: $IMAGES_DIR"
mapfile -t IMAGES < <(docker images --no-trunc --format '{{.Repository}}:{{.Tag}} {{.ID}}' || true)

if [ "${#IMAGES[@]}" -eq 0 ]; then
  echo "  (لا توجد صور)"
else
  for line in "${IMAGES[@]}"; do
    ref="$(echo "$line" | awk '{print $1}')"
    iid="$(echo "$line" | awk '{print $2}')"

    if [[ "$ref" == "<none>:<none>" || "$ref" == "<none>" ]]; then
      ref="$iid"
      fname="image_${iid:7:12}"
    else
      fname="$(sanitize "$ref")"
    fi

    out="${IMAGES_DIR}/${fname}.tar"
    echo "  ▸ Saving image ${ref} → $(basename "$out")"
    docker save "$ref" -o "$out" || {
      echo "    ⚠️  فشل الحفظ بالصورة المرجعية؛ محاولة باستخدام المعرف ${iid}…"
      docker save "$iid" -o "$out"
    }
    compress_file "$out"
  done
fi

echo ""
echo "✅ تم الحفظ!"
echo "📂 المجلد: $BASE_DIR"
if [ $COMPRESS -eq 1 ]; then
  echo "🗜️  تم الضغط: نعم (gzip)"
else
  echo "🗜️  تم الضغط: لا"
fi

NUM_C=$(find "$CONTAINERS_DIR" -type f \( -name '*.tar' -o -name '*.tar.gz' \) | wc -l | tr -d ' ')
NUM_I=$(find "$IMAGES_DIR" -type f \( -name '*.tar' -o -name '*.tar.gz' \) | wc -l | tr -d ' ')
echo "📦 عدد ملفات الحاويات: $NUM_C"
echo "🖼️  عدد ملفات الصور: $NUM_I"

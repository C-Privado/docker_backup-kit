#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<EOF
Usage: $(basename "$0") -r <repo_url or owner/name> -s <backup_dir_or_file> [--release] [--tag TAG] [--title TITLE]

Examples:
  $(basename "$0") -r https://github.com/user/docker-backups.git -s /path/to/backup_docker_20251109_120000
  $(basename "$0") -r user/docker-backups -s ./backup_2025-11-09.tgz --release --tag v2025.11.09 --title "Backup 2025-11-09"
EOF
}

REPO=""
SRC=""
USE_RELEASE=0
TAG=""
TITLE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -r) REPO="$2"; shift 2 ;;
    -s) SRC="$2"; shift 2 ;;
    --release) USE_RELEASE=1; shift ;;
    --tag) TAG="$2"; shift 2 ;;
    --title) TITLE="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown arg: $1"; usage; exit 1 ;;
  esac
done

if [[ -z "$REPO" || -z "$SRC" ]]; then
  usage; exit 1
fi

if [[ $USE_RELEASE -eq 1 ]]; then
  if ! command -v gh >/dev/null 2>&1; then
    echo "❌ gh CLI مطلوب لاستخدام الإصدارات (Releases)."; exit 1
  fi
  TAG="${TAG:-v$(date +%Y.%m.%d_%H%M%S)}"
  TITLE="${TITLE:-Docker Backup $(date +%Y-%m-%d %H:%M:%S)}"

  echo "🚀 رفع كـ Release: $REPO  (tag: $TAG)"
  TMPDIR="$(mktemp -d)"; trap 'rm -rf "$TMPDIR"' EXIT
  gh repo clone "$REPO" "$TMPDIR/repo" >/dev/null
  cd "$TMPDIR/repo"

  if [[ -d "$SRC" ]]; then
    echo "🔎 Source is a directory; creating tarball…"
    ARCH="backup_$(date +%Y-%m-%d_%H%M%S).tgz"
    tar -czf "$ARCH" -C "$(dirname "$SRC")" "$(basename "$SRC")"
    gh release create "$TAG" "$ARCH" --title "$TITLE" --notes "Automated backup upload"
  else
    gh release create "$TAG" "$SRC" --title "$TITLE" --notes "Automated backup upload"
  fi
  echo "✅ تم إنشاء الإصدار ورفع الأصول."
else
  echo "📦 رفع عبر Git + LFS إلى: $REPO"
  if [[ "$REPO" == http* || "$REPO" == git@* ]]; then
    git clone "$REPO" repo
  else
    if ! command -v gh >/dev/null 2>&1; then
      echo "❌ gh CLI required for owner/name syntax. Install gh or provide full repo URL."
      exit 1
    fi
    gh repo clone "$REPO" repo
  fi
  cd repo

  if command -v git-lfs >/dev/null 2>&1 || git lfs version >/dev/null 2>&1; then
    git lfs install
    git lfs track "*.tar" "*.tar.gz" "*.tgz" "*.gpg"
    git add .gitattributes || true
  else
    echo "⚠️ Git LFS غير مثبت؛ قد تفشل الملفات الكبيرة (>100MB). يُنصح بالتثبيت ثم إعادة التشغيل."
  fi

  if [[ -d "$SRC" ]]; then
    rsync -av --progress "$SRC"/ ./
  else
    mkdir -p uploads
    cp -v "$SRC" uploads/
  fi

  git add .
  git commit -m "Add Docker backup $(date +%Y-%m-%d_%H:%M:%S)" || echo "ℹ️ لا تغييرات جديدة."
  git push origin HEAD:main || git push -u origin HEAD:main
  echo "✅ تم الرفع إلى الفرع main."
fi

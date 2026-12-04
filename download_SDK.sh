#!/usr/bin/env bash
# 从上游拉取干净的 SDK 源码，删除 .git 后打包为 SDK.tar.gz。
#
# 产物结构：
#   kernel/linux-5.7.1
#   rootfs/buildroot-2024.02.11
#   uboot/u-boot-2025.01
#
# 仅打包上游 tag 对应的原始源码；board_selection、boards、images
# 等工程配置不属于上游源码，不包含在包内。
#
# 用法：
#   ./download_SDK.sh                 # 生成 SDK.tar.gz；已存在则拒绝覆盖
#   FORCE=1 ./download_SDK.sh         # 允许覆盖已有 SDK.tar.gz
#   KEEP_STAGE=1 ./download_SDK.sh    # 保留 _output_/sdk_download 供检查
#   DRY_RUN=1 ./download_SDK.sh       # 只打印计划，不下载
#
# 可用环境变量覆盖仓库地址与标签：
#   UBOOT_REPO / UBOOT_TAG
#   KERNEL_REPO / KERNEL_TAG
#   BUILDROOT_REPO / BUILDROOT_TAG
#   OUT / WORK_DIR / RETRIES / FORCE / KEEP_STAGE / DRY_RUN

set -euo pipefail

UBOOT_TAG="${UBOOT_TAG:-v2025.01}"
KERNEL_TAG="${KERNEL_TAG:-v5.7.1}"
BUILDROOT_TAG="${BUILDROOT_TAG:-2024.02.11}"

UBOOT_REPO="${UBOOT_REPO:-https://github.com/u-boot/u-boot.git}"
KERNEL_REPO="${KERNEL_REPO:-https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git}"
BUILDROOT_REPO="${BUILDROOT_REPO:-https://github.com/buildroot/buildroot.git}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="${OUT:-$ROOT_DIR/SDK.tar.gz}"
STAGE="${WORK_DIR:-$ROOT_DIR/_output_/sdk_download}"
RETRIES="${RETRIES:-3}"
FORCE="${FORCE:-0}"
KEEP_STAGE="${KEEP_STAGE:-0}"
DRY_RUN="${DRY_RUN:-0}"

log() { printf '[download_SDK] %s\n' "$*"; }
die() { printf '[download_SDK] 错误：%s\n' "$*" >&2; exit 1; }

command -v git >/dev/null 2>&1 || die "未找到 git"
command -v tar >/dev/null 2>&1 || die "未找到 tar"

if [ "$DRY_RUN" = "1" ]; then
    log "DRY_RUN 计划："
    log "  $UBOOT_REPO ($UBOOT_TAG) -> $STAGE/uboot/u-boot-2025.01"
    log "  $KERNEL_REPO ($KERNEL_TAG) -> $STAGE/kernel/linux-5.7.1"
    log "  $BUILDROOT_REPO ($BUILDROOT_TAG) -> $STAGE/rootfs/buildroot-2024.02.11"
    log "  删除所有 .git 后打包 -> $OUT"
    exit 0
fi

if [ -e "$OUT" ] && [ "$FORCE" != "1" ]; then
    die "输出已存在：$OUT；确认覆盖请用 FORCE=1 ./download_SDK.sh"
fi

clone_at() {
    local repo="$1"
    local tag="$2"
    local dest="$3"
    local attempt

    rm -rf "$dest"
    mkdir -p "$(dirname "$dest")"

    for attempt in $(seq 1 "$RETRIES"); do
        log "拉取 $repo ($tag)，第 $attempt/$RETRIES 次"
        if git clone --depth 1 --single-branch --branch "$tag" "$repo" "$dest"; then
            return 0
        fi
        rm -rf "$dest"
        if [ "$attempt" -lt "$RETRIES" ]; then
            sleep 5
        fi
    done

    die "拉取失败：$repo ($tag)"
}

log "工作目录：$STAGE"
rm -rf "$STAGE/uboot" "$STAGE/kernel" "$STAGE/rootfs"
mkdir -p "$STAGE"

clone_at "$UBOOT_REPO" "$UBOOT_TAG" "$STAGE/uboot/u-boot-2025.01"
clone_at "$KERNEL_REPO" "$KERNEL_TAG" "$STAGE/kernel/linux-5.7.1"
clone_at "$BUILDROOT_REPO" "$BUILDROOT_TAG" "$STAGE/rootfs/buildroot-2024.02.11"

log "删除 .git"
find "$STAGE" -name .git -prune -exec rm -rf {} +

log "打包：$OUT"
rm -f "$OUT"
tar -czf "$OUT" -C "$STAGE" .

log "完成"
ls -lh "$OUT"
if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$OUT"
fi

if [ "$KEEP_STAGE" = "1" ]; then
    log "保留工作目录：$STAGE"
else
    rm -rf "$STAGE"
fi

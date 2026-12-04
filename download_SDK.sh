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
# 脚本会先测试各候选源的响应速度，按由快到慢的顺序尝试拉取。
#
# 用法：
#   ./download_SDK.sh                 # 测速、下载并生成 SDK.tar.gz
#   FORCE=1 ./download_SDK.sh         # 允许覆盖已有 SDK.tar.gz
#   PROBE_ONLY=1 ./download_SDK.sh    # 只测速并输出排序，不下载
#   KEEP_STAGE=1 ./download_SDK.sh    # 保留 _output_/sdk_download 供检查
#   DRY_RUN=1 ./download_SDK.sh       # 只打印计划，不测速不下载
#
# 可用环境变量：
#   UBOOT_REPO / KERNEL_REPO / BUILDROOT_REPO   # 强制使用单一源，跳过该仓库测速
#   UBOOT_TAG / KERNEL_TAG / BUILDROOT_TAG      # 覆盖版本标签
#   PROBE_TIMEOUT                               # 单个源测速超时秒数，默认 20
#   OUT / WORK_DIR / RETRIES / FORCE / KEEP_STAGE / DRY_RUN / PROBE_ONLY

set -euo pipefail

UBOOT_TAG="${UBOOT_TAG:-v2025.01}"
KERNEL_TAG="${KERNEL_TAG:-v5.7.1}"
BUILDROOT_TAG="${BUILDROOT_TAG:-2024.02.11}"

UBOOT_MIRRORS=(
    "https://github.com/u-boot/u-boot.git"
    "https://source.denx.de/u-boot/u-boot.git"
)
KERNEL_MIRRORS=(
    "https://mirrors.tuna.tsinghua.edu.cn/git/linux-stable.git"
    "https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git"
    "https://github.com/gregkh/linux.git"
    "https://kernel.googlesource.com/pub/scm/linux/kernel/git/stable/linux"
)
BUILDROOT_MIRRORS=(
    "https://gitee.com/mirrors/buildroot.git"
    "https://github.com/buildroot/buildroot.git"
    "https://gitlab.com/buildroot.org/buildroot.git"
)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="${OUT:-$ROOT_DIR/SDK.tar.gz}"
STAGE="${WORK_DIR:-$ROOT_DIR/_output_/sdk_download}"
RETRIES="${RETRIES:-3}"
PROBE_TIMEOUT="${PROBE_TIMEOUT:-20}"
FORCE="${FORCE:-0}"
KEEP_STAGE="${KEEP_STAGE:-0}"
DRY_RUN="${DRY_RUN:-0}"
PROBE_ONLY="${PROBE_ONLY:-0}"

log() { printf '[download_SDK] %s\n' "$*" >&2; }
die() { printf '[download_SDK] 错误：%s\n' "$*" >&2; exit 1; }

command -v git >/dev/null 2>&1 || die "未找到 git"
command -v tar >/dev/null 2>&1 || die "未找到 tar"
command -v timeout >/dev/null 2>&1 || die "未找到 timeout"

if [ -n "${UBOOT_REPO:-}" ]; then
    UBOOT_MIRRORS=("$UBOOT_REPO")
fi
if [ -n "${KERNEL_REPO:-}" ]; then
    KERNEL_MIRRORS=("$KERNEL_REPO")
fi
if [ -n "${BUILDROOT_REPO:-}" ]; then
    BUILDROOT_MIRRORS=("$BUILDROOT_REPO")
fi

if [ "$DRY_RUN" = "1" ]; then
    log "DRY_RUN 计划："
    log "  U-Boot    $UBOOT_TAG      候选：${UBOOT_MIRRORS[*]}"
    log "  kernel    $KERNEL_TAG     候选：${KERNEL_MIRRORS[*]}"
    log "  Buildroot $BUILDROOT_TAG 候选：${BUILDROOT_MIRRORS[*]}"
    log "  输出：$OUT"
    exit 0
fi

if [ "$PROBE_ONLY" != "1" ] && [ -e "$OUT" ] && [ "$FORCE" != "1" ]; then
    die "输出已存在：$OUT；确认覆盖请用 FORCE=1 ./download_SDK.sh"
fi

rank_mirrors() {
    local label="$1"
    local tag="$2"
    shift 2
    local url start end ms
    local -a ranked=()

    for url in "$@"; do
        log "测速 $label：$url"
        start=$(date +%s%N)
        if GIT_TERMINAL_PROMPT=0 timeout "$PROBE_TIMEOUT" \
            git ls-remote --exit-code --tags "$url" "refs/tags/$tag" >/dev/null 2>&1; then
            end=$(date +%s%N)
            ms=$(( (end - start) / 1000000 ))
            log "  ${ms} ms，可用"
            ranked+=("${ms}|${url}")
        else
            log "  不可用（超时或缺少 $tag）"
        fi
    done

    if [ "${#ranked[@]}" -gt 0 ]; then
        printf '%s\n' "${ranked[@]}" | sort -t'|' -n -k1,1 | cut -d'|' -f2-
    fi
}

clone_from_mirrors() {
    local label="$1"
    local tag="$2"
    local dest="$3"
    shift 3
    local repo attempt

    for repo in "$@"; do
        rm -rf "$dest"
        mkdir -p "$(dirname "$dest")"
        for attempt in $(seq 1 "$RETRIES"); do
            log "拉取 $label：$repo ($tag)，第 $attempt/$RETRIES 次"
            if GIT_TERMINAL_PROMPT=0 git clone --depth 1 --single-branch --branch "$tag" "$repo" "$dest"; then
                return 0
            fi
            rm -rf "$dest"
            if [ "$attempt" -lt "$RETRIES" ]; then
                sleep 5
            fi
        done
        log "源失败，切换下一个：$repo"
    done

    die "拉取失败：$label ($tag)"
}

log "测速并排序候选源"
mapfile -t UBOOT_SORTED < <(rank_mirrors "U-Boot" "$UBOOT_TAG" "${UBOOT_MIRRORS[@]}")
if [ "${#UBOOT_SORTED[@]}" -eq 0 ]; then
    log "U-Boot 测速无可用源，按候选顺序尝试"
    UBOOT_SORTED=("${UBOOT_MIRRORS[@]}")
fi

mapfile -t KERNEL_SORTED < <(rank_mirrors "kernel" "$KERNEL_TAG" "${KERNEL_MIRRORS[@]}")
if [ "${#KERNEL_SORTED[@]}" -eq 0 ]; then
    log "kernel 测速无可用源，按候选顺序尝试"
    KERNEL_SORTED=("${KERNEL_MIRRORS[@]}")
fi

mapfile -t BUILDROOT_SORTED < <(rank_mirrors "Buildroot" "$BUILDROOT_TAG" "${BUILDROOT_MIRRORS[@]}")
if [ "${#BUILDROOT_SORTED[@]}" -eq 0 ]; then
    log "Buildroot 测速无可用源，按候选顺序尝试"
    BUILDROOT_SORTED=("${BUILDROOT_MIRRORS[@]}")
fi

log "U-Boot 选用：${UBOOT_SORTED[0]}"
log "kernel 选用：${KERNEL_SORTED[0]}"
log "Buildroot 选用：${BUILDROOT_SORTED[0]}"

if [ "$PROBE_ONLY" = "1" ]; then
    log "测速完成（PROBE_ONLY），未下载"
    exit 0
fi

log "工作目录：$STAGE"
rm -rf "$STAGE/uboot" "$STAGE/kernel" "$STAGE/rootfs"
mkdir -p "$STAGE"

clone_from_mirrors "U-Boot" "$UBOOT_TAG" "$STAGE/uboot/u-boot-2025.01" "${UBOOT_SORTED[@]}"
clone_from_mirrors "kernel" "$KERNEL_TAG" "$STAGE/kernel/linux-5.7.1" "${KERNEL_SORTED[@]}"
clone_from_mirrors "Buildroot" "$BUILDROOT_TAG" "$STAGE/rootfs/buildroot-2024.02.11" "${BUILDROOT_SORTED[@]}"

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

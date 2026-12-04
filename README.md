# F1C200s_SDK

F1C200s 项目的通用 SDK 集合，包含 U-Boot、Linux kernel、Buildroot rootfs 和交叉编译工具链。

## 组件版本

| 组件 | 版本 | 上游 |
|---|---|---|
| U-Boot | v2025.01 | <https://github.com/u-boot/u-boot> |
| Linux kernel | v5.7.1 | <https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git> |
| Buildroot | 2024.02.11 | <https://github.com/buildroot/buildroot> |
| toolchain | Linaro GCC 7.4.1 (2019.02) | `toolchain/gcc-linaro-7.4.1-2019.02-x86_64_arm-linux-gnueabi` |

## 目录结构

```text
F1C200s_SDK/
├── FW_project/         # 固件工程
├── SF_project/         # 软件工程
├── XFEL/               # SPI FLASH 烧录工具
├── toolchain/          # 交叉编译工具链
├── download_SDK.sh     # 拉取上游源码并生成 SDK.tar.gz
├── README.md
└── SDK.tar.gz          # 由 download_SDK.sh 生成
```

`SDK.tar.gz` 由脚本从上游 tag 拉取原始源码生成，不随仓库分发。

## 生成 SDK 源码包

依赖 `git` 和 `tar`。在仓库根目录执行：

```bash
./download_SDK.sh
```

生成包解压后的结构：

```text
./
├── kernel/linux-5.7.1
├── rootfs/buildroot-2024.02.11
└── uboot/u-boot-2025.01
```

脚本只打包上游原始源码；`board_selection`、`boards`、`images` 等工程配置不在包内。

常用选项：

```bash
FORCE=1 ./download_SDK.sh        # 覆盖已存在的 SDK.tar.gz
KEEP_STAGE=1 ./download_SDK.sh   # 保留 _output_/sdk_download
DRY_RUN=1 ./download_SDK.sh      # 只打印执行计划
```

默认版本可通过环境变量覆盖：

```bash
UBOOT_TAG=v2025.01 \
KERNEL_TAG=v5.7.1 \
BUILDROOT_TAG=2024.02.11 \
./download_SDK.sh
```

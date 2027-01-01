# 编译指南

本仓库是 [ZqinKing/wrt_release](https://github.com/ZqinKing/wrt_release) 的定制分支：按设备配置自动拉取 OpenWrt / ImmortalWrt / LiBwrt 源码、应用自定义补丁与软件包配置，并输出固件到 `firmware/` 目录，同时通过 GitHub Actions 自动发布 Release。

## 定制概览（相对上游）

### 预装插件精简与新增

- 已移除：`passwall`（含相关内核/协议依赖）、`luci-app-diskman`、`luci-app-samba4`、`luci-app-emmc-health`、`luci-app-ttyd`、`luci-app-quickfile`，对应配置均设为 `=n`，不会被打包进固件。
- 已新增：`natmapt` + `luci-app-natmapt`（全锥 NAT / NAT-1 下的 TCP/UDP 端口映射，支持自动防火墙规则、BT 客户端端口同步与 A/AAAA/TXT/SRV/HTTPS 记录更新），源码同步自 `muink/openwrt-natmapt` 与 `muink/luci-app-natmapt`。
- 此外 `compile_base.config` 还统一禁用了 `luci-app-adguardhome`、`luci-app-autoreboot`、`luci-app-easytier`、`luci-app-lucky`、`luci-app-mosdns`、`luci-app-netwiz`、`luci-app-oaf`、`luci-app-pbr`、`luci-app-smartdns`、`luci-app-upnp`、`luci-app-vlmcsd`、`luci-app-wol` 等第三方 LuCI 应用。
- 预装策略：**只保留系统插件、硬件加速相关组件、`natmapt` 与 Vantage 主题**。三个常用型号的实际预装 LuCI 应用如下：

| 型号 | 预装 LuCI 应用（含系统基础项） |
| --- | --- |
| `cmcc_rax3000m_immwrt` | `luci-app-firewall`、`luci-app-natmapt`、`luci-app-package-manager`、`luci-app-vantage` |
| `redmi_ax6_immwrt` | 上述 4 项 + `luci-app-fullconenat-sonic`、`luci-app-qca-ppe-qos`、`luci-app-usteer-plus` |
| `redmi_ax6_libwrt` | 上述 4 项 + `luci-app-sqm`、`luci-app-usteer-plus` |

### 无线默认配置：GG_H2 同 SSID + 802.11k/v/r 快速漫游

- 2.4G 与 5G 默认使用**相同 SSID `GG_H2`**，统一 `psk2+ccmp` 加密与密码 `1111111111`，LAN 地址 `192.168.1.1`。5G 使用 149 / HE80、发射功率 23，2.4G 使用 1 / HE20、发射功率 18：近距离优先连高速 5G，远离路由器自动回落到覆盖更广的 2.4G。
- 已完整开启 802.11k（`ieee80211k=1`）、802.11v（`bss_transition=1`、`wnm_sleep_mode=1`、`time_advertisement=2`）和 802.11r 快速漫游（`ieee80211r=1`、`mobility_domain=4f57`、`ft_over_ds=1`、`ft_psk_generate_local=1`），跨频段切换可压到几十毫秒级。6G 频段因使用 `sae` 加密，默认独立为 `GG_H2_6G` 且保持禁用。
- **无密码/漫游失效修复**：ImmortalWrt master 与 LiBwrt 上游 `mac80211.uc` 默认生成 `encryption=none` 的开放网络，且无线配置生成晚于 `uci-defaults`。现已增加 `/usr/libexec/992_set-wifi-uci.sh` 与 `/etc/hotplug.d/ieee80211/20-wifi-defaults` 兜底：每次 `wifi config` 生成开放网络或默认 SSID（如 `OpenWrt`、`OWRT`、`ImmortalWrt-*`、旧机型名）后，自动套用 `GG_H2` / `1111111111` 与 802.11k/v/r；用户已自定义 SSID/密码的配置不会被覆盖。
- **生效条件**：建议刷机时选择「不保留配置 / 恢复出厂」。若保留配置升级且当前已设自定义无线，需手动把 2.4G/5G SSID 统一为 `GG_H2`、密码设为 `1111111111` 并开启上述 k/v/r 选项，或删除 `/etc/config/wireless` 重启网络重新生成。

### 硬件加速路线差异

| 型号 | 上游源码 / 内核 | 加速实现 | 特点 |
| --- | --- | --- | --- |
| `redmi_ax6_immwrt` | VIKINGYFY/immortalwrt `owrt` / 6.18 | 有线 PPE（`qca-ppe-qos` + `fullconenat-sonic`）+ 无线 NSS Wi-Fi（`kmod-nss-wifi-drv`） | 无线与有线均硬件卸载，性能上限更高；CMA 与 NSS/PPE 预留使其内存占用较高 |
| `redmi_ax6_libwrt` | LiBwrt/LibWrt `25.12-nss` / 6.12 | 经典 NSS 全栈（ECM/DP/SSDK/SQM）+ 原生 ath11k Wi-Fi | 无独立 NSS Wi-Fi 驱动，内存占用明显更低，PPPoE/VLAN 等协议支持更成熟 |
| `cmcc_rax3000m_immwrt` | immortalwrt/immortalwrt `master` / 6.18 | 通用内核转发 + USB/eMMC 存储工具 | 面向 RAX3000M 的存储与扩展能力 |

### 构建稳定性加固

- `wrt_core/ci/setup_ci_environment.sh` 为上游环境初始化脚本注入 curl 重试（5 次、间隔 2 秒），避免 `raw.githubusercontent.com` 偶发 503 中断整场构建。
- `wrt_core/modules/passwall_fixes.sh` 在所有设备均未启用 PassWall 时跳过 PassWall 源码补丁，避免第三方上游改动导致无关构建失败；若将来重新启用 PassWall，仍会强制应用补丁。
- 已与上游 `ZqinKing/wrt_release` 最新 `d06a0d16` 同步（PassWall 国际化补丁、NetWiz 补丁上下文），并在此基础上保留上述定制。
- 每次构建会同步打包全部 `kmod*.ipk` / `kmod*.apk` 为 `kmods_<型号>_<内核>_<日期>.tar.gz`，与固件及 manifest 一起发布在同一 Release 页面，Release 说明中列出归档文件名。

## 1. 环境准备

推荐使用 Ubuntu LTS 或其他主流 Linux 发行版。OpenWrt 编译对磁盘空间、内存和文件系统大小写敏感性有要求，建议预留充足磁盘空间并在原生 Linux 文件系统中编译。

## 2. 安装编译依赖

```bash
sudo apt -y update
sudo apt -y full-upgrade
sudo apt install -y dos2unix libfuse-dev
sudo bash -c 'bash <(curl -sL https://build-scripts.immortalwrt.org/init_build_environment.sh)'
```

容器构建还需要已安装并可正常运行的 Docker。

## 3. 获取源码

```bash
git clone https://github.com/ZqinKing/wrt_release.git
cd wrt_release
```

## 4. 编译用法

### 交互式选择

直接运行脚本会列出当前 `wrt_core/compilecfg/*.ini` 与 `wrt_core/deconfig/*.config` 同时存在的设备配置，并提示选择构建模式：

```bash
./build.sh
```

### 直接指定设备

```bash
./build.sh <设备配置名> [debug|container|container_debug|config_preview]
```

构建模式说明：

| 模式 | 命令示例 | 说明 |
| --- | --- | --- |
| 默认 | `./build.sh x64_immwrt` | 拉取源码、应用配置、下载依赖并完整编译固件。 |
| `debug` | `./build.sh x64_immwrt debug` | 执行到 `make defconfig` 后停止，用于检查配置，不产出固件。 |
| `container` | `./build.sh x64_immwrt container` | 使用 Docker 容器执行完整构建，减少本机环境差异。 |
| `container_debug` | `./build.sh x64_immwrt container_debug` | 在 Docker 容器中执行 debug 流程并进入交互 shell。 |
| `config_preview` | `./build.sh x64_immwrt config_preview` | 只预览配置片段组合，不拉取源码、不写构建目录。 |

可通过环境变量临时追加或移除配置片段：

```bash
ADD_CONFIG_FRAGMENTS=docker_deps ./build.sh gemtek_w1701k_immwrt config_preview
REMOVE_CONFIG_FRAGMENTS=proxy ./build.sh x64_immwrt config_preview
```

GitHub Actions 的手动构建也提供 `add_fragments` 与 `remove_fragments` 输入项，语义与上述环境变量一致。

编译完成后，脚本会从 `<BUILD_DIR>/bin/targets/` 收集固件文件到仓库根目录的 `firmware/`。每次完整构建前会清理旧的目标固件文件，`firmware/Packages.manifest` 会被移除。

## 5. 支持设备

设备配置名来自 `wrt_core/compilecfg/` 和 `wrt_core/deconfig/` 中同名文件。当前支持：

| 厂商 / 平台 | 设备 | 配置名 |
| --- | --- | --- |
| 京东云 | 雅典娜(02)、亚瑟(01)、太乙(07)、AX5(JDC版) | `jdcloud_ipq60xx_immwrt` |
| 京东云 | 雅典娜(02)、亚瑟(01)、太乙(07)、AX5(JDC版) - LiBwrt | `jdcloud_ipq60xx_libwrt` |
| 京东云 | 百里 / AX6000 | `jdcloud_ax6000_immwrt` |
| 阿里云 | AP8220 | `aliyun_ap8220_immwrt` |
| 阿里云 | AP8220 - LiBwrt | `aliyun_ap8220_libwrt` |
| Linksys | MX4200v1、MX4200v2、MX4300、HomeWRK（PPE+NSS） | `linksys_mx4x00_immwrt` |
| Linksys | MX4200v1、MX4200v2、MX4300、HomeWRK - LiBwrt | `linksys_mx4x00_libwrt` |
| Link | NN6000v2 | `link_nn6000v2_immwrt` |
| 奇虎 | 360v6 | `qihoo_360v6_immwrt` |
| 红米 | AX5 | `redmi_ax5_immwrt` |
| 红米 | AX6 | `redmi_ax6_immwrt` |
| 红米 | AX6 - LiBwrt | `redmi_ax6_libwrt` |
| CMCC（中国移动） | RAX3000M | `cmcc_rax3000m_immwrt` |
| Cudy | TR3000 | `cudy_tr3000_immwrt` |
| 斐讯 | N1 | `n1_immwrt` |
| 兆能 | M2 | `zn_m2_immwrt` |
| 兆能 | M2 - LiBwrt | `zn_m2_libwrt` |
| Gemtek | W1701K | `gemtek_w1701k_immwrt` |
| SuperGateway | S20M | `supergateway_s20m_immwrt` |
| Nokia | XG-040G-MD UBI | `nokia_040g_immwrt` |
| Philips / SY | LY1800、Y6010 - LiBwrt | `philips_ly1800_libwrt` |
| ZTE | ZXHN F7015TV3（电信版）- ZWRT | `zte_zx27913x_zwrt` |
| x86 | X64 | `x64_immwrt` |

示例：

```bash
./build.sh jdcloud_ipq60xx_immwrt
./build.sh aliyun_ap8220_libwrt
./build.sh redmi_ax6_libwrt container
```

## 6. 配置来源

每个设备由两类文件共同定义：

- `wrt_core/compilecfg/<设备配置名>.ini`：定义源码仓库、分支、构建目录、默认配置片段、可选提交哈希和容器 SDK 镜像。
- `wrt_core/deconfig/<设备配置名>.config`：定义 OpenWrt 目标平台、设备和软件包配置。

不同设备会使用不同上游源码，例如 `VIKINGYFY/immortalwrt`、`immortalwrt/immortalwrt`、`LiBwrt/openwrt-6.x`、`padavanonly/immortalwrt-mt798x` 或本仓库维护的特定分支。`BUILD_TARGET_SDK` 未配置时，容器构建默认使用 `immortalwrt/sdk:openwrt-25.12`。

构建时会按顺序组合配置：

1. `wrt_core/deconfig/common/compile_base.config`（始终生效，不可作为 fragment 名传入或移除）
2. 设备专用 `.config`（可按需用 `=n` 覆盖 `compile_base.config` 中的单项配置）
3. `wrt_core/deconfig/common/<name>.config` 中的有效配置片段

默认片段由 `compilecfg/*.ini` 的 `CONFIG_FRAGMENTS` 指定：

- 所有设备默认包含 `proxy`。
- IPQ60xx / IPQ807x 设备默认额外包含 `nss`（LiBwrt 纯 NSS）或 `nssppe`（VIKINGYFY ImmortalWrt 有线 PPE + 无线 NSS）。
- 具备 USB 接口的设备默认包含 `usb`（包含 USB 驱动、工具、外置文件系统及挂载包；`luci-app-diskman`、`luci-app-samba4` 已禁用）。
- 具备 eMMC 存储的设备默认包含 `emmc`（包含 eMMC 相关工具；`luci-app-emmc-health`、`luci-app-quickfile`、`luci-app-diskman`、`luci-app-samba4` 已禁用；外置文件系统挂载包仅显式维护在 `usb.config`）。
- 只有已显式选择 Dockerman 或明确适合运行 Docker 的设备默认包含 `docker_deps`，用于预置手动安装 Docker 所需的运行依赖，避免 NAND 空间紧张或无 USB 设备被默认加入 Docker 依赖。

`ADD_CONFIG_FRAGMENTS` 会在默认片段后追加，`REMOVE_CONFIG_FRAGMENTS` 会从最终片段中移除对应配置片段。移除只表示“不追加这个 fragment”，不会反向修改设备 `.config` 或 `compile_base.config` 中已经写明的配置。

## 7. 三方插件

三方插件主要通过 feeds 机制加入，其中 small-package 源自：

```text
https://github.com/kenzok8/small-package.git
```

AdGuardHome LuCI、TCPing 与 natmapt（`muink/openwrt-natmapt`、`muink/luci-app-natmapt`）直接从各自指定仓库同步，不再先取 small-package 再覆盖。AdGuardHome 保留浅克隆 Git 元数据，供 LuCI 生成版本；CUPS 依赖修正在最终 feeds 索引更新前完成。被禁用的第三方插件源码仍可能随 `custom_feed` 同步，但不参与编译打包。

相关增删和同步逻辑位于 `wrt_core/update.sh` 编排的 `wrt_core/modules/` 静态阶段。配置片段只选择 Kconfig，不负责 clone 仓库、修改 feeds 或安装 feeds。

## 8. 项目结构说明

- `build.sh`：主编译入口，负责设备选择、模式选择、配置组合、容器构建和固件收集。
- `firmware/`：完整构建后的固件输出目录，由脚本自动创建和刷新。
- `wrt_core/build_container.sh`：容器内构建入口。
- `wrt_core/update.sh`：源码更新、feeds 调整、软件包同步和补丁应用主流程。
- `wrt_core/ci/`：GitHub Actions 环境初始化与预克隆入口。
- `wrt_core/compilecfg/`：设备构建元信息 `.ini`。
- `wrt_core/deconfig/`：设备配置；`common/` 统一保存共享基础配置（`compile_base.config`）及可组合配置片段（`usb`、`emmc`、`nss`、`nssppe`、`docker_deps`、`proxy`）。
- `wrt_core/modules/`：按源码同步、目标平台、feed 包、LuCI、服务和 Netfilter 分类的函数模块；`lib/` 提供共享辅助函数。`update.sh` 保持显式阶段顺序，配置钩子分别在 `make defconfig` 前后执行。
- `wrt_core/patches/`：应用到上游源码的补丁文件。
- `wrt_core/files/`：运行时文件，分为 `uci-defaults/`、`hotplug.d/`、`init.d/`、`sbin/`、`pbr/` 和 `misc/`。
- `wrt_core/assets/`：保留离线可用性的 Lucky 二进制归档。

`x64_immwrt` 使用 `imm-x64/`，`zn_m2_libwrt` 使用 `libwrt/`。已有旧构建目录不会自动迁移或删除；启用新目录后会重新准备源码。

## 9. OAF（应用过滤）功能使用说明

当前固件默认禁用 OAF（应用过滤）功能（`CONFIG_PACKAGE_luci-app-oaf=n`），目的是规避 OAF 驱动可能对网络栈产生的影响。需要使用 OAF 的用户，请确认能够接受启用后的潜在影响。

新版本更新后，首次启用 OAF 需要进入命令行模式（SSH 或串口）执行：

```sh
cd /etc/init.d/
./appfilter start
uci set fwx.record.enable=1
uci commit fwx
./appfilter start
```

命令执行完成后，OAF 即完成首次初始化并启动。

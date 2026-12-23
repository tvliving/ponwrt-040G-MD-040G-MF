# ponwrt-040G-MD-040G-MF

Nokia XG-040G-MD（AN7581 四核）/ XG-040G-MF（AN7583 双核）固件构建配方仓库。

基于 [pbs05/ponwrt](https://github.com/pbs05/ponwrt)（基于 ImmortalWrt master / 内核 6.18，加 Airoha AN758x PON 支持），本仓库只存"定制配方"，源码本体每次编译时从上游最新版现拉。

**包体系与 Web 界面**：上游 pbs05/ponwrt 默认用 APK（`USE_APK=y`），本配方在 `config/seed.config` 显式关闭，改用 **IPK/opkg**（`opkg` 在 `!USE_APK` 时自动 DEFAULT=y）；预集成 **LuCI + Argon 默认主题**（唯一主题，mac/Aurora/material 等已移除，默认主题写死在 `files/etc/config/luci`）。`scripts/prepare.sh` 有硬校验防止 defconfig 回退到 APK 或带入旧主题。

## 固件引用台账（SOURCES）

### 上游源码

| 引用 | 地址 | 版本策略 |
|---|---|---|
| 主源码 | https://github.com/pbs05/ponwrt | 每次编译拉 main 最新（`--depth 1`） |
| PON 驱动 | https://github.com/pbs05/openwrt-pon-drivers | 由 ponwrt feeds 依赖自动拉取 |

### 固件自带第三方软件

| 软件 | 来源 | 版本策略 | 供应链加固 |
|---|---|---|---|
| luci-app-accesscontrol | https://github.com/afala2020/luci-app-accesscontrol | 跟最新 | — |
| luci-app-ontoneshot | https://github.com/Wenjw28/luci-app-ontoneshot | 跟最新 | — |
| luci-app-airoha-npu | https://github.com/rchen14b/luci-app-airoha-npu | 跟最新 | — |
| 其余 luci-app 插件 | OpenWrt/ponwrt 官方 feeds | 跟上游最新 | — |

### 编译期 bug 修复（对 feeds 源码行级替换）

- luci.upnp counter 正则兼容 miniupnpd 2.3.11+（修复 LuCI 活动端口映射恒空白，openwrt/luci#9214）
- upnp.js description XSS 转义（CVE-2026-61875 首次渲染路径补漏）

### 内核补丁

| 补丁 | 来源 | 作用 |
|---|---|---|
| `patches/airoha-6.18/931-net-airoha-fix-wan-ipv6-pppoe-flow-offload.patch` | anjinghk/ponwrt-040g-md-build（作者 wuziwei/Ziwei Wu，MD 实测） | **修 AN7581/AN7583 WAN IPv6 PPPoE 卸载 4 个上游 bug**：路由 IPv6 误落 L2 子流→PPPoE ID 写坏→黑洞、NPU 计数器卡死、WAN MTU 少 16B 静默丢包 |
| `patches/generic/971-mtd-spinand-skyhigh-premature-ready.patch` | 同上 | SkyHigh SPI NAND 读页 premature-ready 二次确认，防伪位翻转（MD/MF 闪存正是 SkyHigh） |
| `ppe_bind_rate` debugfs 接口（上游 928 号补丁） | pbs05/ponwrt 自带 | 默认 l2b/l3=30，固件开机写为 2 |
| `patches/airoha-6.18/960-ppe-bind-rate-2.patch` | lzuodongtimes/PonWrt-Offload-Tuned | PPE 绑定阈值 30→2（改内核默认值，配合开机 debugfs 写入） |
| `patches/airoha-6.18/961-foe-dram-32k.patch` | 同上 | PPE FOE DRAM 表 16K→32K |
| `patches/airoha-6.18/962-bridge-egress-fdb-v2.patch` | 同上 | 下行 WAN→LAN 桥接卸载：桥主设备按目的 MAC 查 FDB 还原真实 GDM 出端口（依赖 964） |
| `patches/airoha-6.18/963-foe-dram-64k-7583.patch` | 同上 | AN7583 FOE DRAM 表拉到 64K（7583 合计 80K，7581 保持 40K） |
| `patches/airoha-6.18/964-bridge-rcu-fdb.patch` | 同上 | 桥层新增 `br_fdb_find_port_rcu()`，纯 RCU 查询免 RTNL（962 依赖） |
| NPU 硬件加速（`airoha,an7583-npu` + 10MB 固件） | 上游设备树自带 | — |

### 本仓库定制清单

| 文件/段 | 作用 |
|---|---|
| `scripts/prepare.sh` | 唯一定制入口：机型（仅 MD/MF）、内核补丁挂载、UPnP 修复、插件选配、网络调优、SHA256 校验 |
| `patches/` | 内核补丁 931 / 971 + 卸载调优 960/961/962v2/963/964（见上表） |
| `config/seed.config` | 基础 .config 种子 |
| `config/REVISION` | 发版批次号（R 号，每次发版 +1） |
| `config/overlay/sbin/*` | cpufreq_real / cpuinfo / ppeinfo / tempinfo 状态查询工具 |
| `config/overlay/{etc,usr}/` | 移植自 an7581-Mos 的机型配置（RPS/温控/网络调优 init.d/sysctl.d/hotplug.d、状态 ACL 与菜单） |
| `extra/files/npu-zh.po` | NPU 页面中文翻译 |
| `package/` | 移植自 [zxl8888888888/an7581-Mos](https://github.com/zxl8888888888/an7581-Mos) 的私有库：OAF 7.0.3 + 独立特征库、en75xx-voip/Asterisk 语音栈、可选主题（仅入库，默认主题仍为 Argon） |
| `scripts/patch-supported-devices.py` | 补全 image `SUPPORTED_DEVICES`，恢复系统内保留配置升级 |
| `tests/` | 源仓库机型/OAF 回归测试 |

> 主题与定时任务仍跟随本仓库：默认 Argon（唯一主题）、每周二/四 02:00（北京时间）统一定时；`xg-140g-md` 机型配置已合入 `scripts/prepare.sh`，语音功能需显式 `ENABLE_VOICE=true` 才启用。

### 网络与性能调优（prepare.sh 生成，随固件出货）

- sysctl（92 号）：fq qdisc、netdev_budget 1024 / backlog 8192、somaxconn 4096、TCP FastOpen、conntrack 全套压缩（max 65536 / buckets 16384 / established 1800 / UDP 10-60 / TIME_WAIT 等 10）、min_free_kbytes 32768、ECN、MTU 探测
- CPU：performance 定频（91 号）
- RPS：按核数自适应掩码 + airoha_eth 硬中断绑核（20 号热插拔）
- PPE：开机写 bind_rate=2（96 号 + 开机 init.d `offload-tune` 双保险，后台重试 6 次）
- 硬件卸载调优（2026-11-30 移植自 lzuodongtimes/PonWrt-Offload-Tuned）：CMA 16MB 连续 DMA（`CONFIG_DMA_CMA=y` / `CMA_SIZE_MBYTES=16`，960-964 五补丁硬依赖）、FOE DRAM 表 7583=64K / 7581=32K、下行桥接硬件卸载、UDP 老化 180s（99-offload.conf）、`nf_conntrack` hashsize=16384
- NTP：阿里云 → 腾讯 → cn.pool → 中科大（出厂默认固化）

## 每次编译自动生成的内容（构建台账）

编译完成后自动产出 `MANIFEST.md` 并提交回本仓库、写入 Release 说明，包含：

- 上游 ponwrt 提交号与日期、内核版本
- 每个机型固件文件名与 SHA256
- 编译时间与 CI run 链接

历史台账直接看仓库里的 `MANIFEST.md` 提交记录，或各 Release 说明。

## 产物

| 机型 | target profile | 子目标 |
|---|---|---|
| XG-040G-MD | nokia_xg-040g-md-ubi | an7581 |
| XG-040G-MF | nokia_xg-040g-mf-ubi | an7583 |

命名规则：`arioha-<机型>-R<N>-B26-<月>-<日>.itb`

## 刷机注意

- MD / MF 固件不可跨刷（NAND 颗粒不同，有变砖风险）
- 刷前备份 bosa + ri 分区
- FIT (.itb) 格式固件 LuCI 网页刷机会报签名错误，属正常校验限制，用 `sysupgrade -F` 强刷即可

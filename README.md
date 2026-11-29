# ponwrt-040G-MD-040G-MF

Nokia XG-040G-MD（AN7581 四核）/ XG-040G-MF（AN7583 双核）固件构建配方仓库。

基于 [pbs05/ponwrt](https://github.com/pbs05/ponwrt)（OpenWrt + Airoha PON 主线驱动），本仓库只存"定制配方"，源码本体每次编译时从上游最新版现拉。

## 固件引用台账（SOURCES）

### 上游源码

| 引用 | 地址 | 版本策略 |
|---|---|---|
| 主源码 | https://github.com/pbs05/ponwrt | 每次编译拉 main 最新（`--depth 1`） |
| PON 驱动 | https://github.com/pbs05/openwrt-pon-drivers | 由 ponwrt feeds 依赖自动拉取 |

### 固件自带第三方软件

| 软件 | 来源 | 版本策略 | 供应链加固 |
|---|---|---|---|
| mihomo 内核 | https://github.com/MetaCubeX/mihomo/releases（v1.19.33 amd64） | 固定版本 | SHA256 校验：`ba408b317080ee265c46cb923a50018c1b82cbd708551cdd46a1e3e307396187` |
| ddnsto | https://fw.koolcenter.com/binary/ddnsto/openwrt/（3 个 ipk） | 跟上游最新 | 下载后 SHA256 校验再解包 |
| 其余 luci-app 插件 | OpenWrt/ponwrt 官方 feeds | 跟上游最新 | — |

### 内核补丁（来自上游，非本仓库私有）

- `ppe_bind_rate` debugfs 接口（上游 928 号补丁）：默认 l2b/l3=30，固件开机 uci-defaults 写为 4
- NPU 硬件加速（`airoha,an7583-npu` + 10MB 固件）：上游设备树自带

### 本仓库定制清单

| 文件/段 | 作用 |
|---|---|
| `scripts/prepare.sh` | 唯一定制入口：删多余机型、插件选配、网络调优、SHA256 校验、机型配置 |
| `config/seed.config` | 五机型基础 .config 种子 |
| `config/REVISION` | 发版批次号（R 号，每次发版 +1） |
| `config/overlay/sbin/*` | cpufreq_real / cpuinfo / ppeinfo / tempinfo 状态查询工具 |
| `extra/files/npu-zh.po` | NPU 页面中文翻译 |

### 网络与性能调优（prepare.sh 生成，随固件出货）

- sysctl（92 号）：fq qdisc、netdev_budget 1024 / backlog 8192、somaxconn 4096、TCP FastOpen、conntrack 全套压缩（max 65536 / buckets 16384 / established 1800 / UDP 10-60 / TIME_WAIT 等 10）、min_free_kbytes 32768、ECN、MTU 探测
- CPU：performance 定频（91 号）
- RPS：按核数自适应掩码 + airoha_eth 硬中断绑核（20 号热插拔）
- PPE：开机写 bind_rate=4（96 号，后台重试 6 次）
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

#!/usr/bin/env bash
# 云端构建准备：拉取源码 / 配置 feeds / 注入机型定制 / 内置内核 / 生成 .config
# 由 .github/workflows/build.yml 调用，运行在 GitHub-hosted runner 上。
set -euo pipefail

MODEL="${1:?缺少机型名}"
PROFILE="${2:?缺少 target profile}"
SUBTARGET="${3:-an7581}"

REPO="${GITHUB_WORKSPACE:?缺少 GITHUB_WORKSPACE}"
SRC="$REPO/ponwrt"
# 默认用正式版种子；测试构建可用 SEED_FILE 指向另一份 .config 种子
SEED="${SEED_FILE:-$REPO/config/seed.config}"

case "$SUBTARGET" in
  an7581|an7583|en7523) ;;
  *) echo "::error::不支持的 Airoha 子目标: ${SUBTARGET}"; exit 1 ;;
esac
# 机型合法性在克隆源码后按上游 TARGET_DEVICES 校验，
# 这样可以覆盖 pbs05/ponwrt 全部分支设备，也兼容本仓库新增的 140G 变体。

group(){ echo "::group::$*"; }
endg(){ echo "::endgroup::"; }

# ---------------------------------------------------------------
# 1) 主源码
# ---------------------------------------------------------------
group "克隆 pbs05/ponwrt"
git clone --depth 1 https://github.com/pbs05/ponwrt.git "$SRC"
cd "$SRC"

# 出厂默认 LAN IP 写进配置生成器（不使用 uci-defaults）：
#   config_generate 生成固件自带的 /etc/config/network 默认值，新装/重置后
#   LAN 直接就是 192.168.2.1；保留配置升级时 sysupgrade 回写用户的
#   /etc/config/network，config_generate 不参与生成——用户已改的 LAN IP
#   不会被覆盖回默认（修复「升级后网关被重置」）。
CG="$SRC/package/base-files/files/bin/config_generate"
[ -f "$CG" ] || { echo "::error::config_generate 不存在"; exit 1; }
sed -i 's|ipaddr:-"192.168.1.1"|ipaddr:-"192.168.2.1"|' "$CG"
grep -q 'ipaddr:-"192.168.2.1"' "$CG" || {
  echo "::error::config_generate 默认 LAN IP patch 失败"; exit 1; }
echo "config_generate 出厂 LAN IP → 192.168.2.1"

# 编译缓存：dl（源码包）与 ccache（目标文件）放在源码树之外，
# 由 GitHub Actions cache 在构建之间复用。软链给 make 用。
# git clone 出来的目录里没有 dl/.ccache，软链不会覆盖已有内容。
mkdir -p "$REPO/cache/dl" "$REPO/cache/ccache"
[ -e "$SRC/dl" ] || ln -s "$REPO/cache/dl" "$SRC/dl"
[ -e "$SRC/.ccache" ] || ln -s "$REPO/cache/ccache" "$SRC/.ccache"

# 注意：不要改内核 config-6.18 的 CONFIG_WLAN。
# OpenWrt 的无线栈走 package/kernel/mac80211（backports-7.2 独立源码树），
# cfg80211 / mac80211 / mt76 / rtw88 / ath9k 全部 out-of-tree 编译，
# 与 target 内核的 CONFIG_WLAN 无关；官方 ramips 等 target 同样是
# "# CONFIG_WLAN is not set" 却完整支持 USB 无线网卡。
# 强行打开 CONFIG_WLAN 会引入整棵 WLAN_VENDOR_* 新符号，syncconfig
# 在非交互环境下提问失败（ATH5K_PCI (NEW) → Error 1），构建直接中断。
if [ "${KERNEL_WLAN:-0}" = "1" ]; then
  echo "KERNEL_WLAN=1 已废弃：无线驱动由 backports 提供，无需改内核配置，跳过"
fi
endg

# ---------------------------------------------------------------
# 2) feeds
#    - 标准 feeds 全部沿用官方地址，云端直连即可
#    - ONU 插件用 naoki66/OpenWrt_ONU_CONFIG 取代 pbs05/openwrt-pon-userspace：
#      两者都提供 airoha-ponctl / airoha-pon-daemons / airoha-pon-debug，
#      同时启用会产生同名包冲突
#    - luci-app-cpufreq 由 immortalwrt/luci feed 提供
#    - luci-app-passwall 由 Openwrt-Passwall/passwall feed 提供，
#      依赖包（xray-core/tcping/geoview/chinadns-ng 等）来自 passwall_packages feed，
#      它与 immortalwrt/packages 存在同名包（tcping 等），必须后注册以覆盖
# ---------------------------------------------------------------
group "写入 feeds.conf"
cat > feeds.conf <<'FEEDS'
src-git packages https://github.com/immortalwrt/packages.git
src-git luci https://github.com/immortalwrt/luci.git
src-git routing https://github.com/openwrt/routing.git
src-git telephony https://github.com/openwrt/telephony.git
src-git video https://github.com/openwrt/video.git
src-git pon_drivers https://github.com/pbs05/openwrt-pon-drivers.git
src-git onu https://github.com/naoki66/OpenWrt_ONU_CONFIG.git;main
src-git qmodem https://github.com/FUjr/QModem.git;main
src-git passwall_packages https://github.com/Openwrt-Passwall/openwrt-passwall-packages.git
src-git passwall https://github.com/Openwrt-Passwall/openwrt-passwall.git
FEEDS
cat feeds.conf
./scripts/feeds update -a

# 说明：NAS 三件套（Samba4/minidlna/挂盘驱动）已全砍（2026-11-30）。
# 原先为 minidlna 拆 qt5/qt6/fwknop 与删 ffmpeg 140 补丁的 workaround 已移除：
# 不编译 ffmpeg/minidlna 后这些地雷不再触发，保持 feeds 原状。
./scripts/feeds install -a
endg

# ---------------------------------------------------------------
# 2.4a) 内核补丁：来自 anjinghk/ponwrt-040g-md-build（作者 wuziwei/Ziwei Wu，
#       已在其 MD 固件实测）。只修上游 bug，不改 NAT 行为：
#   931 AN7581/AN7583 WAN IPv6 PPPoE 硬件卸载修复——
#       ①路由 IPv6 误落 L2 子流 → PPPoE Session ID 写坏 + PSE_PORT 指向 NPU
#         →管线死锁/黑洞（掉到几十 KB/s）②提交 IPv6 子流未保留 PPPOE_ID
#       ③IPv6 条目读未验证 NPU 计数器卡死 NPU ④WAN MTU 未计 PPPoE+双 VLAN
#         开销 → 1500B 包 PPE 出口静默丢
#   971 SkyHigh SPI NAND premature-ready 修复——读页/连续读就绪后二次确认
#       状态寄存器，避免 MD/MF SkyHigh 闪存读到未就绪脏数据（伪位翻转）
# ---------------------------------------------------------------
group "内核补丁：AN758x 卸载调优 + 通用闪存修复"
PATCH_DIR="$REPO/patches"
AIROHA_PD="$SRC/target/linux/airoha/patches-6.18"
GENERIC_PD="$SRC/target/linux/generic/hack-6.18"
mkdir -p "$AIROHA_PD" "$GENERIC_PD"
# 971 是通用 SPI-NAND 修复，三种 subtarget 都需要。
cp -f "$PATCH_DIR/generic/971-mtd-spinand-skyhigh-premature-ready.patch" \
      "$GENERIC_PD/" || { echo "::error::971 补丁拷贝失败"; exit 1; }
# 931/960-964 针对 AN758x PPE/以太网卸载，en7523 没有对应驱动，跳过避免补丁上下文冲突。
if [ "$SUBTARGET" != "en7523" ]; then
  cp -f "$PATCH_DIR/airoha-6.18/931-net-airoha-fix-wan-ipv6-pppoe-flow-offload.patch" \
        "$AIROHA_PD/" || { echo "::error::931 补丁拷贝失败"; exit 1; }
  # 硬件卸载调优（移植自 lzuodongtimes/PonWrt-Offload-Tuned，基于 pbs05/ponwrt 6.18.60）：
  # 960 bind_rate 30→2 / 961 FOE DRAM 16K→32K / 962v2 桥出口 FDB 还原真实端口 /
  # 963 AN7583 DRAM→64K / 964 新增 br_fdb_find_port_rcu()（纯 RCU，数据面可用）。
  # 962v2 依赖 964 的桥层符号，五个必须同时在位，缺一即中断。
  #
  # 新上游（内核 6.18.67+）已内置等价且更优的实现：
  #   928-expose-PPE-bind-rate-threshold  (bind_rate 改为 debugfs 运行时可调)
  #   932-...-support-bridge-fdb-port-offload (dev_fill_forward_path 无锁解析桥端口)
  # 它们改的是同一段 airoha_ppe.c，旧补丁再打必然 hunk 冲突导致编译中断。
  # 检测到上游 932 即在位时，跳过整套旧 960-964，直接用上游原生实现。
  if ls "$AIROHA_PD"/932-*bridge-fdb-port-offload.patch >/dev/null 2>&1; then
    echo "上游已内置 928/932 桥端口卸载 + bind_rate 调优，跳过旧 960-964（避免 airoha_ppe.c 冲突）"
  else
    for p in 960-ppe-bind-rate-2.patch 961-foe-dram-32k.patch \
             962-bridge-egress-fdb-v2.patch 963-foe-dram-64k-7583.patch \
             964-bridge-rcu-fdb.patch; do
      cp -f "$PATCH_DIR/airoha-6.18/$p" "$AIROHA_PD/" || { echo "::error::$p 补丁拷贝失败"; exit 1; }
    done
    echo "已就位：931 / 971 / 960-964 卸载调优五件套"
  fi
else
  echo "en7523：跳过 AN758x 专用卸载补丁，仅保留 971 通用闪存修复"
fi
# XG-140G-MF 移植：jzhou404gmail/openwrt_XG-140G-MF 的 RX ring 死锁修复。
# 仅在该机型构建时放入 patch 目录，避免影响 MD/其他 AN758x 设备。
# 注意：927(grow ring4->128) 已由 pbs05 内核自带的 182-v7.4 补丁实现
# (ring4=128 且 fallback 16->32)，再注入会 hunk 冲突，故不再加入。
if [ "$MODEL" = "xg-140g-mf" ]; then
  for p in 925-net-airoha-handle-rx-no-cpu-dscp-irq.patch \
           926-net-airoha-recover-rx-ring-hw-stall.patch; do
    cp -f "$PATCH_DIR/airoha-6.18/$p" "$AIROHA_PD/" || { echo "::error::$p 补丁拷贝失败"; exit 1; }
  done
  echo "XG-140G-MF：已加入 925/926 RX ring 死锁修复（927 由内核 182 补丁覆盖）"
fi
# 新上游(6.18.67)内置 928/932 桥端口卸载 + bind_rate 调优，与源码 fork
# 自带的 998-*/999-* 深度 QoS/转发优化补丁改同一批 airoha_ppe.c/eth.c 代码，
# 逐个 hunk 冲突(998-10 Hunk#9、999-03 Hunk#1...)会反复中断 target/linux 编译。
# 这些是 pbs05 的激进性能优化(QoS 学习/intra-BSS/irq marker 等)，非启动与联网必需，
# 上游原生实现已足够。检测到 932 时一次性移除整批，避免逐个失败反复重跑。
if ls "$AIROHA_PD"/932-*bridge-fdb-port-offload.patch >/dev/null 2>&1; then
  removed=0
  for p in "$AIROHA_PD"/998-*.patch "$AIROHA_PD"/999-*.patch; do
    if [ -f "$p" ]; then rm -f "$p"; echo "移除与新上游冲突的 QoS 优化补丁: $(basename "$p")"; removed=$((removed+1)); fi
  done
  echo "共移除 $removed 个 998/999 系列补丁(保留上游原生 928/932 实现)"

  # ---------------------------------------------------------------------
  # 连带的必改项：删掉 998-10 后，必须同时把 mt76 退回官方上游版本。
  #
  # 998-10（998-10-net-airoha-add-direct-intra-bss-ppe-offload.patch）不只是
  # 内核侧优化，它还在 include/linux/soc/airoha/airoha_offload.h 里新增了
  # airoha_intra_meta 结构，以及 5 个 static inline 封装：
  #   airoha_ppe_intra_observe / _check_reason / _flush_sta / _flush_bss / _flush_wed
  # （这些 inline 内部调用 airoha_ppe_dev->ops.intra_check/intra_observe/intra_flush，
  #   回调指针也由同一补丁加进 struct airoha_ppe_dev）
  #
  # 而 mt76 在开启 CONFIG_PACKAGE_airoha-en7581-mt7916-npu-firmware 时会切到
  # pbs05/mt76 这个 fork（PKG_SOURCE_DATE=2026-12-19），它的 mt7915/npu.c
  # 正是调用这批 inline。补丁被删 → 头文件里没有声明 → 编译直接失败：
  #   mt7915/npu.c:135: error: implicit declaration of function
  #     'airoha_ppe_intra_flush_wed' [-Wimplicit-function-declaration]
  #   mt7915/npu.c:216: error: variable 'meta' has initializer but incomplete type
  #   mt7915/npu.c:1079: error: implicit declaration of function
  #     'airoha_ppe_intra_check_reason'
  #   ERROR: package/kernel/mt76 failed to build.
  #
  # 实测（run 50929157272）：失败的 5 个机型用的是 mt76-2026.12.19~5971819b
  # （pbs05 fork），成功的机型根本没用到这个 fork。二者必须一致。
  #
  # 因此这里把 mt76 强制退回 openwrt 官方源（2026-12-09），与"删除 998/999、
  # 保留上游原生 928/932"的决定保持一致：功能上 NPU 卸载仍由上游实现，
  # 只是不走 pbs05 那套 intra-BSS 私有加速。
  # ---------------------------------------------------------------------
  MT76MK="$SRC/package/kernel/mt76/Makefile"
  if [ -f "$MT76MK" ] && grep -q 'pbs05/mt76' "$MT76MK"; then
    python3 - "$MT76MK" <<'MT76PY'
import io, re, sys
p = sys.argv[1]
s = io.open(p, encoding='utf-8', errors='replace').read()
# 把 ifneq(...mt7916-npu-firmware...) 源选择头替换成恒假条件，
# 使 make 永远走 else 段（openwrt 官方源）。
# 不能写成 ifneq (FORCE_OFFICIAL_MT76,y)：make 里两个字面量不相等时
# ifneq 为真，反而会恒走 pbs05 fork 分支——run 50997584915 的 5 个机型
# 实测仍编译 mt76-2026.12.19~5971819b 并失败在同一个 npu.c。
old = re.search(r'^ifneq \(\$\(CONFIG_PACKAGE_airoha-en7581-mt7916-npu-firmware\),\)\n', s, re.M)
if not old:
    print('!! 未找到 npu-firmware 条件，跳过'); sys.exit(0)
s = s[:old.start()] + 'ifeq ($(FORCE_OFFICIAL_MT76),1)\n' + s[old.end():]
io.open(p, 'w', encoding='utf-8', newline='\n').write(s)
print('>>> mt76 已固定为 openwrt 官方源（不再使用 pbs05 fork 的 npu.c）')
MT76PY
    # 校验替换确实落在源选择条件上：新头必须是行首恒假 ifeq（变量未定义 =>
    # 空串 != 1），且原来的行首 fork 选择头不能再存在。注意必须锚定行首：
    # 文件后面 MODPARAMS 段还有一个 "else ifneq ($(同变量),)" 是独立条件，
    # 子串匹配会误报。
    if ! grep -qE '^ifeq \(\$\(FORCE_OFFICIAL_MT76\),1\)$' "$MT76MK"; then
      echo "::error::mt76 条件短路失败：未找到恒假 ifeq 头，仍可能使用 pbs05 fork 的 npu.c（998-10 已删除）"; exit 1
    fi
    if grep -qE '^ifneq \(\$\(CONFIG_PACKAGE_airoha-en7581-mt7916-npu-firmware\),\)$' "$MT76MK"; then
      echo "::error::mt76 fork 源选择条件仍然存在，短路未生效（998-10 已删除）"; exit 1
    fi
  fi
fi
endg

# ---------------------------------------------------------------
# 2.4b) luci-app-upnp 两处上游 bug 修复（编译期对 feeds 源码行级替换，
#       匹配不到仅告警，便于发现版本差异）：
#   ①miniupnpd 2.3.11 起 DNAT 规则带 "counter packets N bytes N"，
#     2022 年写死的 luci.upnp 正则不兼容 → LuCI 活动端口映射列表恒空白
#     （openwrt/luci#9214）
#   ②upnp.js 首次渲染把 rule.descr 裸插 innerHTML（CVE-2026-61875 漏补
#     路径）→ XSS；改 '%h'.format 转义
# ---------------------------------------------------------------
group "UPnP 修复：counter 正则 + description XSS 转义"
python3 - "$SRC" <<'PY'
import sys, os, glob, re
src = sys.argv[1]
old_re = ' th dport ([0-9]+) dnat ip to '
new_re = ' th dport ([0-9]+) .* dnat ip to '
nft_files = [p for p in glob.glob(os.path.join(src, 'feeds', '**', 'luci.upnp'), recursive=True)
             if os.path.isfile(p)]
for p in nft_files:
    s = open(p, encoding='utf-8').read()
    if old_re in s:
        open(p, 'w', encoding='utf-8').write(s.replace(old_re, new_re))
        print("  [counter 正则] 已修复：%s" % p)
    elif new_re in s:
        print("  [counter 正则] 已是修复版：%s" % p)
    else:
        print("  警告：[counter 正则] 未匹配，请人工核对 luci 版本：%s" % p)
if not nft_files:
    print("  警告：未找到 luci.upnp，counter 正则修复未生效")
js_files = [p for p in glob.glob(os.path.join(src, 'feeds', '**', 'upnp.js'), recursive=True)
            if os.path.isfile(p) and 'luci-app-upnp' in p]
pat = re.compile(r'([,{}]\s*)rule\.descr(\s*,\s*E\()')
for p in js_files:
    s = open(p, encoding='utf-8').read()
    s2, n = pat.subn(lambda m: m.group(1) + "'%h'.format(rule.descr)" + m.group(2), s)
    if n:
        open(p, 'w', encoding='utf-8').write(s2)
        print("  [XSS 转义] 已修复 %d 处：%s" % (n, p))
    else:
        print("  [XSS 转义] 无需修改或已修复：%s" % p)
if not js_files:
    print("  警告：未找到 luci-app-upnp 的 upnp.js，XSS 转义未生效")
PY
endg

# ---------------------------------------------------------------
# 2.5a) 主题策略（2026-11-28 调整）：mac / Aurora 主题整体移除，
#       默认主题 Argon（jerrykuku 官方 v3.1.4，immortalwrt/luci feed
#       同步维护，OP 最火主题），唯一主题。
#       Argon 自带的 30- 抢默认脚本由 files 覆盖废掉（见 3.4b），
#       默认主题写死在 files/etc/config/luci（3.0.1 静态配置文件化）。
# ---------------------------------------------------------------
group "主题策略：默认 Argon（mac / Aurora 已移除）"
grep -q "CONFIG_PACKAGE_luci-theme-argon=y" "$SEED" || {
  echo "::error::seed 缺少 luci-theme-argon（默认主题包）"; exit 1; }
echo "默认主题：Argon（feed 版）；唯一主题"
endg

# ---------------------------------------------------------------
# 2.5b) 移植自 zxl8888888888/an7581-Mos 的私有库（package/ 本地源码）
#   - OpenAppFilter / oaf-feature：OAF 7.0.3 应用端 + 独立特征库
#   - en75xx-voip / asterisk-chan-en75xx：AN7581 FXS 语音栈（按需启用）
#   - luci-theme-myos-new / luci-theme-7dollar：仅入库，不启用
#     主题仍跟随本仓库默认 Argon（seed 与 3.0.1 / 7.x 校验均保持不变）。
# ---------------------------------------------------------------
group "集成 an7581-Mos 私有库（OAF / 语音 / 可选主题）"
# PonWrt/onu feed 自带旧版 appfilter（6.x/v2.0），会与本地 7.0.3 冲突。
# feed 目录名是 open-app-filter，Makefile 的 PKG_NAME 是 appfilter，三个名字都清理。
for name in appfilter open-app-filter luci-app-oaf; do
  find "$SRC/package/feeds" -maxdepth 4 -name "$name" -prune -exec rm -rf {} + 2>/dev/null || true
done
if find "$SRC/package/feeds" -maxdepth 4 \
    \( -name appfilter -o -name open-app-filter -o -name luci-app-oaf \) \
    -print -quit | grep -q .; then
  echo "::error::feed 中仍有旧 OAF 包（appfilter/open-app-filter/luci-app-oaf）"; exit 1
fi
for p in OpenAppFilter oaf-feature luci-theme-myos-new luci-theme-7dollar en75xx-voip asterisk-chan-en75xx; do
  [ -d "$REPO/package/$p" ] || { echo "::error::仓库缺少私有库 package/$p"; exit 1; }
  rm -rf "$SRC/package/$p"
  cp -a "$REPO/package/$p" "$SRC/package/$p"
done
# AN7581 voice: 仅当显式 ENABLE_VOICE=true 时追加 HG5585F voice DTS（本仓库默认不开语音）
if [ "${ENABLE_VOICE:-false}" = "true" ] && [[ "$MODEL" == *"hg5585f-ct"* ]]; then
  DTSVOICE="$SRC/target/linux/airoha/dts/an7581-fiberhome-hg5585f-ct-common.dtsi"
  [ -f "$DTSVOICE" ] || { echo "::error::缺少 HG5585F CT dtsi: $DTSVOICE"; exit 1; }
  if ! grep -q 'pcm0: pcm@1fbd0000' "$DTSVOICE"; then
    cat "$REPO/extra/voice/hg5585f-voice.dtsi" >> "$DTSVOICE"
    echo "HG5585F voice DTS appended"
  fi
  grep -q 'compatible = "airoha,an7581-pcm"' "$DTSVOICE" || { echo "::error::voice DTS 注入失败"; exit 1; }
fi
grep -q '^PKG_VERSION:=7.0.3$' "$SRC/package/OpenAppFilter/open-app-filter/Makefile" || {
  echo "::error::本地 appfilter 不是 7.0.3"; exit 1; }
grep -q '^PKG_RELEASE:=11$' "$SRC/package/OpenAppFilter/open-app-filter/Makefile" || {
  echo "::error::本地 appfilter 不是 r11"; exit 1; }
[ -f "$SRC/package/OpenAppFilter/oaf/src/fwx_client.c" ] || {
  echo "::error::OAF 内核源码未复制完整"; exit 1; }
grep -q 'fwx_is_lan_dev' "$SRC/package/OpenAppFilter/oaf/src/fwx_client.c" || {
  echo "::error::OAF 内核模块缺少 FORWARD 方向修复"; exit 1; }
python3 "$REPO/scripts/check-oaf-interface.py" \
  "$SRC/package/OpenAppFilter/open-app-filter/src/fwx_ubus.c" \
  "$SRC/package/OpenAppFilter/luci-app-oaf/luasrc/controller/oaf_feature.lua"
if grep -q 'libcurl' "$SRC/package/OpenAppFilter/open-app-filter/Makefile"; then
  echo "::error::appfilter 仍依赖 libcurl（应离线导入特征库）"; exit 1
fi
[ ! -e "$SRC/package/OpenAppFilter/open-app-filter/files/feature.bin" ] || {
  echo "::error::appfilter 包不应内嵌 feature.bin"; exit 1; }
grep -q 'data-tab="tab-import"' "$SRC/package/OpenAppFilter/luci-app-oaf/luasrc/view/oaf/feature.htm" || {
  echo "::error::LuCI 缺少导入特征库标签"; exit 1; }
FEATURE_SHA="$(sha256sum "$SRC/package/oaf-feature/files/feature.bin" | awk '{print $1}')"
[ "$FEATURE_SHA" = "35510fdf74824200b57865299705ac37b18b0d0a5998704d3b938dc10f9bd865" ] || {
  echo "::error::特征库 SHA256 不匹配: $FEATURE_SHA"; exit 1; }
echo "an7581-Mos 私有库已注入；OAF 特征库 887 应用，sha256=$FEATURE_SHA"
endg

# ---------------------------------------------------------------
# 2.5c) luci-app-accesscontrol（上网时段管控，afala2020 版）
#       单包仓库且 immortalwrt/luci 未收录，clone 拷入 package/（与 NPU 包同模式）。
#       原版 Makefile 用相对路径 include ../../luci.mk（仅 feed 子目录层级有效），
#       拷入 package/ 顶层后解析失败导致包被构建系统静默跳过，须改为 $(TOPDIR) 绝对路径。
# ---------------------------------------------------------------
group "引入 luci-app-accesscontrol (afala2020)"
AC_DIR="$SRC/package/luci-app-accesscontrol"
if [ ! -f "$AC_DIR/Makefile" ]; then
  rm -rf /tmp/accesscontrol-src
  git clone --depth 1 https://github.com/afala2020/luci-app-accesscontrol.git /tmp/accesscontrol-src
  mkdir -p "$AC_DIR"
  cp -a /tmp/accesscontrol-src/. "$AC_DIR/"
  rm -rf /tmp/accesscontrol-src
fi
sed -i 's|include ../../luci.mk|include $(TOPDIR)/feeds/luci/luci.mk|' "$AC_DIR/Makefile"
# po 目录名对齐官方规范：旧式 zh-cn → zh_Hans（官方语言代码，i18n 包名仍为 -zh-cn，
# 且受已有的 CONFIG_LUCI_LANG_zh_Hans=y 语言开关控制；否则开关名非法导致包不被选中）
mv "$AC_DIR/po/zh-cn" "$AC_DIR/po/zh_Hans" 2>/dev/null || true
test -d "$AC_DIR/po/zh_Hans" || { echo "::error::accesscontrol po 目录改名失败"; exit 1; }
grep -q 'feeds/luci/luci.mk' "$AC_DIR/Makefile" || { echo "::error::accesscontrol Makefile include 修复失败"; exit 1; }
grep -q 'LUCI_TITLE' "$AC_DIR/Makefile" || { echo "::error::luci-app-accesscontrol 源码不完整"; exit 1; }
echo "luci-app-accesscontrol 就绪"
endg

# ---------------------------------------------------------------
# 2.5c-2) luci-app-ontoneshot（Wenjw28，光猫一键配置：上网/IPTV/IPv6，
#         总开关关闭即还原到安装前基线快照 /root/ontoneshot/baseline/）。
#         标准独立包 Makefile（rules.mk 非 luci.mk），直接拷入 package/。
#         无 po 目录，界面英文；上游持续维护（2026-11 活跃）。
# ---------------------------------------------------------------
group "引入 luci-app-ontoneshot (Wenjw28)"
OT_DIR="$SRC/package/luci-app-ontoneshot"
if [ ! -f "$OT_DIR/Makefile" ]; then
  rm -rf /tmp/ontoneshot-src
  git clone --depth 1 https://github.com/Wenjw28/luci-app-ontoneshot.git /tmp/ontoneshot-src
  mkdir -p "$OT_DIR"
  cp -a /tmp/ontoneshot-src/. "$OT_DIR/"
  rm -rf /tmp/ontoneshot-src
fi
grep -q 'luci-app-ontoneshot' "$OT_DIR/Makefile" || { echo "::error::ontoneshot 源码不完整"; exit 1; }
echo "luci-app-ontoneshot 就绪"
endg

# ---------------------------------------------------------------
# 2.7) luci-app-airoha-npu 覆盖为 rchen14b 版（带 CPU PLL 超频）
#      feeds 里的同名包为 naoki66 版，CPU 超频能力不明；rchen14b 版
#      （v1.0.1）明确带 AIROHA_OC_MAX_MHZ 上限配置 + devmem PLL 直写
#      （500-1600MHz，与 ATF BL31 en7523_armpll_set 同法），
#      AN7581/AN7583 双 SoC 检测（compatible 优先，chip-id 回退），
#      与个人版同源。package/ 目录优先级高于 feeds，直接同名覆盖。
# ---------------------------------------------------------------
group "覆盖 luci-app-airoha-npu 为 rchen14b 版 (PLL 超频)"
NPU_DIR="$SRC/package/luci-app-airoha-npu"
rm -rf /tmp/airoha-npu-src "$NPU_DIR"
git clone --depth 1 https://github.com/rchen14b/luci-app-airoha-npu.git /tmp/airoha-npu-src || {
  echo "::error::rchen14b/luci-app-airoha-npu 克隆失败"; exit 1; }
mkdir -p "$NPU_DIR"
cp -a /tmp/airoha-npu-src/. "$NPU_DIR/"
rm -rf /tmp/airoha-npu-src
# 确认后端带超频实现（AIROHA_OC_MAX_MHZ 上限配置 + devmem PLL 写入）
grep -q 'AIROHA_OC_MAX_MHZ' "$NPU_DIR/root/usr/libexec/rpcd/luci.airoha_npu" || {
  echo "::error::该版本不含 CPU 超频实现（AIROHA_OC_MAX_MHZ），请检查仓库"
  exit 1
}
grep -q 'devmem' "$NPU_DIR/root/usr/libexec/rpcd/luci.airoha_npu" || {
  echo "::error::该版本后端缺 devmem 超频路径，请检查仓库"
  exit 1
}
echo "luci-app-airoha-npu 已覆盖为 rchen14b 版（含 PLL 超频 500-1600MHz）"
# 注入中文翻译（rchen14b 上游只有西语 po）：po/zh_Hans 使构建系统生成
# luci-i18n-airoha-npu-zh-cn 包（seed 显式 =y，与 wol/smartdns 同模式）。
mkdir -p "$NPU_DIR/po/zh_Hans" "$NPU_DIR/luci-app-airoha-npu/po/zh_Hans"
cp "$REPO/extra/files/npu-zh.po" "$NPU_DIR/po/zh_Hans/luci-app-airoha-npu.po"
cp "$REPO/extra/files/npu-zh.po" "$NPU_DIR/luci-app-airoha-npu/po/zh_Hans/luci-app-airoha-npu.po"
grep -q 'msgstr "CPU 频率"' "$NPU_DIR/po/zh_Hans/luci-app-airoha-npu.po" || {
  echo "::error::npu 中文 po 注入失败"; exit 1; }
echo "luci-app-airoha-npu 中文翻译已注入"
endg

# ---------------------------------------------------------------
# 2.8) 新增机型设备定义
#   - xg-140g-tf: 移植自 jiang123574/OpenWRT-CI-040G-MD-140G-TF-ITB
#   - xg-140g-mf: 移植 jzhou404gmail/openwrt_XG-140G-MF 的 040G-MF 修复，
#     在 pbs05/ponwrt 当前源码上新建 nokia_xg-140g-mf-ubi profile
# ---------------------------------------------------------------
group "新增机型设备定义 ($MODEL)"

if [ "$MODEL" = "xg-140g-tf" ]; then
  [ "$SUBTARGET" = "an7581" ] || { echo "::error::XG-140G-TF 必须构建 an7581"; exit 1; }
  NW="target/linux/airoha/an7581/base-files/etc/board.d/02_network"
  [ -f "$NW" ] || { echo "::error::缺少 AN7581 02_network"; exit 1; }
  if ! grep -q "nokia,xg-140g-tf-ubi" "$NW"; then
    python3 - "$NW" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
old = "\tnokia,xg-040g-tf-ubi)\n"
new = "\tnokia,xg-040g-tf-ubi |\\\n\t\tnokia,xg-140g-tf-ubi)\n"
if old not in t:
    sys.exit("02_network 缺少 nokia,xg-040g-tf-ubi 锚点")
open(p, "w", encoding="utf-8").write(t.replace(old, new, 1))
PY
    echo "已补 02_network: nokia,xg-140g-tf-ubi"
  fi
  DTS="target/linux/airoha/dts/an7581-nokia_xg-140g-tf-ubi.dts"
  if [ ! -f "$DTS" ]; then
    cat > "$DTS" <<'WRT_DTS'
// SPDX-License-Identifier: GPL-2.0-only OR MIT

#include "an7581-nokia_xg-040g-tf-common.dtsi"
#include "an758x-nokia_xg-040g-ubi-parts.dtsi"

/ {
	model = "Nokia XG-140G-TF (UBI)";
	compatible = "nokia,xg-140g-tf-ubi", "airoha,an7581",
		     "airoha,en7581";
};
WRT_DTS
  fi
  MK="target/linux/airoha/image/an7581.mk"
  if ! grep -q "^define Device/nokia_xg-140g-tf-ubi$" "$MK"; then
    cat >> "$MK" <<'WRT_MK'

define Device/nokia_xg-140g-tf-ubi
  $(call Device/nokia_xg-040g-tf-common)
  DEVICE_MODEL := XG-140G-TF
  DEVICE_VARIANT := (UBI)
  DEVICE_DTS := an7581-nokia_xg-140g-tf-ubi
  SUPPORTED_DEVICES += nokia,xg-140g-tf-ubi
  $(call Device/nokia_xg-040g-md-ubi-images)
endef
TARGET_DEVICES += nokia_xg-140g-tf-ubi
WRT_MK
  fi
  grep -q "^TARGET_DEVICES += nokia_xg-140g-tf-ubi$" "$MK" || {
    echo "::error::XG-140G-TF 设备定义写入失败"; exit 1; }
  echo "XG-140G-TF (UBI) profile 已就位"
fi

if [ "$MODEL" = "xg-140g-mf" ]; then
  [ "$SUBTARGET" = "an7583" ] || { echo "::error::XG-140G-MF 必须构建 an7583"; exit 1; }
  SRC_DTS="target/linux/airoha/dts/an7583-nokia_xg-040g-mf-common.dtsi"
  DTS_C="target/linux/airoha/dts/an7583-nokia_xg-140g-mf-common.dtsi"
  [ -f "$SRC_DTS" ] || { echo "::error::上游缺少 040G-MF 公共 DTS"; exit 1; }
  cp -f "$SRC_DTS" "$DTS_C"
  python3 - "$DTS_C" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
i = t.index("&gdm3 {")
head, tail = t[:i], t[i:]
if 'openwrt,netdev-name = "lan1";' not in tail:
    sys.exit("gdm3 缺少 netdev-name=lan1 锚点")
if 'nvmem-cells = <&macaddr_factory_3e (0)>;' not in tail:
    sys.exit("gdm3 缺少 MAC cell 锚点")
tail = tail.replace('openwrt,netdev-name = "lan1";', 'openwrt,netdev-name = "wan";', 1)
tail = tail.replace('nvmem-cells = <&macaddr_factory_3e (0)>;',
                    'nvmem-cells = <&macaddr_factory_3e (1)>;', 1)
open(p, "w", encoding="utf-8").write(head + tail)
PY
  grep -q 'openwrt,netdev-name = "wan"' "$DTS_C" || {
    echo "::error::XG-140G-MF DTS 2.5G 口改名失败"; exit 1; }
  grep -q 'macaddr_factory_3e (1)' "$DTS_C" || {
    echo "::error::XG-140G-MF DTS WAN MAC 偏移改写失败"; exit 1; }

  cat > "target/linux/airoha/dts/an7583-nokia_xg-140g-mf-ubi.dts" <<'WRT_DTS'
// SPDX-License-Identifier: GPL-2.0-only OR MIT

#include "an7583-nokia_xg-140g-mf-common.dtsi"
#include "an758x-nokia_xg-040g-ubi-parts.dtsi"

/ {
	model = "Nokia XG-140G-MF (UBI)";
	compatible = "nokia,xg-140g-mf-ubi", "airoha,an7583",
		     "airoha,en7583";
};
WRT_DTS

  # jzhou 的 2.5G WAN + 3x1G LAN 映射；040G-MF 原映射保持不动。
  NW="target/linux/airoha/an7583/base-files/etc/board.d/02_network"
  [ -f "$NW" ] || { echo "::error::缺少 AN7583 02_network"; exit 1; }
  if ! grep -q "nokia,xg-140g-mf-ubi" "$NW"; then
    python3 - "$NW" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
old = "\tnokia,xg-040g-mf|\\\n\tnokia,xg-040g-mf-ubi)\n"
new = ("\tnokia,xg-140g-mf-ubi)\n"
       "\t\t# XG-140G-MF: 2.5G GDM3(EN8811) is WAN, 1G switch ports are LAN.\n"
       "\t\tucidef_set_interfaces_lan_wan \"lan2 lan3 lan4\" \"wan\"\n"
       "\t\t;;\n") + old
if old not in t:
    sys.exit("02_network 缺少 nokia,xg-040g-mf 锚点")
open(p, "w", encoding="utf-8").write(t.replace(old, new, 1))
PY
  fi
  grep -q 'ucidef_set_interfaces_lan_wan "lan2 lan3 lan4" "wan"' "$NW" || {
    echo "::error::XG-140G-MF 02_network 写入失败"; exit 1; }

  # jzhou 的 AN7583 EIP93 binding 修复：补 compatible / clocks / resets。
  DTSI="target/linux/airoha/dts/an7583.dtsi"
  [ -f "$DTSI" ] || { echo "::error::缺少 an7583.dtsi"; exit 1; }
  python3 - "$DTSI" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
old = ('\t\tcrypto@1fb70000 {\n'
       '\t\t\tcompatible = "inside-secure,safexcel-eip93ies";\n'
       '\t\t\treg = <0x0 0x1fb70000 0x0 0x1000>;\n\n'
       '\t\t\tinterrupts = <GIC_SPI 44 IRQ_TYPE_LEVEL_HIGH>;\n'
       '\t\t};')
new = ('\t\tcrypto@1fb70000 {\n'
       '\t\t\tcompatible = "airoha,an7583-eip93", "airoha,en7581-eip93",\n'
       '\t\t\t\t     "inside-secure,safexcel-eip93ies";\n'
       '\t\t\treg = <0x0 0x1fb70000 0x0 0x1000>;\n\n'
       '\t\t\tclocks = <&scuclk EN7523_CLK_CRYPTO>;\n\n'
       '\t\t\tinterrupts = <GIC_SPI 44 IRQ_TYPE_LEVEL_HIGH>;\n\n'
       '\t\t\tresets = <&scuclk AN7583_CRYPTO_RST>;\n'
       '\t\t};')
if old in t:
    t = t.replace(old, new, 1)
elif 'airoha,an7583-eip93' not in t:
    sys.exit("an7583.dtsi 缺少 EIP93 锚点且尚未修复")
open(p, "w", encoding="utf-8").write(t)
PY
  grep -q 'airoha,an7583-eip93' "$DTSI" || {
    echo "::error::XG-140G-MF EIP93 DTS 修复失败"; exit 1; }

  # jzhou 的 ARMv8 crypto extensions 内核选项（EIP93 用户态加速配套）。
  KCFG="target/linux/airoha/an7583/config-6.18"
  for k in CONFIG_CRYPTO_AES_ARM64=y CONFIG_CRYPTO_AES_ARM64_CE=y \
           CONFIG_CRYPTO_AES_ARM64_CE_BLK=y CONFIG_CRYPTO_AES_ARM64_CE_CCM=y \
           CONFIG_CRYPTO_GHASH_ARM64_CE=y; do
    grep -q "^${k}$" "$KCFG" || echo "$k" >> "$KCFG"
  done

  MK="target/linux/airoha/image/an7583.mk"
  if ! grep -q "^define Device/nokia_xg-140g-mf-ubi$" "$MK"; then
    cat >> "$MK" <<'WRT_MK'

define Device/nokia_xg-140g-mf-ubi
  $(call Device/nokia_xg-040g-mf-common)
  DEVICE_MODEL := XG-140G-MF
  DEVICE_VARIANT := (UBI)
  DEVICE_DTS := an7583-nokia_xg-140g-mf-ubi
  UBOOTENV_IN_UBI := 1
  KERNEL_IN_UBI := 1
  KERNEL := kernel-bin | gzip
  KERNEL_INITRAMFS := kernel-bin | lzma | \
	fit lzma $$(KDIR)/image-$$(DEVICE_DTS).dtb with-initrd | pad-to 128k
  KERNEL_INITRAMFS_SUFFIX := -recovery.itb
  IMAGES := sysupgrade.itb
  IMAGE/sysupgrade.itb := append-kernel | \
	fit gzip $$(KDIR)/image-$$(DEVICE_DTS).dtb external-static-with-rootfs | \
	append-metadata
  DEVICE_PACKAGES += fitblk
  SUPPORTED_DEVICES += nokia,xg-140g-mf-ubi
endef
TARGET_DEVICES += nokia_xg-140g-mf-ubi
WRT_MK
  fi
  grep -q "^TARGET_DEVICES += nokia_xg-140g-mf-ubi$" "$MK" || {
    echo "::error::XG-140G-MF 设备定义写入失败"; exit 1; }
  echo "XG-140G-MF (UBI) profile 已就位"
fi
endg

# ---------------------------------------------------------------
# 3) 机型定制（OpenWrt files/ overlay，直接编进 rootfs）
# ---------------------------------------------------------------
group "注入机型定制 ($MODEL)"
OVL="$SRC/files"
mkdir -p "$OVL/etc/uci-defaults" "$OVL/etc/config"

# ---------------------------------------------------------------
# 3.0 静态配置文件化：原 uci-defaults 里的纯配置项（luci 主题语言 / 时区 /
#     NPU 卸载 / dnsmasq 缓存）改为从源树复制包默认 config 后增量修改，
#     以 files 覆盖进 rootfs —— 首启即终态，彻底消除 uci-defaults 并行
#     commit race；运行时逻辑类脚本（wifi/zte-wan/lan25g/qmodem/smsf）
#     仍保留 uci-defaults。每步带校验，失败即中断构建。
# ---------------------------------------------------------------
group "静态配置文件化（luci / system / firewall / dhcp）"

# 3.0.1 LuCI：简体中文 + Argon 默认主题（替代 99-lang-theme / 30_luci-theme-argon）
LCFG="$SRC/feeds/luci/modules/luci-base/root/etc/config/luci"
[ -f "$LCFG" ] || { echo "::error::luci-base 默认 config 未找到"; exit 1; }
cp "$LCFG" "$OVL/etc/config/luci"
sed -i "s|option lang 'auto'|option lang 'zh_cn'|; s|option mediaurlbase .*|option mediaurlbase '/luci-static/argon'|" "$OVL/etc/config/luci"
grep -q "option lang 'zh_cn'" "$OVL/etc/config/luci" && \
grep -q "mediaurlbase '/luci-static/argon'" "$OVL/etc/config/luci" || {
  echo "::error::luci 静态配置生成失败"; exit 1; }

# 3.0.2 system：Asia/Shanghai + 国内 NTP + hostname 固化机型名（替代 99-timezone）
#   源树没有静态 system config——它和 network 一样由 config_generate 在
#   构建 rootfs 时生成，因此这里直接 patch config_generate 的出厂默认值
#   （与 LAN IP 的 patch 方案同构），出厂即终态。
CGF="$SRC/package/base-files/files/bin/config_generate"
[ -f "$CGF" ] || { echo "::error::config_generate 未找到"; exit 1; }
sed -i \
  -e "s|set system.@system\[-1\].hostname='ponwrt'|set system.@system[-1].hostname='$MODEL'|" \
  -e "s|set system.@system\[-1\].timezone='GMT0'|set system.@system[-1].timezone='CST-8'|" \
  -e "s|set system.@system\[-1\].zonename='UTC'|set system.@system[-1].zonename='Asia/Shanghai'|" \
  -e "s|add_list system.ntp.server='time.apple.com'|add_list system.ntp.server='ntp.aliyun.com'|" \
  -e "s|add_list system.ntp.server='time1.google.com'|add_list system.ntp.server='ntp.tencent.com'|" \
  -e "s|add_list system.ntp.server='time.cloudflare.com'|add_list system.ntp.server='cn.pool.ntp.org'|" \
  -e "s|add_list system.ntp.server='pool.ntp.org'|add_list system.ntp.server='time.ustc.edu.cn'|" \
  "$CGF"
grep -q "hostname='$MODEL'" "$CGF" && grep -q "timezone='CST-8'" "$CGF" && \
grep -q "zonename='Asia/Shanghai'" "$CGF" && grep -q "ntp.aliyun.com" "$CGF" || {
  echo "::error::config_generate system 默认值 patch 失败"; exit 1; }

# 3.0.3 firewall：NPU 硬件流卸载默认开启（替代 95-npu-offload）
#   上游 firewall.config 已自带 flow_offloading=1（软件卸载默认开），只补
#   硬件卸载开关；真实源文件是 files/firewall.config（由包 Makefile 拷成
#   /etc/config/firewall），files 覆盖同名文件即生效。
FWF="$SRC/package/network/config/firewall/files/firewall.config"
[ -f "$FWF" ] || { echo "::error::firewall 默认 config 未找到"; exit 1; }
python3 - "$FWF" "$OVL/etc/config/firewall" <<'PY'
import re, sys
t = open(sys.argv[1]).read()
if "flow_offloading_hw" in t:
    open(sys.argv[2], "w").write(t)
    sys.exit(0)
t2, n = re.subn(r"(\toption flow_offloading\t1\n)",
                "\\1\toption flow_offloading_hw\t1\n", t, count=1)
if n != 1:
    sys.exit(1)
open(sys.argv[2], "w").write(t2)
PY
[ $? -eq 0 ] || { echo "::error::firewall 静态配置生成失败"; exit 1; }
grep -q "flow_offloading_hw" "$OVL/etc/config/firewall" || {
  echo "::error::firewall flow_offloading_hw 校验失败"; exit 1; }

# 3.0.4 dhcp：无需注入——上游 dnsmasq 默认 dhcp.conf 已自带 cachesize 8000
#   （比原 98-dns-cache 配方 2000 更大），保持上游值，不再 files 覆盖。

# ---------------------------------------------------------------
# 3.0.2' 时区/NTP：已由 3.0.2 patch config_generate 实现（出厂默认值），
#       原配方见 99-timezone 删除记录；开机 uci-defaults 不再涉及时区。
# ---------------------------------------------------------------


# 3.4 概览页数据脚本 + 自定义系统块（覆盖 luci-mod-status 10_system.js）
#     数据脚本：cpuinfo（架构+频率，rpcd getCPUInfo）/ cpufreq_real（PLL 直读）/
#     ppeinfo（PPE FOE 表占用）/ tempinfo（CPU 温度——2026-11-28 恢复独立行，
#     只显示一遍；架构行不再拼温度，用户确认保留温度显示）。
#     新增：PPE 行（硬件转发引擎表占用）、CPU 频率行、固件编译时间行（注入）；
#     缺失数据的行动态隐藏，不显示 ?。与个人版 3.1b 同款。
mkdir -p "$OVL/sbin" "$OVL/www/luci-static/resources/view/status/include"
install -m 0755 "$REPO/config/overlay/sbin/cpuinfo"      "$OVL/sbin/cpuinfo"
install -m 0755 "$REPO/config/overlay/sbin/cpufreq_real" "$OVL/sbin/cpufreq_real"
install -m 0755 "$REPO/config/overlay/sbin/ppeinfo"      "$OVL/sbin/ppeinfo"
install -m 0755 "$REPO/config/overlay/sbin/tempinfo"     "$OVL/sbin/tempinfo"
# 移植自 an7581-Mos 的机型配置 overlay（etc/init.d、sysctl.d、hotplug.d、usr/lib、usr/sbin、luci menu/acl）
# 仅补目标仓库缺失的 etc/ 与 usr/ 文件，目标仓库自带 sbin/* 保持权威不覆盖。
if [ -d "$REPO/config/overlay/etc" ]; then
  (cd "$REPO/config/overlay" && find etc usr -type f 2>/dev/null) | while read -r _ovl; do
    # 本仓库 3.x 节的 RPS 调优由 prepare.sh 动态生成，保持目标配置权威
    case "$_ovl" in
      etc/sysctl.d/90-rps.conf|etc/hotplug.d/net/20-rps) continue ;;
    esac
    install -D -m 0644 "$REPO/config/overlay/$_ovl" "$OVL/$_ovl"
    case "$_ovl" in
      etc/init.d/*|etc/hotplug.d/*|usr/sbin/*|usr/lib/*.sh) chmod 0755 "$OVL/$_ovl" ;;
    esac
  done
fi

BUILD_TIME="$(TZ='Asia/Shanghai' date '+%Y-%m-%d %H:%M')"
cat > "$OVL/www/luci-static/resources/view/status/include/10_system.js" <<'JSEOF'
'use strict';
'require baseclass';
'require fs';
'require rpc';
'require uci';

var callGetUnixtime = rpc.declare({
	object: 'luci',
	method: 'getUnixtime',
	expect: { result: 0 }
});

var callLuciVersion = rpc.declare({
	object: 'luci',
	method: 'getVersion'
});

var callSystemBoard = rpc.declare({
	object: 'system',
	method: 'board'
});

var callSystemInfo = rpc.declare({
	object: 'system',
	method: 'info'
});

var callCPUBench = rpc.declare({
	object: 'luci',
	method: 'getCPUBench'
});

var callCPUInfo = rpc.declare({
	object: 'luci',
	method: 'getCPUInfo'
});

var callCPUUsage = rpc.declare({
	object: 'luci',
	method: 'getCPUUsage'
});

var FW_BUILD_TIME = '__BUILD_TIME__';

return baseclass.extend({
	title: _('System'),

	load: function() {
		return Promise.all([
			L.resolveDefault(callSystemBoard(), {}),
			L.resolveDefault(callSystemInfo(), {}),
			L.resolveDefault(callCPUBench(), {}),
			L.resolveDefault(callCPUInfo(), {}),
			L.resolveDefault(callCPUUsage(), {}),
			L.resolveDefault(callLuciVersion(), { revision: _('unknown version'), branch: 'LuCI' }),
			L.resolveDefault(callGetUnixtime(), 0),
			L.resolveDefault(fs.read('/sys/devices/system/cpu/cpufreq/policy0/cpuinfo_cur_freq'), ''),
			L.resolveDefault(fs.read('/sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq'), ''),
			L.resolveDefault(fs.read('/sys/devices/system/cpu/cpufreq/cpu0/cpuinfo_cur_freq'), ''),
			L.resolveDefault(fs.exec('/bin/sh', ['-c', '/sbin/cpufreq_real 2>/dev/null']), {}),
			L.resolveDefault(fs.exec('/bin/sh', ['-c', '/sbin/ppeinfo 2>/dev/null']), {}),
			L.resolveDefault(fs.exec('/bin/sh', ['-c', '/sbin/tempinfo 2>/dev/null']), {}),
			uci.load('system')
		]);
	},

	render: function(data) {
		var boardinfo   = data[0],
		    systeminfo  = data[1],
		    cpubench    = data[2],
		    cpuinfo     = data[3],
		    cpuusage    = data[4],
		    luciversion = data[5],
		    unixtime    = data[6],
		    freqk1      = parseInt(data[7], 10),
		    freqk2      = parseInt(data[8], 10),
		    freqk3      = parseInt(data[9], 10),
		    freqk0      = (L.isObject(data[10]) && typeof data[10].stdout == 'string') ? parseInt(data[10].stdout, 10) : 0,
		    ppeRaw      = (L.isObject(data[11]) && typeof data[11].stdout == 'string') ? data[11].stdout.trim() : '',
		    tempRaw     = (L.isObject(data[12]) && typeof data[12].stdout == 'string') ? data[12].stdout.trim() : '';

		luciversion = luciversion.branch + ' ' + luciversion.revision;

		var datestr = null;

		if (unixtime) {
			var date = new Date(unixtime * 1000),
				zn = uci.get('system', '@system[0]', 'zonename')?.replaceAll(' ', '_') || 'UTC',
				ts = uci.get('system', '@system[0]', 'clock_timestyle') || 0,
				hc = uci.get('system', '@system[0]', 'clock_hourcycle') || 0;

			datestr = new Intl.DateTimeFormat(undefined, {
				dateStyle: 'medium',
				timeStyle: (ts == 0) ? 'long' : 'full',
				hourCycle: (hc == 0) ? undefined : hc,
				timeZone: zn
			}).format(date);
		}

		/* CPU 频率：优先 /sbin/cpufreq_real（PLL 寄存器直读真值——含 NPU 页的
		   PLL 直写超频，cpufreq sysfs 感知不到），sysfs 兜底，再兜底 cpuinfo
		   输出解析（格式 "…x 4 (1300MHz)"，rpcd 产物，必有） */
		var freqk = freqk0 || freqk1 || freqk2 || freqk3 || 0,
		    freqstr = null;

		if (freqk > 0) {
			freqstr = (freqk >= 1000000) ? '%.2f GHz'.format(freqk / 1000000) : '%d MHz'.format(Math.round(freqk / 1000));
		} else {
			var mf = (typeof cpuinfo.cpuinfo == 'string' ? cpuinfo.cpuinfo : '').match(/\((\d+)\s*MHz/);

			if (mf && parseInt(mf[1], 10) > 0)
				freqstr = (parseInt(mf[1], 10) >= 1000) ? '%.2f GHz'.format(parseInt(mf[1], 10) / 1000) : '%d MHz'.format(mf[1]);
		}

		/* PPE：/sbin/ppeinfo 输出（形如 "PPE0: 1/37, PPE1: 3/43, DRAM: 0/5"，
		   x/y = 硬件绑定中/表内总条目）；debugfs 缺失或不可读时隐藏该行 */
		var ppestr = (ppeRaw && ppeRaw != 'unavailable') ? ppeRaw : null;

		/* 温度：/sbin/tempinfo 输出（形如 "CPU: 79.9°C"），独立一行只显示
		   一遍，架构行不带温度（2026-11-28 恢复）；无有效输出时隐藏 */
		var tempstr = (tempRaw && tempRaw.indexOf('°') > 0) ? tempRaw : null;

		/* 固件编译时间：编译时注入（占位符用 indexOf 检测，避免 sed 误伤本行） */
		var buildstr = (FW_BUILD_TIME && FW_BUILD_TIME.indexOf('BUILD') < 0) ? FW_BUILD_TIME : null;

		var fields = [
			_('Hostname'),         boardinfo.hostname,
			_('Model'),            boardinfo.model + (cpubench.cpubench || ''),
			_('Architecture'),     cpuinfo.cpuinfo || boardinfo.system,
			(tempstr != null) ? _('CPU 温度') : null, tempstr,
			_('Target Platform'),  (L.isObject(boardinfo.release) ? boardinfo.release.target : ''),
			_('Firmware Version'), (L.isObject(boardinfo.release) ? boardinfo.release.description + ' / ' : '') + (luciversion || ''),
			(buildstr != null) ? _('固件编译时间') : null, buildstr,
			_('Kernel Version'),   boardinfo.kernel,
			(freqstr != null) ? _('CPU 频率') : null, freqstr,
			_('Local Time'),       datestr,
			_('Uptime'),           systeminfo.uptime ? '%t'.format(systeminfo.uptime) : null,
			_('Load Average'),     Array.isArray(systeminfo.load) ? '%.2f, %.2f, %.2f'.format(
				systeminfo.load[0] / 65535.0,
				systeminfo.load[1] / 65535.0,
				systeminfo.load[2] / 65535.0
			) : null,
			_('CPU usage (%)'),    cpuusage.cpuusage,
			(ppestr != null) ? _('PPE') : null, ppestr
		];

		/* 行序靠 fields 内联顺序保证（编译时间紧跟固件版本、频率紧跟内核、
		   PPE 殿后），不用 splice——splice 落在奇数位会把 label/value 配对
		   劈开导致整表错位（2026-11-28 修复）；渲染时 value 为 null 的行
		   整行隐藏（缺失数据不显示 ?） */
		var table = E('table', { 'class': 'table' });

		for (var i = 0; i < fields.length; i += 2) {
			if (fields[i + 1] == null)
				continue;

			table.appendChild(E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td left', 'width': '33%' }, [ fields[i] ]),
				E('td', { 'class': 'td left' }, [ fields[i + 1] ])
			]));
		}

		return table;
	}
});
JSEOF
# 只替换定义行（^var FW_BUILD_TIME），避免误伤其他引用占位符的逻辑行
sed -i "/^var FW_BUILD_TIME = /s|__BUILD_TIME__|$BUILD_TIME|" "$OVL/www/luci-static/resources/view/status/include/10_system.js"
# 自检：构建日志打印注入结果，未替换或仍含占位符则报错
INJECTED="$(grep -o "FW_BUILD_TIME = '[^']*'" "$OVL/www/luci-static/resources/view/status/include/10_system.js" | head -1)"
echo "BUILD_TIME 注入结果: $INJECTED"
echo "$INJECTED" | grep -q "FW_BUILD_TIME = '20" || { echo "::error::固件编译时间注入失败"; exit 1; }
grep -q "ppeinfo" "$OVL/www/luci-static/resources/view/status/include/10_system.js" || {
  echo "::error::10_system.js 缺少 PPE 数据源"; exit 1; }
grep -q "tempinfo" "$OVL/www/luci-static/resources/view/status/include/10_system.js" || {
  echo "::error::10_system.js 缺少温度数据源"; exit 1; }

# 3.5 网络转发调优（PPE 未生效，转发全靠 CPU，这里榨多核）
#     RPS：把网卡 RX 软中断从 CPU0 分散到 CPU1-3；RFS 按 socket 流建哈希。
#     BBR 由 kmod-tcp-bbr 包自带 sysctl 落地，这里只补 RFS 需要的内核参数。
mkdir -p "$OVL/etc/sysctl.d" "$OVL/etc/hotplug.d/net"
cat > "$OVL/etc/sysctl.d/90-rps.conf" <<'SYSCTL'
# RFS：全局 socket 流哈希表项数（每流 4096 由热插拔脚本分配）
net.core.rps_sock_flow_entries = 32768
SYSCTL

cat > "$OVL/etc/hotplug.d/net/20-rps" <<'RPS'
#!/bin/sh
# 网卡上线时把 RX 软中断分散到 CPU0 以外的所有核（按实际核数自适应：
# MD/AN7581=4 核 → 掩码 e；MF/AN7583=2 核 → 掩码 2；CPU0 留给硬中断）
[ "$ACTION" = "add" ] || exit 0
[ -n "$INTERFACE" ] || exit 0
[ -d "/sys/class/net/$INTERFACE/queues" ] || exit 0
case "$INTERFACE" in
  lo|sit*|ip6tnl*|tun*|tap*|wg*|br-*|docker*|veth*) exit 0 ;;
esac
ncpu=$(grep -c '^processor' /proc/cpuinfo 2>/dev/null)
[ "$ncpu" -ge 1 ] 2>/dev/null || ncpu=4
rps_mask=$(printf '%x' $(( (1 << ncpu) - 2 )))
for q in /sys/class/net/"$INTERFACE"/queues/rx-*/rps_cpus; do
  [ -w "$q" ] && echo "$rps_mask" > "$q" 2>/dev/null
done
# 硬中断固定 CPU0（airoha_eth.* 为 QDMA 收包中断），与 RPS 掩码互补：
# 硬中断 CPU0 / 软中断分发到其余核 / NPU 卸载流量不进 CPU
awk -F: '/airoha_eth\./ {gsub(/ +/, "", $1); print $1}' /proc/interrupts 2>/dev/null | while read irq; do
  [ -f "/proc/irq/$irq/smp_affinity" ] && echo 1 > "/proc/irq/$irq/smp_affinity" 2>/dev/null
done
for q in /sys/class/net/"$INTERFACE"/queues/rx-*/rps_flow_cnt; do
  [ -w "$q" ] && echo 4096 > "$q" 2>/dev/null
done
exit 0
RPS
chmod +x "$OVL/etc/hotplug.d/net/20-rps"

# 3.65 2.5G 口并入 LAN 桥：XG-040G md/mf 的 2.5G RJ45 是独立 GMAC（gdm4），
#     netdev 名为 lan1（EN8811H 2500base-x）。上游 99-default_network 只把
#     eth0（gsw 交换的 1G 口）桥进 br-lan，lan1 未进任何接口 → 有驱动但不通。
#     仅当系统存在 lan1 netdev（即 md/mf）时追加；hg5585f 无 lan1 自动跳过。
cat > "$OVL/etc/uci-defaults/97-lan25g-bridge" <<'LAN25G'
#!/bin/sh
[ -e /sys/class/net/lan1 ] || exit 0
for d in $(uci -q show network | sed -n 's/^network\.\([^.=]*\)=device$/\1/p'); do
  [ "$(uci -q get network.$d.name)" = "br-lan" ] || continue
  case " $(uci -q get network.$d.ports 2>/dev/null) " in
    *" lan1 "*) ;;
    *) uci add_list network.$d.ports='lan1' ;;
  esac
done
uci commit network
exit 0
LAN25G

# 3.66 QModem v3.2.0 rpcd 加载链修复：rpcd 分发脚本漏加载 cmds/<vendor>.sh，
#     quectel 专属 cmd_*（型号/制造商/固件版本/温度/电压）函数不存在 →
#     概览页 base_info 只剩 AT端口/连接状态。幂等补丁：已含加载行或 main
#     分支新架构（无 modem_util 引用）自动跳过。
cat > "$OVL/etc/uci-defaults/95-qmodem-rpcd-cmds" <<'RPCDFIX'
RPCD=/usr/libexec/rpcd/qmodem
if [ -f "$RPCD" ] && ! grep -qF 'cmds/${vendor}.sh' "$RPCD"; then
	sed -i 's|^\([[:space:]]*\)\. /usr/share/qmodem/modem_util.sh$|\1. /usr/share/qmodem/modem_util.sh\n\1[ -n "$vendor" ] \&\& [ -f "/usr/share/qmodem/cmds/${vendor}.sh" ] \&\& . "/usr/share/qmodem/cmds/${vendor}.sh"|' "$RPCD"
fi
exit 0
RPCDFIX

# 94.3 短信转发自愈：LuCI 表单对"等于默认值"的选项保存时不写入 UCI
#     （api_type 下拉框 default=webhook，界面显示着但配置里没有），
#     转发器读不到 api_type 就静默跳过实例 → 配了也不转发。
#     开机扫描：启用了但缺 api_type 的实例，按 api_config 特征自动补
#     类型（已有类型的不动，幂等；未启用的示例实例不碰）。
cat > "$OVL/etc/uci-defaults/94-smsf-apitype" <<'SMSF'
#!/bin/sh
[ -f /etc/config/sms_forwarder ] || exit 0
i=0
while uci -q get "sms_forwarder.@sms_forward_instance[$i]" >/dev/null 2>&1; do
  s="sms_forwarder.@sms_forward_instance[$i]"
  if [ "$(uci -q get "$s.enable")" = "1" ] && [ -z "$(uci -q get "$s.api_type")" ]; then
    ac=$(uci -q get "$s.api_config")
    t=""
    case "$ac" in
      *'"bot_token"'*)     t=tgbot ;;
      *'"pushkey"'*)       t=pushdeer ;;
      *'"recipient_uri"'*) t=sip ;;
      *open.feishu.cn*)    t=feishu ;;
      *'"token"'*)         t=serverchan ;;
      *'"webhook_url"'*)   t=webhook ;;
    esac
    [ -n "$t" ] && uci set "$s.api_type=$t"
  fi
  i=$((i+1))
done
uci commit sms_forwarder
exit 0
SMSF

# 3.6 代理转发调优：TCP 缓冲扩容 + conntrack 上限 + dnsmasq 缓存。
#     PassWall 向代理服务器发起的出站连接是本机 TCP，BBR 配合大缓冲
#     才能撑满高延迟大带宽链路（200ms RTT x 300Mbps 约 7.5MB 窗口，默认上限不够）；
#     conntrack 65536 应对 Xray 大量 UDP/QUIC 短连接，避免表满丢连接。
cat > "$OVL/etc/sysctl.d/91-proxy-tuning.conf" <<'PROXYTUNE'
# TCP/UDP 缓冲上限 16MB：tcp_rmem/wmem 第三列是内核自动调优上限
net.core.rmem_max = 16777216
net.core.wmem_max = 16777216
net.ipv4.tcp_rmem = 4096 131072 16777216
net.ipv4.tcp_wmem = 4096 65536 16777216
# conntrack：代理 UDP/QUIC 海量短连接
net.netfilter.nf_conntrack_max = 65536
PROXYTUNE

# dnsmasq 缓存：上游 dhcp.conf 默认 cachesize 8000（优于旧配方 2000），无需覆盖

# 3.6b 小包抗抖动调优（92 号段）：高 pps（游戏/语音/IPTV）不丢包不抖动
#     netdev_budget/backlog：软中断每轮处理预算与积压队列加大；
#     fq 队列 + BBR（BBR 由 kmod-tcp-bbr 提供）降延迟提吞吐；
#     min_free_kbytes：512MB 内存下提高最低保留水位，压力期网络栈不丢包；
#     FastOpen/ECN/MTU 探测/半开队列：代理与 NAT 场景稳定性；
#     conntrack 超时压缩：表项更快回收。
cat > "$OVL/etc/sysctl.d/92-packet-tuning.conf" <<'PKTTUNE'
net.core.netdev_budget = 1024
net.core.netdev_budget_usecs = 8000
net.core.netdev_max_backlog = 8192
net.core.somaxconn = 4096
net.core.netdev_tstamp_prequeue = 0
net.ipv4.tcp_fastopen = 3
net.ipv4.tcp_ecn = 1
net.ipv4.tcp_mtu_probing = 1
net.ipv4.tcp_slow_start_after_idle = 0
net.ipv4.tcp_fin_timeout = 15
net.ipv4.tcp_keepalive_time = 600
net.ipv4.tcp_max_syn_backlog = 4096
net.core.default_qdisc = fq
vm.min_free_kbytes = 32768
# ---- conntrack PCDN 调优（爱快"内核设置"模板口径，ponwrt-MF 同款） ----
#     PCDN/P2P 单机会开出上万条 UDP 流：UDP 超时压缩 + 全套 TCP 状态超时压缩，
#     表项更快回收；容量 65536（91 号段已设，此处不重复），实测满表内存约 32MB。
net.netfilter.nf_conntrack_tcp_timeout_syn_sent = 5
net.netfilter.nf_conntrack_tcp_timeout_syn_recv = 5
net.netfilter.nf_conntrack_tcp_timeout_established = 1800
net.netfilter.nf_conntrack_tcp_timeout_fin_wait = 10
net.netfilter.nf_conntrack_tcp_timeout_close_wait = 10
net.netfilter.nf_conntrack_tcp_timeout_last_ack = 10
net.netfilter.nf_conntrack_tcp_timeout_time_wait = 10
net.netfilter.nf_conntrack_tcp_timeout_close = 5
net.netfilter.nf_conntrack_udp_timeout = 10
net.netfilter.nf_conntrack_udp_timeout_stream = 60
# buckets = max/4：实测平均链长 1.3，无需再放大
net.netfilter.nf_conntrack_buckets = 16384
# ---- USB 存储写入调优：脏页按字节限额平滑回写（SMB/qB 写盘不卡顿） ----
vm.dirty_background_bytes = 16777216
vm.dirty_bytes = 67108864
vm.dirty_writeback_centisecs = 500
vm.dirty_expire_centisecs = 3000
PKTTUNE

# 3.6c 覆盖上游 11-nf-conntrack.conf：ponwrt 自带文件写死 established=7440/
#     udp=60/stream=180，加载顺序在 92 号之后（实机验证），会把 92 的
#     PCDN 压缩值盖回去。用 files/ 覆盖同路径（files/ 晚于包文件落盘），
#     保留上游 acct/checksum/helper 行为，仅改超时口径与 92 一致。
cat > "$OVL/etc/sysctl.d/11-nf-conntrack.conf" <<'CT11'
# 覆盖上游默认（PBS05 ponwrt）：超时口径对齐 92-packet-tuning（PCDN 模板）
net.netfilter.nf_conntrack_acct=1
net.netfilter.nf_conntrack_checksum=0
net.netfilter.nf_conntrack_tcp_timeout_established=1800
net.netfilter.nf_conntrack_udp_timeout=10
net.netfilter.nf_conntrack_udp_timeout_stream=60
net.netfilter.nf_conntrack_helper=1
CT11

# 3.6c CPU governor 默认 performance：A53 常开转发场景免空闲降频抖动
#     （LuCI cpufreq 页可改回；与 NPU 卸载不冲突——卸载流量不进 CPU）
cat > "$OVL/etc/uci-defaults/91-cpu-governor" <<'CPUGOV'
#!/bin/sh
for gov in /sys/devices/system/cpu/cpufreq/policy*/scaling_governor; do
  [ -f "$gov" ] && [ -w "$gov" ] && echo performance > "$gov" 2>/dev/null
done
exit 0
CPUGOV

# 3.6d PPE bind rate 阈值调低到 2 pps（960 号补丁同步改内核默认 30→2）：
#     大量短连接/高并发下，30 pps 门槛还没绑定流就结束了；2 pps 配合 64K 大表
#     能把软转发占比和 CPU 压到更低。读写接口来自上游 928 号补丁
#     （ppe/bind_rate debugfs，格式 "l2b l3"）。PPE 节点由内建 airoha-eth
#     驱动开机创建，可能晚于本脚本执行，后台重试 6 次。
cat > "$OVL/etc/uci-defaults/96-ppe-bind-rate" <<'PPRATE'
#!/bin/sh
( for i in 1 2 3 4 5 6; do
    [ -d /sys/kernel/debug ] || mount -t debugfs debugfs /sys/kernel/debug 2>/dev/null
    f=/sys/kernel/debug/ppe/bind_rate
    [ -w "$f" ] && { echo "2 2" > "$f"; exit 0; }
    sleep 5
  done ) &
exit 0
PPRATE

# 3.6e 卸载调优 sysctl / conntrack hashsize / 开机兜底（移植自 Offload-Tuned）：
#     99-offload.conf 用更高优先级覆盖前面的 UDP 超时（180s 让高并发流来得及
#     绑定），hashsize 16384 与 buckets 16384 配套；offload-tune 开机再写一次
#     bind_rate 并 reload sysctl，防止 PPE 节点晚起导致 uci-defaults 扑空。
cat > "$OVL/etc/sysctl.d/99-offload.conf" <<'OFFSYS'
net.core.netdev_max_backlog = 8192
net.netfilter.nf_conntrack_max = 65536
net.netfilter.nf_conntrack_udp_timeout = 180
net.netfilter.nf_conntrack_udp_timeout_stream = 180
net.netfilter.nf_conntrack_tcp_timeout_established = 3600
OFFSYS
mkdir -p "$OVL/etc/modprobe.d" "$OVL/etc/init.d"
echo 'options nf_conntrack hashsize=16384' > "$OVL/etc/modprobe.d/nf_conntrack.conf"
cat > "$OVL/etc/init.d/offload-tune" <<'OFFLOAD'
#!/bin/sh /etc/rc.common
START=95
start() {
	[ -e /sys/kernel/debug ] || mount -t debugfs debugfs /sys/kernel/debug 2>/dev/null
	if [ -e /sys/kernel/debug/ppe/bind_rate ]; then
		echo "2 2" > /sys/kernel/debug/ppe/bind_rate
	fi
	sysctl -p /etc/sysctl.d/99-offload.conf >/dev/null 2>&1
}
OFFLOAD
chmod +x "$OVL/etc/init.d/offload-tune"
echo "卸载调优 overlay 已就位（99-offload / nf_conntrack.conf / offload-tune）"

# 3.1 登录密码 root（MD5-crypt，失败时用等价的固定 hash 兜底）
ROOT_HASH="$(openssl passwd -1 -salt airoha root 2>/dev/null || true)"
[ -n "$ROOT_HASH" ] || ROOT_HASH='$1$airoha$lzq0xSV6pJiFfzc/JwIoc0'
cat > "$OVL/etc/shadow" <<SHADOW
root:${ROOT_HASH}:0:0:99999:7:::
daemon:*:0:0:99999:7:::
ftp:*:0:0:99999:7:::
network:*:0:0:99999:7:::
nobody:*:0:0:99999:7:::
ntp:*:0:0:99999:7:::
SHADOW

# 3.2 登录 IP 192.168.2.1 —— 已移入 config_generate（clone 段 patch）：
#     出厂默认直接生成在固件 /etc/config/network 里，不再用 uci-defaults；
#     保留配置升级时用户改过的 LAN IP 不会被覆盖回默认。

# 3.3 WiFi：hg5585f 系列与 HM2004-DU，SSID 以机型命名(HG5585F-CT / HM2004-DU ...)，密码八个 8
#     不是 hg5585f/hm2004 的机型(如 xg-040g 系列)则跳过
case "$MODEL" in
  *hg5585f*|*hm2004-du|*zn515xg-d|*w1700k*|*an4475-g2|*valyrian)
    SSID="$(printf '%s' "$MODEL" | sed 's/^h3c_hm2004-du$/HM2004-DU/' | tr '[:lower:]' '[:upper:]')"
cat > "$OVL/etc/uci-defaults/99-wifi" <<'WIFI'
#!/bin/sh
SSID='__SSID__'
[ -s /etc/config/wireless ] || wifi config >/dev/null 2>&1
# 监管域固定 CN（默认 00/US 会让 5G 高信道不可用、EIRP 受限），并解除 radio 禁用
for d in $(uci -q show wireless | sed -n 's/^wireless\.\([^.=]*\)=wifi-device/\1/p'); do
  uci -q set "wireless.$d.country=CN"
  uci -q set "wireless.$d.disabled=0"
done
for s in $(uci -q show wireless | sed -n 's/^wireless\.\([^.=]*\)=wifi-iface/\1/p'); do
  uci -q set "wireless.$s.ssid=$SSID"
  uci -q set "wireless.$s.encryption=psk2"
  uci -q set "wireless.$s.key=88888888"
  uci -q delete "wireless.$s.disabled"
done
if ! uci -q show wireless | grep -q '=wifi-iface'; then
  cat >> /etc/config/wireless <<'UCIWIFI'
config wifi-device 'radio0'
  option type 'mac80211'
  option disabled '0'
config wifi-iface 'default_radio0'
  option device 'radio0'
  option network 'lan'
  option mode 'ap'
  option ssid '__SSID__'
  option encryption 'psk2'
  option key '88888888'
UCIWIFI
fi
uci -q commit wireless
exit 0
WIFI
    sed -i "s/__SSID__/${SSID}/g" "$OVL/etc/uci-defaults/99-wifi"
    ;;
esac
# 3.4 默认简体中文 + 默认主题 Argon —— 已由 3.0.1 静态配置文件化
#     （files/etc/config/luci，首启即终态）；Argon 包自带 30- 迁移脚本
#     的写入值与静态文件一致（mediaurlbase=argon），即使后 commit 也幂等，
#     原 99-lang-theme / 30_luci-theme-argon 两个脚本删除，race 根除。
# 3.5 远程访问：ddnsto 已移除（2026-11-30），不再生成 99-ddnsto。

chmod +x "$OVL/etc/uci-defaults/"*
endg

# ---------------------------------------------------------------
# 5) 预置源码包：tools/mkimage 与 uboot-envtools 需要 u-boot 源码，
#    部分上游老站响应很慢，优先直取官方源，失败时回退到项目 GitHub 镜像并重算校验值
# ---------------------------------------------------------------
group "预置 u-boot / openssl 源码"
mkdir -p dl
UB="dl/u-boot-2026.10.tar.bz2"
if ! curl -fL --connect-timeout 15 --max-time 180 --retry 1 \
      "https://git.u-boot-project.org/u-boot/u-boot/-/releases/v2026.10/downloads/u-boot-2026.10.tar.bz2" \
      -o "$UB"; then
  TMP="$(mktemp -d)"
  curl -fL --retry 3 -o "$TMP/src.tar.gz" \
    "https://github.com/u-boot/u-boot/archive/refs/tags/v2026.10.tar.gz"
  TOP="$(tar -tzf "$TMP/src.tar.gz" | head -1 | cut -d/ -f1)"
  tar -xzf "$TMP/src.tar.gz" -C "$TMP"
  tar -cjf "$UB" -C "$TMP" "$TOP"
  rm -rf "$TMP"
fi
UB_HASH="$(sha256sum "$UB" | cut -d' ' -f1)"
sed -i -E "s/^PKG_HASH:=.*/PKG_HASH:=${UB_HASH}/" \
  tools/mkimage/Makefile package/boot/uboot-tools/Makefile
echo "u-boot hash: ${UB_HASH}"

if [ ! -f dl/openssl-3.5.9.tar.gz ]; then
  curl -fL --retry 3 -o dl/openssl-3.5.9.tar.gz \
    https://github.com/openssl/openssl/releases/download/openssl-3.5.9/openssl-3.5.9.tar.gz
fi
echo "openssl hash: $(sha256sum dl/openssl-3.5.9.tar.gz | cut -d' ' -f1)"
endg

# ---------------------------------------------------------------
# 5b) 机型配置移植（an7581-Mos）：XG-140G-MD 独立 DTS/profile + SUPPORTED_DEVICES
# ---------------------------------------------------------------
# XG-140G-MD：与 XG-040G-MD 同主板；生成独立 DTS 只改 model/兼容字串，
# compatible 仍以 nokia,xg-040g-md-ubi 为首，保留原有 network/PON/升级
# board_name 映射，同时让 LuCI/ubus 显示 XG-140G-MD 而不是 XG-040G-MD。
if [ "$MODEL" = "xg-140g-md" ]; then
  MK140="target/linux/airoha/image/an7581.mk"
  DTS140="target/linux/airoha/dts/an7581-nokia_xg-140g-md-ubi.dts"
  SRC_DTS140="target/linux/airoha/dts/an7581-nokia_xg-040g-md-ubi.dts"
  [ -f "$MK140" ] || { echo "::error::缺少 AN7581 image 定义: $MK140"; exit 1; }
  [ -f "$SRC_DTS140" ] || { echo "::error::缺少 040G-MD DTS: $SRC_DTS140"; exit 1; }
  if [ ! -f "$DTS140" ]; then
    cp "$SRC_DTS140" "$DTS140"
    sed -i 's|model = "Nokia XG-040G-MD (UBI)";|model = "Nokia XG-140G-MD (UBI)";|; s|compatible = "nokia,xg-040g-md-ubi", "airoha,an7581",|compatible = "nokia,xg-140g-md-ubi", "nokia,xg-040g-md-ubi", "airoha,an7581",|' "$DTS140"
  fi
  grep -q 'model = "Nokia XG-140G-MD (UBI)";' "$DTS140" || {
    echo "::error::XG-140G-MD DTS model 生成失败"; exit 1; }
  grep -q 'nokia,xg-140g-md-ubi' "$DTS140" || {
    echo "::error::XG-140G-MD DTS compatible 生成失败"; exit 1; }
  if ! grep -q '^define Device/nokia_xg-140g-md-ubi$' "$MK140"; then
    cat >> "$MK140" <<'XG140'
define Device/nokia_xg-140g-md-ubi
  $(call Device/nokia_xg-040g-md-common)
  DEVICE_MODEL := XG-140G-MD
  DEVICE_VARIANT := (UBI)
  DEVICE_DTS := an7581-nokia_xg-140g-md-ubi
  SUPPORTED_DEVICES += nokia,xg-140g-md-ubi nokia,xg-040g-md-ubi nokia,xg-040g-md-ubi-usb-sfp
  $(call Device/nokia_xg-040g-md-ubi-images)
endef
TARGET_DEVICES += nokia_xg-140g-md-ubi
XG140
  fi
  grep -q '^define Device/nokia_xg-140g-md-ubi$' "$MK140" || {
    echo "::error::XG-140G-MD profile 生成失败"; exit 1; }
  echo "XG-140G-MD 独立 DTS/profile 已生成（显示 140G，board_name 仍兼容 040G）"
fi

# sysupgrade 元数据兼容修复：补全 image SUPPORTED_DEVICES（只补缺失项、幂等）
if [ "$SUBTARGET" = "an7581" ] && [ -f "$REPO/scripts/patch-supported-devices.py" ]; then
  group "补全 image supported_devices（恢复系统内保留配置升级）"
  MK1="target/linux/airoha/image/an7581.mk"
  [ -f "$MK1" ] || { echo "::error::缺少 airoha image 定义文件"; exit 1; }
  python3 "$REPO/scripts/patch-supported-devices.py" "$MK1" --formal
  endg
fi

# ---------------------------------------------------------------
# 6) .config
# ---------------------------------------------------------------
group "生成 .config ($SUBTARGET / $PROFILE)"
# ccache 选项默认带可见性条件（bool "Use ccache" if DEVEL），DEVEL 未开时
# kconfig 视为不可见符号，defconfig 会把它重置回默认值 n，种子里写 y 也无效。
# 这里去掉该条件，让 CONFIG_CCACHE=y 真正生效；不影响其他开发选项。
sed -i 's/^\([[:space:]]*\)bool "Use ccache" if DEVEL$/\1bool "Use ccache"/' config/Config-devel.in
grep -q 'bool "Use ccache"$' config/Config-devel.in || {
  echo "::error::改写 ccache 可见性失败，config/Config-devel.in 结构可能已变"
  exit 1
}
# 单设备模式：设备是 "Target Profile" choice 的成员，符号格式为
#   CONFIG_TARGET_<board>_<subtarget>_DEVICE_<dev>=y
# 这里 board/subtarget = airoha/an7581，dev 即 profile。
# 选中后 CONFIG_TARGET_PROFILE 会自动 default 成 "DEVICE_<dev>"，
# 设备的 DEVICE_PACKAGES（WiFi 驱动、fitblk 等）也随之进入 rootfs。
{
  echo "CONFIG_TARGET_airoha=y"
  echo "CONFIG_TARGET_airoha_${SUBTARGET}=y"
  echo 'CONFIG_TARGET_BOARD="airoha"'
  echo "CONFIG_TARGET_SUBTARGET=\"${SUBTARGET}\""
  echo "CONFIG_TARGET_ROOTFS_SQUASHFS=y"
  cat "$SEED"
  echo "CONFIG_TARGET_airoha_${SUBTARGET}_DEVICE_${PROFILE}=y"
} > .config

# en7523 是 32bit ARM，kmod-tcp-bbr 里的 tcp_bbr.ko 使用裸 64bit 除法，
# GCC 会生成 __aeabi_uldivmod 调用；32bit ARM 内核不导出该符号，modpost 报
# "__aeabi_uldivmod [net/ipv4/tcp_bbr.ko] undefined" 直接失败。
# 该评估板不依赖 BBR，显式关掉该包（seed.config 里是全局 =y）。
if [ "$SUBTARGET" = "en7523" ]; then
  echo '# CONFIG_PACKAGE_kmod-tcp-bbr is not set' >> .config
fi

# 机型合法性兜底：profile 必须在当前源码的 image makefile 中真实存在。
# 这一步替代硬编码机型白名单，使 pbs05/ponwrt 全量设备都能被工作流覆盖。
IMGMK="target/linux/airoha/image/${SUBTARGET}.mk"
[ -f "$IMGMK" ] || { echo "::error::找不到 image 定义: $IMGMK"; exit 1; }
grep -qE "^TARGET_DEVICES \+= ${PROFILE}$" "$IMGMK" || {
  echo "::error::源码中不存在设备 profile: ${SUBTARGET} / ${PROFILE}"
  grep -E '^TARGET_DEVICES \+=' "$IMGMK" | head -40 || true
  exit 1
}
echo "profile 校验通过: ${SUBTARGET} / ${PROFILE}"

# ---------------------------------------------------------------
# 6b) PPE FOE DRAM 大表依赖 CMA 16MB（移植自 Offload-Tuned）：
#     7583 DRAM 表 64K + 7581 32K 需要连续 DMA 内存，CMA 是硬依赖。
#     片段必须写全：只开 CONFIG_CMA=y 会让 CMA_DEBUGFS/CMA_SYSFS 变 NEW 符号，
#     只写 CMA_SIZE_SEL_MBYTES 又会让 choice 其余分支变 NEW；非交互 syncconfig
#     遇到 NEW 直接退出。964 桥层 RCU 查询需要 CONFIG_BRIDGE=y。
# ---------------------------------------------------------------
if [ "$SUBTARGET" != "en7523" ]; then
  KCFG="$SRC/target/linux/airoha/$SUBTARGET/config-6.18"
  [ -f "$KCFG" ] || { echo "::error::找不到内核配置 $KCFG"; exit 1; }
  if ! grep -q '^CONFIG_CMA=y$' "$KCFG"; then
    cat >> "$KCFG" <<'KCONF'

CONFIG_CMA=y
CONFIG_DMA_CMA=y
CONFIG_CMA_SIZE_MBYTES=16
CONFIG_CMA_SIZE_SEL_MBYTES=y
# CONFIG_CMA_SIZE_SEL_PERCENTAGE is not set
# CONFIG_CMA_SIZE_SEL_MIN is not set
# CONFIG_CMA_SIZE_SEL_MAX is not set
CONFIG_CMA_ALIGNMENT=8
CONFIG_CMA_AREAS=7
# CONFIG_CMA_DEBUGFS is not set
# CONFIG_CMA_SYSFS is not set
KCONF
  fi
  if ! grep -q '^CONFIG_BRIDGE=y$' "$KCFG"; then
    echo 'CONFIG_BRIDGE=y' >> "$KCFG"
  fi
  for k in CONFIG_CMA=y CONFIG_DMA_CMA=y CONFIG_CMA_SIZE_MBYTES=16 \
           CONFIG_CMA_SIZE_SEL_MBYTES=y CONFIG_CMA_ALIGNMENT=8 \
           '# CONFIG_CMA_SIZE_SEL_PERCENTAGE is not set' \
           '# CONFIG_CMA_DEBUGFS is not set' '# CONFIG_CMA_SYSFS is not set' \
           CONFIG_BRIDGE=y; do
    grep -Fq -- "$k" "$KCFG" || { echo "::error::内核配置缺少 $k"; exit 1; }
  done
  echo "内核配置 CMA 16MB + CONFIG_BRIDGE=y 已就位（$SUBTARGET）"
else
  echo "en7523：跳过 AN758x CMA/桥接调优内核片段"
  KCFG="$SRC/target/linux/airoha/en7523/config-6.18"
  [ -f "$KCFG" ] || { echo "::error::找不到 en7523 内核配置 $KCFG"; exit 1; }
  # en7523 的 config-6.18 是旧基线，比 an7581/an7583 少一批符号声明。新内核
  # （6.18.60+）给这些符号加了 prompt，非交互 syncconfig 遇到
  # "(XXX) [N/m/y/?] (NEW)" 会直接 Error 1 —— 已逐个复现 TCP_CONG_BBR1 /
  # MTD_NAND_ECC_MEDIATEK / PHY_AIROHA_AN7583_PCIE，补一个冒一个。
  # 根治：以两个兄弟 subtarget 的 config 为参照，把 en7523 缺失的符号统一
  # 补 not set（保持内核默认）；真正需要的符号由 Kconfig select 自动打开，
  # 不受声明值影响。内核再升级时只要兄弟 config 更新，这里自动同步。
  python3 - "$KCFG" "$SRC/target/linux/airoha/an7583/config-6.18" \
    "$SRC/target/linux/airoha/an7581/config-6.18" <<'PYEOF'
import sys, re
kcfg, ref3, ref1 = sys.argv[1:4]
def vals(fn):
    d = {}
    try:
        for line in open(fn, encoding='utf-8', errors='replace'):
            m = re.match(r'^(?:# )?CONFIG_([A-Za-z0-9_]+)\b(?:=(.*))?', line.rstrip('\n'))
            if not m:
                continue
            name, v = m.group(1), m.group(2)
            if line.startswith('# '):
                d[name] = None
            else:
                d[name] = v if v is not None else ''
    except FileNotFoundError:
        pass
    return d
en = vals(kcfg)
r3, r1 = vals(ref3), vals(ref1)
missing = sorted((set(r3) | set(r1)) - set(en))
def nonbool(s):
    for d in (r3, r1):
        v = d.get(s)
        if v is not None and v not in ('y', 'm', 'n', ''):
            return True
    return False
# 非布尔符号不能写 "not set"：syncconfig 会warning "symbol value 'n' invalid"
# 并把它当成未赋值，进而报 (NEW) 退出。arm64 兄弟 config 的数值不能照抄到
# 32bit arm（如 ARCH_MMAP_RND_BITS=18 超过 arm32 上限 16），这里用 arm32
# 安全值；无 prompt 的 int/hex/string 直接不写，让 Kconfig 自己取默认值。
fixed = {
    'ARCH_FORCE_MAX_ORDER': '10',
    'ARCH_MMAP_RND_BITS': '8',
    'SERIAL_8250_NR_UARTS': '5',
    'SERIAL_8250_RUNTIME_UARTS': '5',
    'THERMAL_EMERGENCY_POWEROFF_DELAY_MS': '0',
}
lines = []
skipped = []
for s in missing:
    if nonbool(s):
        if s in fixed:
            lines.append('CONFIG_%s=%s\n' % (s, fixed[s]))
        else:
            skipped.append(s)
    else:
        lines.append('# CONFIG_%s is not set\n' % s)
if lines:
    with open(kcfg, 'a', encoding='utf-8', newline='\n') as f:
        f.write('\n# === auto-synced: fill missing symbol decls to avoid syncconfig NEW (scripts/prepare.sh) ===\n')
        f.writelines(lines)
print('en7523: 自动补齐 %d 个符号声明（跳过 %d 个非布尔符号，整数用 arm32 安全值）' % (len(lines), len(skipped)))
PYEOF
  # 确认历史报错符号均已声明，避免回归
  for k in TCP_CONG_BBR1 MTD_NAND_ECC_MEDIATEK PHY_AIROHA_AN7583_PCIE; do
    grep -q "$k" "$KCFG" || { echo "::error::en7523 内核配置仍缺 $k 声明"; exit 1; }
  done
fi


# QFirehose was explicitly requested for HG5585F CT; keep it model-scoped
# so the XG-040G-MD image does not gain an unnecessary flashing utility.
if [[ "$MODEL" == *"hg5585f-ct"* ]]; then
  cat >> .config <<'QFIREHOSE'
CONFIG_PACKAGE_qmodem_INCLUDE_ADD_QFIREHOSE_SUPPORT=y
CONFIG_PACKAGE_qfirehose=y
QFIREHOSE
fi
make defconfig

# ccache 是构建加速项，未生效不阻塞出固件，但要显式告警
if grep -q "^CONFIG_CCACHE=y$" .config; then
  echo "ccache: 已启用"
else
  echo "::warning::CONFIG_CCACHE 未生效，本次构建不会写编译缓存"
fi

# 断言机型设备符号确实被选中，避免编错设备白跑几小时
if ! grep -q "^CONFIG_TARGET_airoha_${SUBTARGET}_DEVICE_${PROFILE}=y$" .config; then
  echo "::error::机型设备未选中: ${SUBTARGET} / ${PROFILE}"
  echo "--- .config 中实际选中的设备符号 ---"
  grep -E "^CONFIG_TARGET_.*_DEVICE_.*=y$" .config | head -20 || true
  echo "--- 含 ${PROFILE} 的所有行 ---"
  grep -n "$PROFILE" .config | head -20 || true
  exit 1
fi
echo "已选设备: $(grep -E '^CONFIG_TARGET_.*_DEVICE_.*=y$' .config | tr '\n' ' ')"
grep -E "^CONFIG_TARGET_PROFILE=" .config || true

# 关闭设备独立 bootloader / ATF / 外部交叉工具链包。
# 这些包产出的是单独烧录的 bootloader artifact，不属于 sysupgrade 固件；
# 且其源码托管在自托管 GitLab（arm / u-boot 域），CI 环境不稳定。
# 依据各设备 image 定义：本工作流仅需要 sysupgrade 固件，不依赖独立 bootloader artifacts。
KEYS="$(grep -E '^CONFIG_PACKAGE_(u-boot-|trusted-firmware-a-|arm-gnu-toolchain)[^=]*=y$' .config | sed 's/=y$//' || true)"
for k in $KEYS; do
  sed -i "s|^${k}=y|# ${k} is not set|" .config
done

# IPK/opkg 与上游 APK 的文件覆盖差异：6.18 内核下 kmod-nft-bridge 与
# kmod-nf-conntrack-bridge 都打包了 nf_conntrack_bridge.ko。上游默认 APK 允许
# 覆盖，opkg 的 check_data_file_clashes 会直接让两个包都安装失败
# （kmod-nft-bridge + luci-app-onu 一起报 Cannot install）。
#
# 旧做法（已废弃，2026-11-30）：直接关掉 kmod-nf-conntrack-bridge。
# 但 naoki66/OpenWrt_ONU_CONFIG 的 luci-app-onu 的 LUCI_DEPENDS 明确含
# +kmod-nf-conntrack-bridge（bridge flowtable 硬件卸载必需），关掉后
# opkg 报 "cannot find dependency kmod-nf-conntrack-bridge for luci-app-onu"，
# luci-app-onu / luci-i18n-onu-zh-cn 安装失败，package/install 阶段 make Error 255。
#
# 新做法：两个包都保留（满足 onu 依赖链），只从 kmod-nft-bridge 的模块列表
# 里剔除重复的 nf_conntrack_bridge.ko —— 该 .ko 由 kmod-nf-conntrack-bridge
# 提供，功能完全一致，不再发生 opkg 文件冲突。
# include/netfilter.mk 中该模块通过 nf_add 挂到 NFT_BRIDGE；把这条 nf_add
# 注释掉即可（保留 CONFIG_NF_CONNTRACK_BRIDGE 的 KCONFIG，不影响 nft-bridge 本体）。
NFMK="$SRC/include/netfilter.mk"
# luci-app-onu 的 LUCI_DEPENDS 含 +kmod-nf-conntrack-bridge，defconfig 一定会把它
# 带成 =y（旧代码正是在这里把它关掉才导致依赖断裂）。这里必须保留它。
if [ "$SUBTARGET" != "en7523" ]; then
  grep -q '^CONFIG_PACKAGE_kmod-nf-conntrack-bridge=y$' .config || {
    echo "::error::kmod-nf-conntrack-bridge 未被选中，luci-app-onu 依赖将断裂；请检查 seed.config/feeds"; exit 1; }
fi
if grep -q '^CONFIG_PACKAGE_kmod-nft-bridge=y$' .config; then
  echo ">>> IPK 冲突规避：从 kmod-nft-bridge 模块列表剔除 nf_conntrack_bridge.ko（保留 kmod-nf-conntrack-bridge 满足 luci-app-onu）"
  if grep -qE 'nf_add,NFT_BRIDGE,CONFIG_NF_CONNTRACK_BRIDGE,.*nf_conntrack_bridge' "$NFMK"; then
    sed -i -E 's|^(\$\(eval \$\(if \$\(NF_KMOD\),\$\(call nf_add,NFT_BRIDGE,CONFIG_NF_CONNTRACK_BRIDGE,)|# \1|' "$NFMK"
  fi
  grep -qE '^[^#]*nf_add,NFT_BRIDGE,CONFIG_NF_CONNTRACK_BRIDGE,.*nf_conntrack_bridge' "$NFMK" && {
    echo "::error::nf_conntrack_bridge 从 kmod-nft-bridge 剔除失败，opkg 仍会文件冲突"; exit 1; }
else
  echo ">>> kmod-nft-bridge 未选中，无需剔除 nf_conntrack_bridge"
fi

# ---------------------------------------------------------------------------
# 补 include/image-commands.mk 缺失的 Build/gzip
#
# pbs05/ponwrt 的 include/image-commands.mk 相比 OpenWrt 上游**漏了一个
# define Build/gzip**（上游在 Build/libdeflate-gzip 与 Build/gzip-filename
# 之间，ponwrt 直接从 libdeflate-gzip 跳到了 gzip-filename）。实测对比两版文件，
# 「上游有而 ponwrt 没有」的 Build/* 定义恰好只有 gzip 这一个：
#   comm -23 <(grep -oE '^define Build/[a-z-]+' 官方) <(同 ponwrt)  ->  gzip
#
# 而 airoha 的镜像规则会用到它，于是 image 阶段直接报错、整个 target/linux
# install 返回 Error 2：
#   Makefile:36: *** Missing Build/gzip.  Stop.
#   make[5]: *** [Makefile:15: install] Error 2
#   ERROR: target/linux failed to build.
# 受影响机型（run 50929157272 / 50930448533 / 50931971376）：
#   xg-140g-mf / xg-040g-tf / znxt_zn515xg-d / fiberhome_hg5585f-*（4 个）
# 而同一批里的 fiberhome_hg5382a、nokia_*、gemtek_* 等 18 个机型是成功的，
# 说明只有命中该镜像规则的设备会踩到。
#
# 补法与上游完全一致（gzip -9n 后原子替换），幂等：已存在则不重复写。
ICMD="$SRC/include/image-commands.mk"
if [ -f "$ICMD" ] && ! grep -qE '^define Build/gzip$' "$ICMD"; then
  if cat >> "$ICMD" <<'GZEOF'

# [glowrt] 上游 ponwrt 漏掉的 Build/gzip（OpenWrt 官方 image-commands.mk 有）。
# airoha 部分设备的镜像规则引用 | gzip，缺失时报
#   Makefile:36: *** Missing Build/gzip.  Stop.
define Build/gzip
	$(STAGING_DIR_HOST)/bin/gzip -f -9n -c $@ $(1) > $@.new
	@mv $@.new $@
endef
GZEOF
  then
    echo ">>> 已向 include/image-commands.mk 补入缺失的 Build/gzip"
  else
    echo "::error::补入 Build/gzip 失败（$ICMD 不可写）"; exit 1
  fi
else
  echo ">>> include/image-commands.mk 已含 Build/gzip，跳过"
fi

# AN7581/AN7583 的部分设备声明了首次烧录用 BL31/U-Boot/chainload 独立产物。
# 本工作流只发布 sysupgrade.itb，且上面已关闭对应 bootloader/ATF 包；
# 移除该临时源码树中的独立 ARTIFACT 规则，避免无关的 fiptool 产物步骤失败：
#   - AN7581: airoha_an7581-evb-multievb / nokia_valyrian 的 preloader/fip 需
#     staging_dir/host/bin/fiptool（host tool 未构建 → Error 127）；
#     gemtek_w1700k-ubi 的 chainload-uboot.itb 依赖 an7581_gemtek_w1700k-u-boot.bin。
#   - AN7583: XG-040G-MF UBI 的 BL31/U-Boot 独立产物同理。
case "$SUBTARGET" in
  an7581|an7583)
    MK="target/linux/airoha/image/${SUBTARGET}.mk"
    [ -f "$MK" ] || { echo "::error::缺少 ${SUBTARGET} image 定义: $MK"; exit 1; }
    if [ "$SUBTARGET" = "an7583" ]; then
      grep -q '^define Device/nokia_xg-040g-mf-ubi$' "$MK" || {
        echo "::error::上游未找到 XG-040G-MF UBI profile，停止构建"
        exit 1
      }
    fi
    sed -i -E '/^[[:space:]]*ARTIFACT/d' "$MK"
    if grep -qE '^[[:space:]]*ARTIFACT' "$MK"; then
      echo "::error::${SUBTARGET} 独立 ARTIFACT 规则未能全部移除"
      exit 1
    fi
    echo "${SUBTARGET}: 已保留 sysupgrade.itb，跳过独立 bootloader artifacts"
    ;;
esac

# ---------------------------------------------------------------
# sysupgrade 元数据兼容修复：补全 image SUPPORTED_DEVICES
# ---------------------------------------------------------------
group "补全 image supported_devices（恢复系统内保留配置升级）"
# fwtool_check_image（an7581/an7583 subtarget 均 REQUIRE_IMAGE_METADATA=1）
# 用板子 DTS compatible（/tmp/sysinfo/board_name）比对镜像 metadata 的
# supported_devices。上游定义与之错位：
#   - fiberhome/nokia 各变体交叉写了对方的名字（不含自身 compatible）
#   - h3c_hm2004-du 与 an7583 的 mf/mf-ubi 完全未定义 SUPPORTED_DEVICES
#     （append-metadata 因条件为假不写 metadata）
# 结果：系统内（LuCI/sysupgrade）升级一律报
#   「Device not supported by this image」/「Image metadata not present」
# 被拒，只能走 U-Boot/recovery 引导刷写。补全后系统内保留配置升级恢复。
MK1="target/linux/airoha/image/an7581.mk"
MK2="target/linux/airoha/image/an7583.mk"
[ -f "$MK1" ] && [ -f "$MK2" ] || { echo "::error::缺少 airoha image 定义文件"; exit 1; }
sed -i \
  -e 's|^  SUPPORTED_DEVICES += fiberhome,hg5585f-ct-usb-sfp$|&\n  SUPPORTED_DEVICES += fiberhome,hg5585f-ct|' \
  -e 's|^  SUPPORTED_DEVICES += fiberhome,hg5585f-ct$|&\n  SUPPORTED_DEVICES += fiberhome,hg5585f-ct-usb-sfp|' \
  -e 's|^  SUPPORTED_DEVICES += fiberhome,hg5585f-cu-usb-sfp$|&\n  SUPPORTED_DEVICES += fiberhome,hg5585f-cu|' \
  -e 's|^  SUPPORTED_DEVICES += fiberhome,hg5585f-cu$|&\n  SUPPORTED_DEVICES += fiberhome,hg5585f-cu-usb-sfp|' \
  -e 's|^  SUPPORTED_DEVICES += nokia,xg-040g-md-ubi-usb-sfp$|&\n  SUPPORTED_DEVICES += nokia,xg-040g-md-ubi|' \
  -e 's|^  SUPPORTED_DEVICES += nokia,xg-040g-md-ubi$|&\n  SUPPORTED_DEVICES += nokia,xg-040g-md-ubi-usb-sfp|' \
  -e 's|^  DEVICE_DTS := an7581-h3c-hm2004-du$|&\n  SUPPORTED_DEVICES += h3c,hm2004-du|' \
  "$MK1"
sed -i \
  -e 's|^  DEVICE_DTS := an7583-nokia_xg-040g-mf-ubi$|&\n  SUPPORTED_DEVICES += nokia,xg-040g-mf-ubi|' \
  -e 's|^  DEVICE_DTS := an7583-nokia_xg-040g-mf$|&\n  SUPPORTED_DEVICES += nokia,xg-040g-mf|' \
  "$MK2"
for dev in fiberhome,hg5585f-ct fiberhome,hg5585f-ct-usb-sfp \
           fiberhome,hg5585f-cu fiberhome,hg5585f-cu-usb-sfp \
           nokia,xg-040g-md-ubi nokia,xg-040g-md-ubi-usb-sfp \
           h3c,hm2004-du; do
  grep -q "^  SUPPORTED_DEVICES += ${dev}\$" "$MK1" || {
    echo "::error::AN7581 supported_devices 补全失败: ${dev}"; exit 1
  }
done
for dev in nokia,xg-040g-mf nokia,xg-040g-mf-ubi; do
  grep -q "^  SUPPORTED_DEVICES += ${dev}\$" "$MK2" || {
    echo "::error::AN7583 supported_devices 补全失败: ${dev}"; exit 1
  }
done
if [ "$MODEL" = "xg-140g-tf" ]; then
  grep -q '^  SUPPORTED_DEVICES += nokia,xg-140g-tf-ubi$' "$MK1" || {
    echo "::error::XG-140G-TF supported_devices 缺失"; exit 1; }
fi
if [ "$MODEL" = "xg-140g-mf" ]; then
  grep -q '^  SUPPORTED_DEVICES += nokia,xg-140g-mf-ubi$' "$MK2" || {
    echo "::error::XG-140G-MF supported_devices 缺失"; exit 1; }
fi
echo "supported_devices 补全完成（含新增 140G 变体按需校验）"
endg

# 严格校验：用户要求的包必须全部入选
# en7523 是评估板，没有 AN758x PON 硬件，跳过 PON 专属包断言。
PON_REQUIRED="luci-app-onu luci-app-pon-status airoha-ponctl airoha-pond airoha-pon-debug"
BBR_REQUIRED="kmod-tcp-bbr"
if [ "$SUBTARGET" = "en7523" ]; then
  PON_REQUIRED=""
  BBR_REQUIRED=""
fi
for p in $PON_REQUIRED \
         luci-app-airoha-npu luci-app-qmodem-next qmodem sms-forwarder-next \
         luci-app-passwall xray-core luci-app-cpufreq \
         zoneinfo-core zoneinfo-asia \
         luci-theme-argon luci-i18n-base-zh-cn \
         usb-modeswitch kmod-usb-net-qmi-wwan chat comgt \
         kmod-usb-serial-sierrawireless kmod-mtk-t7xx \
         autocore kmod-crypto-hw-eip93 kmod-cryptodev openssl-util \
         libopenssl-devcrypto ${BBR_REQUIRED-kmod-tcp-bbr} \
         luci-app-ontoneshot luci-app-wol luci-i18n-wol-zh-cn \
         ksmbd-server luci-app-ksmbd ksmbd-hotplug block-mount blockd \
         kmod-usb-storage kmod-usb-storage-uas kmod-scsi-core \
         kmod-fs-exfat kmod-fs-ext4 ntfs3-mount \
         smartdns luci-app-smartdns luci-i18n-smartdns-zh-cn \
         luci-app-upnp luci-i18n-upnp-zh-cn \
         luci-app-nlbwmon luci-i18n-nlbwmon-zh-cn \
         sqm-scripts luci-app-sqm luci-i18n-sqm-zh-cn \
         luci-compat luci-app-accesscontrol luci-i18n-accesscontrol-zh-cn \
          udpxy luci-app-udpxy luci-i18n-udpxy-zh-cn \
          adguardhome luci-app-adguardhome luci-i18n-adguardhome-zh-cn \
          appfilter kmod-oaf luci-app-oaf oaf-feature \
          jq bash iputils-arping ${EXTRA_REQUIRED_PKGS:-}; do
  if ! grep -q "^CONFIG_PACKAGE_${p}=y$" .config; then
    echo "::error::配置缺少 ${p}"
    exit 1
  fi
done
# QFirehose is mandatory for HG5585F CT only; fail early if feeds/defconfig drop it.
if [[ "$MODEL" == *"hg5585f-ct"* ]]; then
  grep -Fq "CONFIG_PACKAGE_qmodem_INCLUDE_ADD_QFIREHOSE_SUPPORT=y" .config || {
    echo "::error::HG5585F CT 缺少 QModem QFirehose 支持开关"
    exit 1
  }
  grep -Fq "CONFIG_PACKAGE_qfirehose=y" .config || {
    echo "::error::HG5585F CT 缺少 qfirehose 包"
    exit 1
  }
fi
# 反向校验：Samba4 / DLNA 已砍（2026-11-30），SMB 方案统一为 ksmbd。
# 上游 defconfig 默认选中的 Samba4 若被带回，会与 ksmbd 抢 445 端口且编译多耗 4 小时。
# block-mount / USB 存储驱动现已恢复（ksmbd 共享 U 盘的载体），不在禁令内。
if grep -Eq '^CONFIG_PACKAGE_(luci-app-samba4|samba4-libs|samba4-server|autosamba|minidlna|luci-app-minidlna|luci-app-hd-idle)=y$' .config; then
  echo "::error::Samba4/DLNA 包不应被选中（已由 ksmbd 取代），实际选中："
  grep -E '^CONFIG_PACKAGE_.*(samba|minidlna|autosamba|hd-idle)=y$' .config || true
  exit 1
fi
# 反向校验：PassWall2/sing-box 已由 PassWall+Xray 取代，若 feeds 解析后被
# 连带选中（依赖残留）则立即失败，避免 opkg 安装阶段才暴露文件冲突
if grep -Eq '^CONFIG_PACKAGE_(luci-app-passwall2|sing-box)=y$' .config; then
  echo "::error::luci-app-passwall2/sing-box 不应被选中（代理已由 PassWall+Xray 内核取代）"
  grep -E '^CONFIG_PACKAGE_.*passwall|^CONFIG_PACKAGE_sing-box' .config || true
  exit 1
fi
# 反向校验：Tailscale 不随固件出货（远程访问插件已全砍，2026-11-30）
if grep -Eq '^CONFIG_PACKAGE_(tailscale|luci-app-tailscale)=y$' .config; then
  echo "::error::tailscale 不应被选中（远程访问插件已全砍）"
  grep -E '^CONFIG_PACKAGE_.*tailscale' .config || true
  exit 1
fi
# 包管理器必须是 IPK/opkg（上游默认 APK）：USE_APK 若仍为 y，
# 输出会是 .apk 且没有 opkg，与本项目 IPK 体系不符。
if grep -q "^CONFIG_USE_APK=y$" .config; then
  echo "::error::USE_APK 仍为 y，未切到 IPK/opkg"
  exit 1
fi
grep -q "^# CONFIG_USE_APK is not set$" .config || {
  echo "::error::.config 缺少 '# CONFIG_USE_APK is not set'（IPK 开关）"
  exit 1
}
grep -q "^CONFIG_PACKAGE_opkg=y$" .config || {
  echo "::error::opkg 未被选中（USE_APK=n 时应自动 DEFAULT=y）"
  exit 1
}
# LuCI 与唯一主题 Argon 必须在位；其他主题包若被 defconfig 连带选中即失败。
for k in CONFIG_PACKAGE_luci=y CONFIG_PACKAGE_luci-theme-argon=y \
         CONFIG_LUCI_LANG_zh_Hans=y; do
  grep -q "^${k}$" .config || { echo "::error::缺少 $k"; exit 1; }
done
# 旧版 mac / Aurora 主题严禁回归（这两套是明确删掉的，不是隐式依赖）。
if grep -Eq '^CONFIG_PACKAGE_luci-theme-(mac|aurora|aurora-mod|argon-mod|material|opentmw|design|neon|myos-new|7dollar)=y$' .config; then
  echo "::error::检测到已删除的旧主题被选中："
  grep -E '^CONFIG_PACKAGE_luci-theme-.*=y$' .config || true
  exit 1
fi
# bootstrap 作为 luci-base 潜在依赖若被连带选中，仅告警（默认主题仍由
# files/etc/config/luci 写死为 argon，不影响实际外观）。
grep -q '^CONFIG_PACKAGE_luci-theme-bootstrap=y$' .config && \
  echo "::warning::luci-theme-bootstrap 被隐式选中（默认主题已写死 Argon）"
echo "包体系校验通过（IPK/opkg + LuCI + Argon 默认主题）"

# 语言开关是 HIDDEN 中文包能否被选中的前提，必须存在
if ! grep -q "^CONFIG_LUCI_LANG_zh_Hans=y$" .config; then
  echo "::error::缺少 CONFIG_LUCI_LANG_zh_Hans，中文翻译包不会生效"
  exit 1
fi
echo "关键包校验通过（含中文 / Argon 主题）"
grep -E '^CONFIG_TARGET_(BOARD|SUBTARGET|PROFILE)' .config
endg


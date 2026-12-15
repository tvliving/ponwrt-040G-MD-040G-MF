#!/usr/bin/env bash
# 下载全部源码包并编译单机型固件，产物按机型分目录收集。
set -euo pipefail

MODEL="${1:?缺少机型名}"
PROFILE="${2:?缺少 target profile}"
SUBTARGET="${3:-an7581}"
case "$SUBTARGET" in
  an7581|an7583|en7523) ;;
  *) echo "::error::不支持的 Airoha 子目标: ${SUBTARGET}"; exit 1 ;;
esac
REPO="${GITHUB_WORKSPACE:?缺少 GITHUB_WORKSPACE}"
SRC="$REPO/ponwrt"
BIN="bin/targets/airoha/${SUBTARGET}"
cd "$SRC"

group(){ echo "::group::$*"; }
endg(){ echo "::endgroup::"; }

group "下载源码包"
# 首次并行下载，个别源失败时用单任务重试补齐
make -j"$(nproc)" download || make -j1 download
endg

group "编译固件 ($MODEL / $SUBTARGET)"
set +e
make -j"$(nproc)" V=s > "$REPO/build-${MODEL}.log" 2>&1
RC=$?
set -e
tail -n 25 "$REPO/build-${MODEL}.log"
# 输出 ccache 命中统计，便于确认缓存是否真正生效
if command -v ccache >/dev/null 2>&1; then
  echo "---- ccache 统计 ($MODEL / $SUBTARGET) ----"
  ccache -s 2>/dev/null | head -12 || true
fi
if [ "$RC" -ne 0 ]; then
  echo "::error::编译失败，关键错误："
  grep -nE "Error [0-9]|error:|failed to build|No such file|fatal:|Killed" \
    "$REPO/build-${MODEL}.log" | tail -n 60 || true
  echo "::error::末尾 200 行日志："
  tail -n 200 "$REPO/build-${MODEL}.log"
  exit "$RC"
fi
endg

group "收集产物并按规则重命名"
OUT="$REPO/output/$MODEL"
mkdir -p "$OUT"
find "$BIN" -maxdepth 1 -type f \
  \( -name "*${PROFILE}*sysupgrade*" -o -name "*${PROFILE}*squashfs*" \) \
  -exec cp -v {} "$OUT/" \;
# 兜底：若 profile 名未出现在文件名里，收集该机型全部 sysupgrade 固件
if [ -z "$(ls -A "$OUT")" ]; then
  find "$BIN" -maxdepth 1 -type f \
    -name "*sysupgrade*" -exec cp -v {} "$OUT/" \;
fi
if [ -z "$(ls -A "$OUT")" ]; then
  echo "::error::未找到 sysupgrade 固件"
  exit 1
fi

# 命名规则：arioha-<机型>-R<NN 递加>-B26-<月>-<日>
# R 号来自 config/REVISION（每轮发版 +1），日期按北京时间
source "$REPO/scripts/name-firmware.sh"
FWNAME="$(firmware_basename "$MODEL" "$REPO/config/REVISION")"
MAIN="$(find "$OUT" -maxdepth 1 -type f -name '*sysupgrade*.itb' -print -quit)"
[ -n "$MAIN" ] || MAIN="$(find "$OUT" -maxdepth 1 -type f -name '*sysupgrade*' -print -quit)"
if [ -z "$MAIN" ]; then
  echo "::error::未定位到 sysupgrade 主固件"
  exit 1
fi
# 保留上游原始扩展名：MD/MF/140G 为 .itb，部分 pbs05 机型为 .bin/.tar。
FWEXT="${MAIN##*.}"
[ -n "$FWEXT" ] || FWEXT="bin"
mv -v "$MAIN" "$OUT/${FWNAME}.${FWEXT}"
echo "固件名: ${FWNAME}.${FWEXT}"

{
  echo "固件名:   ${FWNAME}.${FWEXT}"
  echo "机型:     $MODEL"
  echo "Profile:  $PROFILE"
  echo "子目标:   airoha/$SUBTARGET"
  echo "原始产物: $(basename "$MAIN")"
  echo "源码:     $(git -C "$SRC" log -1 --format='pbs05/ponwrt %h %cd' --date=short 2>/dev/null || echo pbs05/ponwrt)"
  echo "构建:     GitHub Actions run ${GITHUB_RUN_NUMBER:-local}"
} > "$OUT/${FWNAME}-BUILD-INFO.txt"
# 只保留统一命名后的固件与构建信息，避免旧名产物混进 Release
find "$OUT" -maxdepth 1 -type f \
  ! -name "${FWNAME}.${FWEXT}" ! -name "${FWNAME}-BUILD-INFO.txt" -delete
ls -lh "$OUT"
endg

group "生成构建清单（MANIFEST 片段）"
# 台账：上游提交 / 内核版本 / 固件 SHA256，publish job 汇总后提交回仓库并写入 Release 说明
pv=$(sed -n 's/^KERNEL_PATCHVER:=//p' "$SRC/target/linux/airoha/Makefile")
kv=$pv$(sed -n "s/^LINUX_VERSION-$pv = \.//p" "$SRC/target/linux/generic/kernel-$pv" 2>/dev/null)
up_c=$(git -C "$SRC" rev-parse HEAD 2>/dev/null || echo unknown)
up_d=$(git -C "$SRC" log -1 --format=%cd --date=iso-strict 2>/dev/null || echo unknown)
{
  echo "### $MODEL"
  echo ""
  echo "- 固件: ${FWNAME}.${FWEXT}"
  echo "- SHA256: $(sha256sum "$OUT/${FWNAME}.${FWEXT}" | cut -d' ' -f1)"
  echo "- 内核: Linux $kv"
  echo "- 上游: pbs05/ponwrt $up_c（$up_d）"
  echo "- Profile: $PROFILE（airoha/$SUBTARGET）"
} > "$OUT/MANIFEST-$MODEL.md"
cat "$OUT/MANIFEST-$MODEL.md"
endg

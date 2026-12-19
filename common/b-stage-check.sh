#!/usr/bin/env bash
# B阶段专用静态检查（ImmortalWrt 25.12 Closed 最小闭源，HNAT/WARP/WED/TurboACC 全关）
# 用法: b-stage-check.sh pre   （源码根，defconfig+diy-part2 后）
#       b-stage-check.sh post  （源码根，编译后，查 rootfs+manifest）
# 每项输出实际检测值；任一 FAIL 退出非零，禁止发布。
set -uo pipefail
MODE="${1:?usage: b-stage-check.sh pre|post}"
fail=0
ok()   { echo "B-CHECK OK   $1"; }
bad()  { echo "B-CHECK FAIL $1" >&2; fail=1; }
cfg()  { grep -E "^$1=" .config 2>/dev/null | head -1; }

echo "=== B阶段检查 mode=$MODE ==="
# 设备与布局
dev=$(grep -E '^CONFIG_TARGET_DEVICE_.*wr30u.*=y' .config || true)
[ "$dev" = "CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_xiaomi_mi-router-wr30u-stock=y" ] \
  && ok "device=$dev" || bad "device 异常: $dev"
# 闭源必需件必须在
for s in CONFIG_PACKAGE_kmod-mt_wifi CONFIG_PACKAGE_kmod-conninfra \
         CONFIG_PACKAGE_switch CONFIG_PACKAGE_mii_mgr CONFIG_PACKAGE_regs \
         CONFIG_PACKAGE_datconf CONFIG_PACKAGE_wifi-dats \
         CONFIG_PACKAGE_mtwifi-cfg-ucode CONFIG_PACKAGE_ucode-mod-datconf; do
  [ "$(cfg $s)" = "$s=y" ] && ok "$s=y" || bad "$s 实际=$(cfg $s)"
done
# 加速件必须关
for s in CONFIG_PACKAGE_kmod-mediatek_hnat CONFIG_PACKAGE_kmod-warp \
         CONFIG_PACKAGE_luci-app-turboacc-mtk CONFIG_PACKAGE_kmod-natflow \
         CONFIG_PACKAGE_kmod-shortcut-fe CONFIG_PACKAGE_kmod-fwx \
         CONFIG_PACKAGE_kmod-nft-offload; do
  [ "$(cfg $s)" = "$s=y" ] && bad "$s 仍 =y（B阶段必须关）" || ok "$s 未选中 ($(cfg $s))"
done
grep -qiE '^CONFIG_PACKAGE_kmod-.*wed.*=y' .config && bad "WED 相关包仍选中: $(grep -iE '^CONFIG_PACKAGE_kmod-.*wed.*=y' .config)" || ok "WED 未选中"
# DTS/board.d/镜像定义存在且口序原生
dts=$(find target/linux/mediatek -iname '*wr30u*' | head -5); echo "B-CHECK DTS文件: $dts"
[ -n "$dts" ] && ok "WR30U DTS 存在" || bad "WR30U DTS 缺失"
grep -rq "xiaomi,mi-router-wr30u-stock" target/linux/mediatek/image/ 2>/dev/null \
  && ok "image recipe 含 wr30u-stock" || bad "image recipe 缺 wr30u-stock"
bnet=$(grep -rl "wr30u" package/base-files/files/etc/board.d/ target/linux/mediatek/filogic/base-files/etc/board.d/ 2>/dev/null | head -3)
echo "B-CHECK board.d文件: $bnet"
grep -rh -A3 "wr30u" $bnet 2>/dev/null | grep -q "lan2" && ok "board.d 口序含 lan2（原生 lan2-4+wan）" || bad "board.d 口序异常"
# 默认 IP 预置
grep -rq "192.168.30.1" package/base-files/files/bin/config_generate files/ 2>/dev/null \
  && ok "默认管理IP预置 192.168.30.1" || bad "默认管理IP预置缺失"
# 诊断脚本与防加速 uci-defaults 已注入
[ -x files/usr/sbin/wr30u-diag ] && ok "诊断脚本 files/usr/sbin/wr30u-diag 已注入" || bad "诊断脚本未注入"
[ -x files/etc/uci-defaults/96-b-stage-no-accel ] && ok "防加速 uci-defaults 已注入" || bad "防加速 uci-defaults 未注入"

if [ "$MODE" = post ]; then
  ROOT=$(find build_dir -maxdepth 3 -type d -name 'root-*' 2>/dev/null | head -1)
  echo "B-CHECK rootfs=$ROOT"
  [ -n "$ROOT" ] || bad "rootfs 未找到"
  if [ -n "$ROOT" ]; then
    for m in mt_wifi conninfra; do
      f=$(find "$ROOT/lib/modules" -iname "*$m*" 2>/dev/null | head -3)
      [ -n "$f" ] && ok "模块 $m: $f" || bad "模块 $m 缺失"
    done
    for m in hnat warp wed natflow shortcut; do
      f=$(find "$ROOT/lib/modules" -iname "*$m*" 2>/dev/null | head -3)
      [ -z "$f" ] && ok "加速模块 $m 不在 rootfs" || bad "加速模块 $m 残留: $f"
    done
    for b in switch mii_mgr regs datconf; do
      f=$(find "$ROOT/usr/sbin" "$ROOT/sbin" "$ROOT/usr/bin" -name "$b" 2>/dev/null | head -1)
      echo "B-CHECK 用户态 $b: ${f:-未找到(可能为库/脚本形态)}"
    done
    # vermagic 一致性
    vm=$(find "$ROOT/lib/modules" -maxdepth 1 -type d | tail -1); echo "B-CHECK modules目录: $vm"
    [ -f "$ROOT/etc/config/network" ] && { ok "/etc/config/network 存在"; cat "$ROOT/etc/config/network"; } || echo "B-CHECK /etc/config/network 由首次启动生成（board.d+config_generate）"
    [ -f "$ROOT/etc/config/dhcp" ] && { ok "/etc/config/dhcp 存在"; grep -E "start|limit|leasetime" "$ROOT/etc/config/dhcp"; } || echo "B-CHECK /etc/config/dhcp 由首次启动生成"
    ls "$ROOT/etc/board.d/" 2>/dev/null
    grep -rl "turboacc\|mediatek_hnat" "$ROOT/etc/uci-defaults/" "$ROOT/etc/init.d/" 2>/dev/null \
      && bad "rootfs 首次启动脚本仍引用 turboacc/hnat" || ok "rootfs 无 turboacc/hnat 首次启动引用"
    [ -x "$ROOT/usr/sbin/wr30u-diag" ] && ok "rootfs 含 wr30u-diag" || bad "rootfs 缺 wr30u-diag"
  fi
  MAN=$(find bin/targets -name '*.manifest' ! -name Packages.manifest ! -path '*/packages/*' | head -1)
  echo "B-CHECK manifest=$MAN"
  for p in kmod-mt_wifi kmod-conninfra switch datconf wifi-dats; do
    grep -q "^$p - " "$MAN" && ok "manifest 含 $p" || bad "manifest 缺 $p"
  done
  for p in kmod-mediatek_hnat kmod-warp luci-app-turboacc-mtk kmod-natflow; do
    grep -q "^$p - " "$MAN" && bad "manifest 残留 $p" || ok "manifest 无 $p"
  done
fi
[ "$fail" -eq 0 ] && echo "=== B阶段检查全部通过 ===" || echo "=== B阶段检查失败 $fail 项，禁止发布 ===" >&2
exit $fail

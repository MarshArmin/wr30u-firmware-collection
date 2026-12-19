#!/usr/bin/env bash
# defconfig 后：共用预置 + 断言
# WITH_ACCEL=false = B阶段最小闭源（仅 mt_wifi+conninfra，HNAT/WARP/WED/TurboACC 全关）
set -euo pipefail
COMMON="$(dirname "$0")/../../../common"
. "$COMMON/lib.sh"
bash "$COMMON/preset.sh" 192.168.30.1
if is_on "$WITH_ACCEL"; then
  bash "$COMMON/assert.sh" \
    CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_xiaomi_mi-router-wr30u-stock \
    CONFIG_PACKAGE_kmod-mt_wifi CONFIG_PACKAGE_kmod-mediatek_hnat \
    CONFIG_PACKAGE_luci-theme-argon \
    CONFIG_PACKAGE_luci-app-nikki CONFIG_PACKAGE_nikki CONFIG_PACKAGE_mihomo-meta \
    CONFIG_PACKAGE_adblock-fast CONFIG_PACKAGE_luci-app-adblock-fast \
    CONFIG_PACKAGE_kmod-warp CONFIG_PACKAGE_luci-app-turboacc-mtk
else
  echo "B阶段最小闭源：注入诊断脚本与防加速首次启动修正"
  mkdir -p files/usr/sbin files/etc/uci-defaults
  cp "$COMMON/b-stage-diag.sh" files/usr/sbin/wr30u-diag
  chmod +x files/usr/sbin/wr30u-diag
  cat > files/etc/uci-defaults/96-b-stage-no-accel <<'EOF'
#!/bin/sh
# B阶段：确保首次启动不自动启用任何硬件加速
uci -q set turboacc.config.fastpath='disabled' && uci -q commit turboacc
for s in turboacc natflow; do
  [ -x "/etc/init.d/$s" ] && "/etc/init.d/$s" disable 2>/dev/null
done
exit 0
EOF
  chmod +x files/etc/uci-defaults/96-b-stage-no-accel
  bash "$COMMON/b-stage-check.sh" pre
fi

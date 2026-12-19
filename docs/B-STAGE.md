# B阶段最小闭源（EXPERIMENTAL）

## 故障事实（2026-12-19 用户修正）
- FanchmWrt Open：正常。X-Wrt Open：正常。
- FanchmWrt Closed / X-Wrt Closed：网络异常，无法进入后台。
- ImmortalWrt 25.12 Closed：无法正常获取 IP，无法进入后台。（旧记录「能分配 192.168.30.x」作废）
- ImmortalWrt 24.10 Closed / OpenWrt Closed：尚需独立验证。
- 无真机证据不得标记任何闭源 DHCP 正常。

## B阶段定义
ImmortalWrt 25.12 Closed / WR30U / stock；保留 mt_wifi+conninfra+用户态依赖
（switch/mii_mgr/regs/datconf/wifi-dats/mtwifi-cfg-ucode）、原生 DTS/分区/
Ethernet/Switch/DSA/镜像规则；关闭 HNAT/WARP/WED/TurboACC/natflow/fwx/shortcut-fe。
触发：target=immortalwrt-25.12-closed，with_accel=false（建议 nikki/adblock 同关），
new_release_tag 指定测试标签（prerelease，非正式 Release）。
注：HNAT/WARP（mt_wifi 硬依赖）与 kmod-nft-offload（firewall4 硬依赖，
#88 实测写 =n 后 defconfig 回选 =y）包层面关不掉、模块必在 rootfs；
B 阶段靠 uci-defaults 运行时禁用（turboacc fastpath=disabled、
firewall flow_offloading=0/flow_offloading_hw=0），检查门禁按此口径放行。

## 开源基线对照
以 FanchmWrt Open（真机正常）网络相关 config 对照：设备符号、dnsmasq/netifd
同为原生；差异仅闭源件（kmod-mt_wifi/conninfra/switch 等）与主题。
B阶段不替换 DTS/board.d/image recipe/network 底层，chasey 原生树整套使用。

## 检查门禁
common/b-stage-check.sh pre（defconfig 后）+ post（编译后 rootfs/manifest），
逐项输出实际值，任一 FAIL 禁止发布。诊断：固件内 wr30u-diag。

## 真机验证安全
救援页 factory.ubi 与 sysupgrade kernel.bin 均写闪存，不是 RAM 临时启动。
U-Boot loadaddr/bootcmd 未经真机只读确认不得猜测；确认前不执行写闪存。

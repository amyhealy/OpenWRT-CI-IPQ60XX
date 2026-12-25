#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

FEEDS_PATH="./feeds"
PACKAGE_PATH="./package"

#修补命令统一入口：FIX <名称> <守卫目录> <命令...>
#守卫目录不存在时直接跳过，保证在 bash -e 下不中断
FIX() {
	local NAME=$1
	local GUARD=$2
	shift 2

	[ -d "$GUARD" ] || [ -f "$GUARD" ] || return 0

	echo " "
	if "$@"; then
		echo "$NAME has been fixed!"
	else
		echo "$NAME fix failed; continuing!"
	fi
}

#按指定顺序修改 menu.d JSON 中的 order（数值越小越靠前）
MENU_ORDER() {
	local NAME=$1
	local FILE=$2
	local KEY=$3
	local ORDER=$4

	[ -f "$FILE" ] || {
		echo "$NAME: menu file not found ($FILE)"
		return 1
	}

	if python3 - "$FILE" "$KEY" "$ORDER" <<'PY'
import json
import sys

path, key, order = sys.argv[1], sys.argv[2], int(sys.argv[3])
with open(path, encoding='utf-8') as f:
	data = json.load(f)

if not isinstance(data.get(key), dict):
	print(f"menu entry not found: {key}")
	sys.exit(2)

data[key]['order'] = order
with open(path, 'w', encoding='utf-8') as f:
	json.dump(data, f, ensure_ascii=False, indent='\t')
	f.write('\n')

# 回读确认 order 已写入
with open(path, encoding='utf-8') as f:
	check = json.load(f)
if check.get(key, {}).get('order') != order:
	print(f"order readback mismatch: {key} != {order}")
	sys.exit(3)
PY
	then
		echo "$NAME: menu order verified ($ORDER)"
	else
		echo "$NAME: menu order update/verify FAILED ($FILE)"
		return 1
	fi
}

#关闭GnuTLS的TPM2自动探测，避免引入未声明的TSS2依赖
GNUTLS_FILE="$FEEDS_PATH/packages/libs/gnutls/Makefile"
FIX "gnutls" "$GNUTLS_FILE" sed -i '/package.mk/a CONFIGURE_ARGS += --without-tpm2' "$GNUTLS_FILE"

#修改argon主题字体和颜色（优先 jerrykuku/luci-app-argon-config 独立包路径）
ARGON_FILE="$PACKAGE_PATH/luci-app-argon-config/root/etc/config/argon"
[ -f "$ARGON_FILE" ] || ARGON_FILE="$PACKAGE_PATH/luci-theme-argon/luci-app-argon-config/root/etc/config/argon"
[ -f "$ARGON_FILE" ] || ARGON_FILE="$PACKAGE_PATH/luci-theme-argon/root/etc/config/argon"
FIX "theme-argon" "$ARGON_FILE" sed -i "s/primary '.*'/primary '#31a1a1'/g; s/'0.2'/'0.5'/g; s/'none'/'bing'/g; s/'600'/'normal'/g" "$ARGON_FILE"

#修改aurora菜单式样
AURORA_PATH="$PACKAGE_PATH/luci-app-aurora-config/root/usr/share/aurora"
FIX "theme-aurora" "$AURORA_PATH" find "$AURORA_PATH" -type f -name '*.template' -exec sed -i \
	"s/nav_type '.*'/nav_type 'dropdown'/g; s/struct_radius_base '.*'/struct_radius_base '0.125rem'/g" {} +

#修改natmapt菜单位置
NATMAPT_FILE="$PACKAGE_PATH/luci-app-natmapt/root/usr/share/luci/menu.d/luci-app-natmap.json"
FIX "natmapt" "$NATMAPT_FILE" sed -i "s/network/services/g" "$NATMAPT_FILE"

#修改athena-led菜单位置：控制 -> 服务
ATHENA_LED_MENU="$PACKAGE_PATH/emortal/luci-app-athena-led/root/usr/share/luci/menu.d/luci-app-athena-led.json"
ATHENA_LED_MENU_SRC="$(cd "$(dirname "$0")/.." && pwd)/patches/athena-led/luci-app-athena-led.json"
FIX "athena-led-menu" "$ATHENA_LED_MENU" cp -f "$ATHENA_LED_MENU_SRC" "$ATHENA_LED_MENU"

#修改wolultra菜单位置：控制 -> 服务
WOLULTRA_MENU="$PACKAGE_PATH/packages/luci-app-wolultra/root/usr/share/luci/menu.d/luci-app-wolultra.json"
WOLULTRA_MENU_SRC="$(cd "$(dirname "$0")/.." && pwd)/patches/wolultra/luci-app-wolultra.json"
FIX "wolultra-menu" "$WOLULTRA_MENU" cp -f "$WOLULTRA_MENU_SRC" "$WOLULTRA_MENU"

#修改wifihistory菜单位置：状态 -> 服务
WIFIHISTORY_MENU="$FEEDS_PATH/luci/applications/luci-app-wifihistory/root/usr/share/luci/menu.d/luci-app-wifihistory.json"
WIFIHISTORY_MENU_SRC="$(cd "$(dirname "$0")/.." && pwd)/patches/wifihistory/luci-app-wifihistory.json"
FIX "wifihistory-menu" "$WIFIHISTORY_MENU" cp -f "$WIFIHISTORY_MENU_SRC" "$WIFIHISTORY_MENU"
if [ ! -f "$WIFIHISTORY_MENU" ] || ! grep -q '"admin/services/wifihistory"' "$WIFIHISTORY_MENU"; then
	echo "!! wifihistory: menu move NOT applied ($WIFIHISTORY_MENU)"
	exit 1
fi
echo "wifihistory: menu moved to services"

#修改vnstat2菜单位置：状态 -> 服务
VNSTAT2_MENU="$FEEDS_PATH/luci/applications/luci-app-vnstat2/root/usr/share/luci/menu.d/luci-app-vnstat2.json"
VNSTAT2_MENU_SRC="$(cd "$(dirname "$0")/.." && pwd)/patches/vnstat2/luci-app-vnstat2.json"
FIX "vnstat2-menu" "$VNSTAT2_MENU" cp -f "$VNSTAT2_MENU_SRC" "$VNSTAT2_MENU"
if [ ! -f "$VNSTAT2_MENU" ] || ! grep -q '"admin/services/vnstat2"' "$VNSTAT2_MENU"; then
	echo "!! vnstat2: menu move NOT applied ($VNSTAT2_MENU)"
	exit 1
fi
echo "vnstat2: menu moved to services"

#“服务”菜单自定义顺序：Honk > OpenClash > HomeProxy > 宽带监控 > 流量监控器
#  > OpenList > DDNS-GO > qBittorrent > 超级网络唤醒 > UPnP > DDNSTO
#  > Vlmcsd KMS > 雅典娜LED > WIFI客户端历史记录
#任一项设置失败或回读不一致直接中止编译，避免顺序未生效却继续出固件
HONK_MENU="$PACKAGE_PATH/luci-app-honk/root/usr/share/luci/menu.d/luci-app-honk.json"
if [ -f "$HONK_MENU" ]; then
	MENU_ORDER "honk" "$HONK_MENU" "admin/services/honk" 10 || exit 1
else
	echo "honk: menu file not present (profile without honk), skip"
fi
OPENCLASH_CTRL="$PACKAGE_PATH/luci-app-openclash/luasrc/controller/openclash.lua"
FIX "openclash-menu" "$OPENCLASH_CTRL" sed -i 's/_("OpenClash"), [0-9][0-9]*)/_("OpenClash"), 20)/' "$OPENCLASH_CTRL"
if [ ! -f "$OPENCLASH_CTRL" ] || ! grep -q '_("OpenClash"), 20)' "$OPENCLASH_CTRL"; then
	echo "!! openclash: menu order NOT applied ($OPENCLASH_CTRL)"
	exit 1
fi
echo "openclash: menu order verified (20)"
MENU_ORDER "homeproxy" "$PACKAGE_PATH/packages/luci-app-homeproxy/root/usr/share/luci/menu.d/luci-app-homeproxy.json" \
	"admin/services/homeproxy" 30 || exit 1
MENU_ORDER "nlbwmon" "$FEEDS_PATH/luci/applications/luci-app-nlbwmon/root/usr/share/luci/menu.d/luci-app-nlbwmon.json" \
	"admin/services/nlbw" 40 || exit 1
MENU_ORDER "vnstat2" "$VNSTAT2_MENU" "admin/services/vnstat2" 50 || exit 1
#修改ddns-go菜单：去掉“DDNS-GO操作台”标签页，Base Setting 改为“基础设置”
DDNSGO_MENU="$PACKAGE_PATH/luci-app-ddns-go/luci-app-ddns-go/root/usr/share/luci/menu.d/luci-app-ddns-go.json"
DDNSGO_MENU_SRC="$(cd "$(dirname "$0")/.." && pwd)/patches/ddns-go/luci-app-ddns-go.json"
FIX "ddns-go-menu" "$DDNSGO_MENU" cp -f "$DDNSGO_MENU_SRC" "$DDNSGO_MENU"
if [ ! -f "$DDNSGO_MENU" ] || grep -q '"admin/services/ddns-go/ddns-go"' "$DDNSGO_MENU" \
	|| ! grep -q '"基础设置"' "$DDNSGO_MENU" \
	|| ! python3 -c "import json,sys; json.load(open(sys.argv[1], encoding='utf-8'))" "$DDNSGO_MENU" 2>/dev/null; then
	echo "!! ddns-go: menu patch NOT applied ($DDNSGO_MENU)"
	exit 1
fi
echo "ddns-go: control panel tab removed, Base Setting renamed to 基础设置"
MENU_ORDER "openlist" "$FEEDS_PATH/luci/applications/luci-app-openlist/root/usr/share/luci/menu.d/luci-app-openlist.json" \
	"admin/services/openlist" 60 || exit 1
#openlist2（sbwml 版，包名 luci-app-openlist2）如启用也保持同一顺序
OPENLIST2_MENU="$PACKAGE_PATH/luci-app-openlist2/luci-app-openlist2/root/usr/share/luci/menu.d/luci-app-openlist2.json"
if [ -f "$OPENLIST2_MENU" ]; then
	MENU_ORDER "openlist2" "$OPENLIST2_MENU" "admin/services/openlist2" 60 || exit 1
fi
MENU_ORDER "ddns-go" "$DDNSGO_MENU" \
	"admin/services/ddns-go" 70 || exit 1
MENU_ORDER "qbittorrent" "$PACKAGE_PATH/luci-app-qbittorrent/luci-app-qbittorrent/root/usr/share/luci/menu.d/luci-app-qbittorrent.json" \
	"admin/services/qbittorrent" 80 || exit 1
#WOL Ultra 的 order 在 patches/wolultra/luci-app-wolultra.json 中固定为 90
MENU_ORDER "wolultra" "$WOLULTRA_MENU" "admin/services/wolultra" 90 || exit 1
MENU_ORDER "upnp" "$PACKAGE_PATH/packages/luci-app-upnp/root/usr/share/luci/menu.d/luci-app-upnp.json" \
	"admin/services/upnp" 100 || exit 1
DDNSTO_CTRL="$PACKAGE_PATH/ddnsto/luci-app-ddnsto/luasrc/controller/ddnsto.lua"
FIX "ddnsto-menu" "$DDNSTO_CTRL" sed -i 's/_("DDNSTO 远程控制"), [0-9][0-9]*)/_("DDNSTO 远程控制"), 110)/' "$DDNSTO_CTRL"
if [ ! -f "$DDNSTO_CTRL" ] || ! grep -q '_("DDNSTO 远程控制"), 110)' "$DDNSTO_CTRL"; then
	echo "!! ddnsto: menu order NOT applied ($DDNSTO_CTRL)"
	exit 1
fi
echo "ddnsto: menu order verified (110)"
MENU_ORDER "vlmcsd" "$FEEDS_PATH/luci/applications/luci-app-vlmcsd/root/usr/share/luci/menu.d/luci-app-vlmcsd.json" \
	"admin/services/vlmcsd" 120 || exit 1
MENU_ORDER "athena-led" "$ATHENA_LED_MENU" "admin/services/athena_led" 130 || exit 1
MENU_ORDER "wifihistory" "$WIFIHISTORY_MENU" "admin/services/wifihistory" 140 || exit 1
echo "services menu order all applied and verified"

#LuCI 主界面 DHCPv4 租约排序：静态分配在前，其余在后，组内按 IPv4 数值升序
DHCP_JS="$FEEDS_PATH/luci/modules/luci-mod-status/htdocs/luci-static/resources/view/status/include/40_dhcp.js"
if [ -f "$DHCP_JS" ]; then
	if ! python3 - "$DHCP_JS" <<'PY'
import sys

path = sys.argv[1]
with open(path, encoding='utf-8') as f:
	s = f.read()

if 'ipv4-sort' in s:
	print('dhcp-lease-sort: already patched')
	sys.exit(0)

old = "const table4 = dhcptools.leaseTable4("
new = """// ipv4-sort: 静态分配优先显示，其余按 IPv4 数值升序，非法地址排最后
		leases4.sort((a, b) => {
			const sa = (dhcptools.hasStaticLease4(a) || a.static) ? 0 : 1;
			const sb = (dhcptools.hasStaticLease4(b) || b.static) ? 0 : 1;
			if (sa !== sb)
				return sa - sb;
			const toNum = ip => {
				const p = String(ip || '').split('.').map(n => parseInt(n, 10));
				if (p.length !== 4 || p.some(n => isNaN(n) || n < 0 || n > 255))
					return Number.MAX_SAFE_INTEGER;
				return p[0] * 16777216 + p[1] * 65536 + p[2] * 256 + p[3];
			};
			return toNum(a.ipaddr) - toNum(b.ipaddr);
		});

		const table4 = dhcptools.leaseTable4("""

if old not in s:
	print('dhcp-lease-sort: target line not found')
	sys.exit(2)

s = s.replace(old, new, 1)
with open(path, 'w', encoding='utf-8') as f:
	f.write(s)

with open(path, encoding='utf-8') as f:
	if 'ipv4-sort' not in f.read():
		print('dhcp-lease-sort: readback verification failed')
		sys.exit(3)
PY
	then
		echo "!! dhcp-lease-sort: patch NOT applied ($DHCP_JS)"
		exit 1
	fi
	echo "dhcp-lease-sort: static leases first, then dynamic, each sorted by IPv4 ascending"
else
	echo "!! dhcp-lease-sort: file not found ($DHCP_JS)"
	exit 1
fi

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
		echo "$NAME: menu file not found, skip ($FILE)"
		return 0
	}

	if python3 - "$FILE" "$KEY" "$ORDER" <<'PY'
import json
import sys

path, key, order = sys.argv[1], sys.argv[2], int(sys.argv[3])
with open(path, encoding='utf-8') as f:
	data = json.load(f)

if not isinstance(data.get(key), dict):
	sys.exit(2)

data[key]['order'] = order
with open(path, 'w', encoding='utf-8') as f:
	json.dump(data, f, ensure_ascii=False, indent='\t')
	f.write('\n')
PY
	then
		echo "$NAME: menu order set to $ORDER"
	else
		echo "$NAME: menu order update failed ($FILE)"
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

#“服务”菜单自定义顺序：Honk > HomeProxy > OpenClash > 宽带监控 > DDNS-GO > OpenList
#  > qBittorrent > 超级网络唤醒 > UPnP > DDNSTO > 雅典娜LED > Vlmcsd KMS
MENU_ORDER "honk" "$PACKAGE_PATH/luci-app-honk/root/usr/share/luci/menu.d/luci-app-honk.json" \
	"admin/services/honk" 10
MENU_ORDER "homeproxy" "$PACKAGE_PATH/packages/luci-app-homeproxy/root/usr/share/luci/menu.d/luci-app-homeproxy.json" \
	"admin/services/homeproxy" 20
OPENCLASH_CTRL="$PACKAGE_PATH/luci-app-openclash/luasrc/controller/openclash.lua"
FIX "openclash-menu" "$OPENCLASH_CTRL" sed -i 's/_("OpenClash"), [0-9][0-9]*)/_("OpenClash"), 30)/' "$OPENCLASH_CTRL"
MENU_ORDER "nlbwmon" "$FEEDS_PATH/luci/applications/luci-app-nlbwmon/root/usr/share/luci/menu.d/luci-app-nlbwmon.json" \
	"admin/services/nlbw" 40
MENU_ORDER "ddns-go" "$PACKAGE_PATH/luci-app-ddns-go/luci-app-ddns-go/root/usr/share/luci/menu.d/luci-app-ddns-go.json" \
	"admin/services/ddns-go" 50
MENU_ORDER "openlist2" "$PACKAGE_PATH/luci-app-openlist2/luci-app-openlist2/root/usr/share/luci/menu.d/luci-app-openlist2.json" \
	"admin/services/openlist2" 60
MENU_ORDER "qbittorrent" "$PACKAGE_PATH/luci-app-qbittorrent/luci-app-qbittorrent/root/usr/share/luci/menu.d/luci-app-qbittorrent.json" \
	"admin/services/qbittorrent" 70
#WOL Ultra 的 order 在 patches/wolultra/luci-app-wolultra.json 中固定为 80
MENU_ORDER "upnp" "$PACKAGE_PATH/packages/luci-app-upnp/root/usr/share/luci/menu.d/luci-app-upnp.json" \
	"admin/services/upnp" 90
DDNSTO_CTRL="$PACKAGE_PATH/ddnsto/luci-app-ddnsto/luasrc/controller/ddnsto.lua"
FIX "ddnsto-menu" "$DDNSTO_CTRL" sed -i 's/_("DDNSTO 远程控制"), [0-9][0-9]*)/_("DDNSTO 远程控制"), 100)/' "$DDNSTO_CTRL"
#雅典娜LED 的 order 在 patches/athena-led/luci-app-athena-led.json 中固定为 110
MENU_ORDER "vlmcsd" "$FEEDS_PATH/luci/applications/luci-app-vlmcsd/root/usr/share/luci/menu.d/luci-app-vlmcsd.json" \
	"admin/services/vlmcsd" 120

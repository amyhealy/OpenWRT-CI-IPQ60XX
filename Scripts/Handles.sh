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

#修改aurora菜单式样
AURORA_PATH="$PACKAGE_PATH/luci-app-aurora-config/root/usr/share/aurora"
FIX "theme-aurora" "$AURORA_PATH" find "$AURORA_PATH" -type f -name '*.template' -exec sed -i \
	"s/nav_type '.*'/nav_type 'dropdown'/g; s/struct_radius_base '.*'/struct_radius_base '0.125rem'/g" {} +

#修改natmapt菜单位置
NATMAPT_FILE="$PACKAGE_PATH/luci-app-natmapt/root/usr/share/luci/menu.d/luci-app-natmap.json"
FIX "natmapt" "$NATMAPT_FILE" sed -i "s/network/services/g" "$NATMAPT_FILE"

#修改athena-led菜单位置：控制 -> 服务
#上游 VIKINGYFY/immortalwrt 已把该包从 package/emortal 迁到 package/viking，两个位置都兼容
ATHENA_LED_MENU="$PACKAGE_PATH/viking/luci-app-athena-led/root/usr/share/luci/menu.d/luci-app-athena-led.json"
[ -f "$ATHENA_LED_MENU" ] || ATHENA_LED_MENU="$PACKAGE_PATH/emortal/luci-app-athena-led/root/usr/share/luci/menu.d/luci-app-athena-led.json"
ATHENA_LED_MENU_SRC="$(cd "$(dirname "$0")/.." && pwd)/patches/athena-led/luci-app-athena-led.json"
FIX "athena-led-menu" "$ATHENA_LED_MENU" cp -f "$ATHENA_LED_MENU_SRC" "$ATHENA_LED_MENU"

#修改wolultra菜单位置：控制 -> 服务
WOLULTRA_MENU="$PACKAGE_PATH/packages/luci-app-wolultra/root/usr/share/luci/menu.d/luci-app-wolultra.json"
WOLULTRA_MENU_SRC="$(cd "$(dirname "$0")/.." && pwd)/patches/wolultra/luci-app-wolultra.json"
FIX "wolultra-menu" "$WOLULTRA_MENU" cp -f "$WOLULTRA_MENU_SRC" "$WOLULTRA_MENU"

# wifihistory / vnstat2 来自 amyhealy/packages，菜单已内置为“状态 -> 服务”位置
WIFIHISTORY_MENU="$PACKAGE_PATH/luci-app-wifihistory/root/usr/share/luci/menu.d/luci-app-wifihistory.json"
VNSTAT2_MENU="$PACKAGE_PATH/luci-app-vnstat2/root/usr/share/luci/menu.d/luci-app-vnstat2.json"

#“服务”菜单自定义顺序：OpenClash > HomeProxy > 宽带监控 > 流量监控器
#  > OpenList > DDNS-GO > qBittorrent > 超级网络唤醒 > UPnP
#  > Vlmcsd KMS > WIFI客户端历史记录 > 雅典娜LED
#任一项设置失败或回读不一致直接中止编译，避免顺序未生效却继续出固件
OPENCLASH_CTRL="$PACKAGE_PATH/luci-app-openclash/luasrc/controller/openclash.lua"
FIX "openclash-menu" "$OPENCLASH_CTRL" sed -i 's/_("OpenClash"), [0-9][0-9]*)/_("OpenClash"), 20)/' "$OPENCLASH_CTRL"
if [ ! -f "$OPENCLASH_CTRL" ] || ! grep -q '_("OpenClash"), 20)' "$OPENCLASH_CTRL"; then
	echo "!! openclash: menu order NOT applied ($OPENCLASH_CTRL)"
	exit 1
fi
echo "openclash: menu order verified (20)"
MENU_ORDER "homeproxy" "$PACKAGE_PATH/packages/luci-app-homeproxy/root/usr/share/luci/menu.d/luci-app-homeproxy.json" \
	"admin/services/homeproxy" 30 || exit 1
MENU_ORDER "nlbwmon" "$PACKAGE_PATH/luci-app-nlbwmon/root/usr/share/luci/menu.d/luci-app-nlbwmon.json" \
	"admin/services/nlbw" 40 || exit 1
MENU_ORDER "vnstat2" "$VNSTAT2_MENU" "admin/services/vnstat2" 50 || exit 1
#ddns-go 来自 amyhealy/packages：菜单已去掉“DDNS-GO操作台”标签页，Base Setting 改名为“基础设置”
DDNSGO_MENU="$PACKAGE_PATH/luci-app-ddns-go/root/usr/share/luci/menu.d/luci-app-ddns-go.json"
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
MENU_ORDER "vlmcsd" "$FEEDS_PATH/luci/applications/luci-app-vlmcsd/root/usr/share/luci/menu.d/luci-app-vlmcsd.json" \
	"admin/services/vlmcsd" 120 || exit 1
MENU_ORDER "wifihistory" "$WIFIHISTORY_MENU" "admin/services/wifihistory" 130 || exit 1
MENU_ORDER "athena-led" "$ATHENA_LED_MENU" "admin/services/athena_led" 140 || exit 1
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

# HomeProxy + MetaCubeXD：面板换成 MetaCubeXD，并启用 sing-box 原生 Clash REST API
# ---------------------------------------------------------------------------
# homeproxy 包（VIKINGYFY/packages）自带的面板与 update_resources.sh 会在首次联网更新时
# 覆盖 /etc/homeproxy/dashboard，且 generate_client.uc 只开 sing-box 原生 api，没有
# MetaCubeXD 依赖的 Clash REST API（/proxies、/connections 等）。这里在编译前直接改
# 包内文件，随固件一起打包：
#   1) dashboard/ 替换为 MetaCubeXD v1.281.1（官方 compressed-dist.tgz，固定 SHA256），
#      config.js 按当前访问主机名动态连接 9090，并写 .metacubexd-custom 作为标记；
#   2) generate_client.uc 在启用面板时追加 experimental.clash_api（0.0.0.0:9090，
#      secret 复用 dashboard_secret，允许跨域）；
#   3) update_resources.sh 发现 .metacubexd-custom 后不再下载 sing-box 官方面板覆盖。
# 面板入口：http://<设备IP>:<dashboard_port>/dashboard/（LuCI HomeProxy 的「打开面板」）。
HP_DIR=""
for _hp in ./package/luci-app-homeproxy ./package/packages/luci-app-homeproxy ./package/viking/luci-app-homeproxy; do
	if [ -f "$_hp/root/etc/homeproxy/scripts/generate_client.uc" ]; then
		HP_DIR="$_hp"
		break
	fi
done
if [ -z "$HP_DIR" ]; then
	echo "!! homeproxy: package not found; MetaCubeXD dashboard NOT installed"
	exit 1
fi
HP_ETC="$HP_DIR/root/etc/homeproxy"
MCXD_VERSION="v1.281.1"
MCXD_URL="https://github.com/MetaCubeX/metacubexd/releases/download/$MCXD_VERSION/compressed-dist.tgz"
MCXD_SHA256="fc9da9bdeebfad817584379cb955d38188417a961e3ba2f0a345de1cdf9b0b1e"
MCXD_ARCHIVE="$(mktemp)"
if ! curl -fsSL --retry 3 --connect-timeout 10 "$MCXD_URL" -o "$MCXD_ARCHIVE"; then
	echo "!! homeproxy: failed to download MetaCubeXD $MCXD_VERSION"
	exit 1
fi
if ! echo "$MCXD_SHA256  $MCXD_ARCHIVE" | sha256sum -c - >/dev/null 2>&1; then
	echo "!! homeproxy: MetaCubeXD archive checksum mismatch"
	exit 1
fi
rm -rf "$HP_ETC/dashboard"
mkdir -p "$HP_ETC/dashboard"
if ! tar -xzf "$MCXD_ARCHIVE" -C "$HP_ETC/dashboard" --no-same-owner; then
	echo "!! homeproxy: failed to extract MetaCubeXD $MCXD_VERSION"
	exit 1
fi
rm -f "$MCXD_ARCHIVE"
cat > "$HP_ETC/dashboard/config.js" <<'EOF_HP_MCXD'
(function () {
  var host = window.location.hostname;
  if (host.indexOf(':') >= 0 && host.charAt(0) !== '[') host = '[' + host + ']';
  var backend = window.location.protocol + '//' + host + ':9090';
  window.__METACUBEXD_CONFIG__ = { defaultBackendURL: backend, githubToken: '' };
})();
EOF_HP_MCXD
printf '%s\nsource=https://github.com/MetaCubeX/metacubexd/releases/tag/%s\n' "$MCXD_VERSION" "$MCXD_VERSION" > "$HP_ETC/dashboard/.metacubexd-custom"
chmod -R a+rX "$HP_ETC/dashboard"
if [ ! -s "$HP_ETC/dashboard/index.html" ] || [ ! -s "$HP_ETC/dashboard/config.js" ]; then
	echo "!! homeproxy: MetaCubeXD dashboard files incomplete"
	exit 1
fi
echo "homeproxy: MetaCubeXD $MCXD_VERSION installed into $HP_ETC/dashboard"

# generate_client.uc 追加 experimental.clash_api（Clash REST API）
python3 - "$HP_ETC/scripts/generate_client.uc" <<'PY_HP_CLASH_API' || exit 1
import sys

path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()

if 'clash_api' in src:
    print('homeproxy: clash_api already present')
    raise SystemExit(0)

anchor = "if (!ARGV[0] && system('mkdir -p ' + RUN_DIR) !== 0)"
block = """/* 兼容 Clash API：为 MetaCubeXD 面板额外启用 sing-box 原生 Clash REST API（端口 9090） */
if (dashboard_enabled) {
\tconfig.experimental = {
\t\tclash_api: {
\t\t\texternal_controller: '0.0.0.0:9090',
\t\t\tsecret: dashboard_secret ? dashboard_secret : '',
\t\t\tdefault_mode: 'Rule',
\t\t\taccess_control_allow_origin: ['*']
\t\t}
\t};
}

"""

if src.count(anchor) != 1:
    raise SystemExit('homeproxy: generate_client.uc anchor not found; clash_api NOT patched')

src = src.replace(anchor, block + anchor, 1)
if "external_controller: '0.0.0.0:9090'" not in src:
    raise SystemExit('homeproxy: clash_api readback verification failed')

with open(path, 'w', encoding='utf-8', newline='') as f:
    f.write(src)
print('homeproxy: clash_api (0.0.0.0:9090) patched into generate_client.uc')
PY_HP_CLASH_API

# update_resources.sh：存在 .metacubexd-custom 时跳过官方面板更新
python3 - "$HP_ETC/scripts/update_resources.sh" <<'PY_HP_KEEP_MCXD' || exit 1
import sys

path = sys.argv[1]
with open(path, encoding='utf-8') as f:
    src = f.read()

if '.metacubexd-custom' in src:
    print('homeproxy: update_resources.sh already keeps MetaCubeXD')
    raise SystemExit(0)

old = 'update_resource dashboard "$DASHBOARD_SOURCE" "$DASHBOARD_VERSION_URL"'
new = ('if [ ! -f "$DASHBOARD_DIR/.metacubexd-custom" ]; then\n'
       '\tupdate_resource dashboard "$DASHBOARD_SOURCE" "$DASHBOARD_VERSION_URL"\n'
       'fi')

if src.count(old) != 1:
    raise SystemExit('homeproxy: update_resources.sh anchor not found; dashboard keep-guard NOT patched')

src = src.replace(old, new, 1)
if '$DASHBOARD_DIR/.metacubexd-custom' not in src:
    raise SystemExit('homeproxy: update_resources.sh readback verification failed')

with open(path, 'w', encoding='utf-8', newline='') as f:
    f.write(src)
print('homeproxy: update_resources.sh skips official dashboard overwrite when MetaCubeXD is present')
PY_HP_KEEP_MCXD

# HomeProxy 资源管理去掉「仪表盘」条目（面板固定使用随固件打包的 MetaCubeXD）
python3 - "$HP_DIR" <<'PY_HP_NO_DASHBOARD' || exit 1
import os, sys

base = sys.argv[1]
status_js = os.path.join(base, 'htdocs/luci-static/resources/view/homeproxy/status.js')
luci_hp = os.path.join(base, 'root/usr/share/rpcd/ucode/luci.homeproxy')
update_sh = os.path.join(base, 'root/etc/homeproxy/scripts/update_resources.sh')

def read(path):
    with open(path, encoding='utf-8') as f:
        return f.read()

def write(path, text):
    with open(path, 'w', encoding='utf-8', newline='') as f:
        f.write(text)

src = read(status_js)
if "{type:'dashboard',name:_('Dashboard')}" in src:
    src = src.replace(",{type:'dashboard',name:_('Dashboard')}", '', 1)
    if "{type:'dashboard'" in src:
        raise SystemExit('homeproxy: status.js dashboard row removal failed')
    write(status_js, src)
elif 'const resources=[' not in src or "{type:'dashboard'" in src:
    raise SystemExit('homeproxy: status.js dashboard resource anchor not found')
print('homeproxy: status.js resource table no longer lists Dashboard')

src = read(luci_hp)
if 'sing-box-dashboard' in src:
    old = ("\t},\n"
           "\tdashboard: {\n"
           "\t\tsource: 'https://codeload.github.com/SagerNet/sing-box-dashboard/zip/refs/heads/gh-pages',\n"
           "\t\tversion: `${HP_DIR}/dashboard/dashboard.ver`\n"
           "\t}\n"
           "};")
    if src.count(old) != 1:
        raise SystemExit('homeproxy: luci.homeproxy dashboard resource anchor not found')
    src = src.replace(old, "\t}\n};", 1)
    if 'sing-box-dashboard' in src:
        raise SystemExit('homeproxy: luci.homeproxy dashboard resource removal failed')
    write(luci_hp, src)
print('homeproxy: luci.homeproxy resources_get no longer exposes dashboard')

src = read(update_sh)
guarded = ("if [ ! -f \"$DASHBOARD_DIR/.metacubexd-custom\" ]; then\n"
           "\tupdate_resource dashboard \"$DASHBOARD_SOURCE\" \"$DASHBOARD_VERSION_URL\"\n"
           "fi")
direct = 'update_resource dashboard "$DASHBOARD_SOURCE" "$DASHBOARD_VERSION_URL"'
comment = '# dashboard 不再由 HomeProxy 资源管理更新（面板使用随固件打包的 MetaCubeXD）'
if guarded in src:
    src = src.replace(guarded, comment, 1)
elif direct in src:
    src = src.replace(direct, comment, 1)
elif comment not in src:
    raise SystemExit('homeproxy: update_resources.sh dashboard update anchor not found')
if '\nupdate_resource dashboard ' in src or '\tupdate_resource dashboard ' in src:
    raise SystemExit('homeproxy: update_resources.sh dashboard update removal failed')
write(update_sh, src)
print('homeproxy: update_resources.sh no longer updates the dashboard')
PY_HP_NO_DASHBOARD

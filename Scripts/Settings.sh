#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

#移除luci-app-attendedsysupgrade
find ./feeds/luci/collections/ -type f -name "Makefile" -exec sed -i "/attendedsysupgrade/d" {} +
#修改默认主题
find ./feeds/luci/collections/ -type f -name "Makefile" -exec sed -i "s/luci-theme-bootstrap/luci-theme-$WRT_THEME/g" {} +
#修改immortalwrt.lan关联IP
find ./feeds/luci/modules/luci-mod-system/ -type f -name "flash.js" -exec sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" {} +

#修改默认WIFI账号密码
WIFI_UC="./package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc"
ROUTER_TOOL="./package/viking/luci-app-router-tool/root/etc/config/router-tool"
[ -f "$ROUTER_TOOL" ] || ROUTER_TOOL="./package/emortal/luci-app-router-tool/root/etc/config/router-tool"
for file in "$ROUTER_TOOL" "$WIFI_UC"; do
	[ -f "$file" ] && sed -i "s/ssid '.*'/ssid '$WRT_SSID'/g; s/key '.*'/key '$WRT_WORD'/g" "$file"
done

# luci-app-router-tool 自带的 002/003/004 补丁基于旧版 luci 前端（L.itemlist 等），
# 上游 luci 改成 ui.itemlist 且模板新增 statusUI = ui; 后这些补丁在 Build/Prepare 阶段会失败。
# 这里用仓库内已适配当前 feeds 的补丁覆盖上游包里的同名补丁，避免编译中断。
ROUTER_TOOL_PATCH_DIR="./package/viking/luci-app-router-tool/patches"
[ -d "$ROUTER_TOOL_PATCH_DIR" ] || ROUTER_TOOL_PATCH_DIR="./package/emortal/luci-app-router-tool/patches"
if [ -d "$ROUTER_TOOL_PATCH_DIR" ]; then
	for _rt_patch in 002-align-interface-traffic-counters 003-align-overview-port-traffic-counters 004-integrate-wireless-settings; do
		if [ -f "$GITHUB_WORKSPACE/patches/router-tool/$_rt_patch.patch" ]; then
			cp -f "$GITHUB_WORKSPACE/patches/router-tool/$_rt_patch.patch" "$ROUTER_TOOL_PATCH_DIR/$_rt_patch.patch"
		fi
	done
	echo "router-tool: refreshed luci compatibility patches"
fi

CFG_FILE="./package/base-files/files/bin/config_generate"
#修改默认IP地址
sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" $CFG_FILE
#修改默认主机名
sed -i "s/hostname='.*'/hostname='$WRT_NAME'/g" $CFG_FILE

# 配置文件修改
echo "CONFIG_PACKAGE_luci=y" >> ./.config
echo "CONFIG_LUCI_LANG_zh_Hans=y" >> ./.config
echo "CONFIG_PACKAGE_luci-theme-$WRT_THEME=y" >> ./.config
if [ "$WRT_THEME" = "argon" ]; then
	# Argon 主题与配置应用分别来自两个仓库，没有 luci-app-argon 这个包
	echo "CONFIG_PACKAGE_luci-app-argon-config=y" >> ./.config
else
	echo "CONFIG_PACKAGE_luci-app-$WRT_THEME=y" >> ./.config
	echo "CONFIG_PACKAGE_luci-app-$WRT_THEME-config=y" >> ./.config
fi

# 上游已把 Rust 工具链从 feeds/packages/lang/rust 挪到源码树 tools/rust + include/rust-values.mk，
# 旧的 prepare-rust.sh 无法再给 feed 打补丁。这里改用上游自带的 CONFIG_RUST_TOOLCHAIN_PREBUILT
# 下载固定版本的官方预编译工具链（hash 由 include/rust-values.mk 钉死），避免版本漂移。
if [ -f ./include/rust-values.mk ] && [ ! -f ./feeds/packages/lang/rust/Makefile ]; then
	echo "CONFIG_RUST_TOOLCHAINOPTS=y" >> ./.config
	echo "CONFIG_RUST_TOOLCHAIN_PREBUILT=y" >> ./.config
	echo "rust: upstream toolchain layout detected (tools/rust); using CONFIG_RUST_TOOLCHAIN_PREBUILT"
fi

#引入私有扩展配置
if [ -f "$GITHUB_WORKSPACE/Config/PRIVATE.txt" ]; then
	echo "Applying private configurations from PRIVATE.txt..."
	cat $GITHUB_WORKSPACE/Config/PRIVATE.txt >> ./.config
fi

#手动调整的插件
if [ -n "$WRT_PACKAGE" ]; then
	echo -e "$WRT_PACKAGE" >> ./.config
fi

#高通平台调整
DTS_PATH="./target/linux/qualcommax/dts/"
if [[ "${WRT_TARGET^^}" == *"QUALCOMMAX"* ]]; then
	#无WIFI配置调整Q6大小
	if [[ "$WRT_WIFI" == "WIFI-NO" ]]; then
		find $DTS_PATH -type f ! -iname '*nowifi*' -exec sed -i 's/ipq\(6018\|8074\).dtsi/ipq\1-nowifi.dtsi/g' {} +
		echo "qualcommax set up nowifi successfully!"
	fi
fi

# files/ 覆盖层：只放本仓库特有的根文件系统文件
# （router-tool 端口概览前端 ports-router-tool.js）。
# nlbwmon / vnstat2 / luci-app-wifihistory / argon / ddns-go 的定制都在 amyhealy/packages
# 里作为完整包维护，由 Scripts/Packages.sh 直接装进 ./package/<包名>。
#
# 自定义文件必须落在构建树的 files/ 目录：include/image.mk 里
#   $(call prepare_rootfs,$(mkfs_cur_target_dir),$(TOPDIR)/files)
# 只把这个目录合并进 rootfs。以前这里 cp 到 "./"，实际进了构建树根 ./etc、./usr，
# 那些目录没人打包，文件等于没进固件（固件里查不到 ports-router-tool.js 就是这个原因）。
mkdir -p ./files
cp -a "$GITHUB_WORKSPACE/files/." ./files/


# Athena 配置预置：仅映射到 Config-Athena*.txt 的项目带入 nlbwmon/vnstat 配置
# （ZNM2&360V6 不受影响）。按 WRT_BASE 判断，不依赖项目名写法。
ATHENA_PROFILE="${WRT_BASE:-$WRT_CONFIG}"
case "${ATHENA_PROFILE^^}" in
	*ATHENADOCKER|*ATHENANODOCKER)
		mkdir -p ./files
		cp -a "$GITHUB_WORKSPACE/profile-files/athena/." ./files/
		chmod 644 ./files/etc/config/vnstat ./files/etc/config/nlbwmon \
			./files/etc/vnstat.conf 2>/dev/null || true
		echo "athena: nlbwmon/vnstat config staged (/etc/config/{nlbwmon,vnstat}, /etc/vnstat.conf)"
		;;
esac
# nft flowtable 走 conntrack 计数（单设备 / 单 IP 速率不再恒为 0）
# ---------------------------------------------------------------------------
# 现象：开了 flow offloading（fw4 的 flow_offloading / flow_offloading_hw，
# 也就是 PPE / NSS 那条快速路径）之后，LuCI 主界面与 nlbwmon 报表里每个 IP
# 的实时速率恒为 0，/proc/net/nf_conntrack 的 bytes= 也不再增长。
#
# 成因在内核里：nf_flow_table_ip.c 和 nf_flow_table_offload.c 只有在
# flow_table->flags 带 NF_FLOWTABLE_COUNTER（= NFT_FLOWTABLE_COUNTER = 0x2）时
# 才把字节数写回 nf_conntrack，而 nftables 用户态从来不设这一位（整个
# nftables 源码里没有 NFT_FLOWTABLE_COUNTER 的引用，只有 act_ct 会设）。
# 于是 flowtable 命中的包一个字节都不进 conntrack，靠 conntrack 采样算速率的
# 上层（nlbwmon / vnstat / LuCI 实时速率）就全是 0。
#
# 补丁在 nft flowtable 创建处补上这一位：软件快路径逐包记、硬件卸载路径
# 由 flow_offload_work_stats() 回填，加速照旧开着，统计能对上。
# 放到当前源码内核对应的 pending-* 目录最末尾，保证在其它 pending 补丁之后应用。
NF_ACCT_PATCH="$GITHUB_WORKSPACE/patches/nf-flowtable-acct.patch"
KERNEL_PATCHVER=$(grep -m1 -oP '^KERNEL_PATCHVER\s*:=\s*\K\S+' ./target/linux/qualcommax/Makefile 2>/dev/null || true)
NF_ACCT_DIR=""
[ -n "$KERNEL_PATCHVER" ] && NF_ACCT_DIR="./target/linux/generic/pending-$KERNEL_PATCHVER"
if [ -z "$NF_ACCT_DIR" ] || [ ! -d "$NF_ACCT_DIR" ]; then
	NF_ACCT_DIR=$(find ./target/linux/generic -maxdepth 1 -type d -name 'pending-*' 2>/dev/null | sort -V | tail -n 1)
fi
if [ -f "$NF_ACCT_PATCH" ] && [ -n "$NF_ACCT_DIR" ] && [ -d "$NF_ACCT_DIR" ]; then
	cp -f "$NF_ACCT_PATCH" "$NF_ACCT_DIR/9999-nf-flowtable-counter.patch"
	echo "kernel: queued 9999-nf-flowtable-counter.patch in $NF_ACCT_DIR (conntrack counters on the flowtable fast path)"
else
	echo "!! kernel: nf-flowtable-acct patch or pending dir missing; per-IP rates may stay 0"
fi

# vnstat-wifi NSS 统计补丁：加速字节回填到无线 netdev 计数器
NSS_STATS_PATCH="$GITHUB_WORKSPACE/patches/nss-wifi-vap-stats.patch"
if [ -f "$NSS_STATS_PATCH" ] && [ -d ./package/qca-nss/nss-wifi-drv ]; then
	# 上游该文件为 CRLF，先归一化成 LF，避免补丁 hunk 因换行不一致失配
	sed -i 's/\r$//' ./package/qca-nss/nss-wifi-drv/src/nss_flow.c
	if patch -p1 -l --no-backup-if-mismatch -d ./package/qca-nss/nss-wifi-drv \
		-i "$NSS_STATS_PATCH"; then
		echo "nss-wifi stats patch applied!"
	else
		echo "!! nss-wifi stats patch FAILED (upstream changed); vnStat stays slow-path only"
	fi
fi

# 无线已连接站点排序：LuCI 主界面“已连接站点”与 网络 -> 无线设置
# 先按无线接口顺序 phy0-ap0 -> phy1-ap0（同类按 phy/ap 编号升序），同一接口内再按
# 主机 IPv4 地址升序，无 IPv4 的设备排在组内最后。
# （WIFI 客户端历史记录 wifihistory.js 的排序已随 luci-app-wifihistory 内置在
# amyhealy/packages 中，这里不再修改 feeds 里的那份。）
if ! python3 - <<'PY_WIFI_SORT'
import os

HELPERS = r'''/* wifi-station-sort: 已连接站点按无线接口（phy0-ap0、phy0-ap1、phy1-ap0…）
 * 排序，同一接口内再按主机 IPv4 地址升序；没有 IPv4 的设备排在组内最后。 */
function wifiStationIfnameKey(ifname) {
	const m = /^phy(\d+)-ap(\d+)$/i.exec(String(ifname || '').trim());
	if (m)
		return [ 0, parseInt(m[1], 10), parseInt(m[2], 10), '' ];

	return [ 1, 0, 0, String(ifname || '') ];
}

function wifiStationIpv4Key(ip) {
	const parts = String(ip || '').split('/')[0].trim().split('.');
	if (parts.length !== 4)
		return Number.MAX_SAFE_INTEGER;

	let value = 0;
	for (let part of parts) {
		if (!/^\d{1,3}$/.test(part))
			return Number.MAX_SAFE_INTEGER;

		const n = parseInt(part, 10);
		if (n < 0 || n > 255)
			return Number.MAX_SAFE_INTEGER;

		value = value * 256 + n;
	}

	return value;
}

function wifiStationCompare(ifnameA, ipv4A, macA, ifnameB, ipv4B, macB) {
	const ka = wifiStationIfnameKey(ifnameA);
	const kb = wifiStationIfnameKey(ifnameB);

	for (let i = 0; i < ka.length; i++) {
		if (ka[i] < kb[i])
			return -1;
		if (ka[i] > kb[i])
			return 1;
	}

	const ia = wifiStationIpv4Key(ipv4A);
	const ib = wifiStationIpv4Key(ipv4B);
	if (ia !== ib)
		return ia - ib;

	return String(macA || '').localeCompare(String(macB || ''));
}

'''

STATUS_JS = "./feeds/luci/modules/luci-mod-status/htdocs/luci-static/resources/view/status/include/60_wifi.js"
WIRELESS_JS = "./feeds/luci/modules/luci-mod-network/htdocs/luci-static/resources/view/network/wireless.js"


def patch(path, replacements):
	if not os.path.isfile(path):
		raise SystemExit("missing upstream file: " + path)

	with open(path, encoding="utf-8") as f:
		s = f.read()

	if "wifi-station-sort" in s:
		print("wifi-station-sort: already patched", path)
		return

	for old, new in replacements:
		n = s.count(old)
		if n != 1:
			raise SystemExit("anchor found %d times (expected 1) in %s:\n%s" % (n, path, old))
		s = s.replace(old, new, 1)

	if "wifi-station-sort" not in s or "function wifiStationCompare" not in s:
		raise SystemExit("readback verification failed: " + path)

	with open(path, "w", encoding="utf-8", newline="") as f:
		f.write(s)

	print("wifi-station-sort: patched", path)


# 1) 主界面 -> 已连接站点（status/include/60_wifi.js）
patch(STATUS_JS, [
	("return baseclass.extend({\n\ttitle: _('Wireless'),",
	 HELPERS + "return baseclass.extend({\n\ttitle: _('Wireless'),"),
	("\t\t\t\trows.push(row);\n\t\t\t}\n\t\t}\n\n\t\tcbi_update_table(assoclist, rows, E('em', _('No information available')));",
	 "\t\t\t\trows.push({ ifname: networks[i].getIfname(), ipv4: ipv4, mac: bss.mac, row: row });\n\t\t\t}\n\t\t}\n\n"
	 "\t\trows.sort((a, b) => wifiStationCompare(a.ifname, a.ipv4, a.mac, b.ifname, b.ipv4, b.mac));\n\n"
	 "\t\tcbi_update_table(assoclist, rows.map(entry => entry.row), E('em', _('No information available')));"),
])

# 2) 网络 -> 无线设置页 已连接站点（network/wireless.js）
patch(WIRELESS_JS, [
	("return view.extend({", HELPERS + "return view.extend({"),
	("\t\tconst radios = data[3];\n\t\tconst zones = data[4];\n\n\t\tradios.forEach(zone => {",
	 "\t\tconst radios = data[3];\n\t\tconst zones = data[4];\n\n"
	 "\t\tradios.sort((a, b) => wifiStationCompare(\n"
	 "\t\t\ta.network ? a.network.getIfname() : '',\n"
	 "\t\t\thosts.getIPAddrByMACAddr(a.mac),\n"
	 "\t\t\ta.mac,\n"
	 "\t\t\tb.network ? b.network.getIfname() : '',\n"
	 "\t\t\thosts.getIPAddrByMACAddr(b.mac),\n"
	 "\t\t\tb.mac\n"
	 "\t\t));\n\n"
	 "\t\tradios.forEach(zone => {"),
])

# 3) WIFI 客户端历史记录（wifihistory.js）的排序在 amyhealy/packages 的
#    luci-app-wifihistory 中维护，不再修改 feeds 里的文件。

print("wifi-station-sort: connected stations ordered by phy0-ap0 -> phy1-ap0 then IPv4 ascending")
PY_WIFI_SORT
then
	echo "!! wifi-station-sort: patch NOT applied (upstream format changed); station ordering unchanged"
	exit 1
fi

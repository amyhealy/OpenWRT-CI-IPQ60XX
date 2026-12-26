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
ROUTER_TOOL="./package/emortal/luci-app-router-tool/root/etc/config/router-tool"
for file in "$ROUTER_TOOL" "$WIFI_UC"; do
	[ -f "$file" ] && sed -i "s/ssid '.*'/ssid '$WRT_SSID'/g; s/key '.*'/key '$WRT_WORD'/g" "$file"
done

# luci-app-router-tool 自带的 002/003/004 补丁基于旧版 luci 前端（L.itemlist 等），
# 上游 luci 改成 ui.itemlist 且模板新增 statusUI = ui; 后这些补丁在 Build/Prepare 阶段会失败。
# 这里用仓库内已适配当前 feeds 的补丁覆盖上游包里的同名补丁，避免编译中断。
ROUTER_TOOL_PATCH_DIR="./package/emortal/luci-app-router-tool/patches"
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

# honk-btf 需要 pahole 从内核 DWARF 里抽 BTF。CONFIG_DWARVES 是隐藏符号
# （只有 CONFIG_KERNEL_DEBUG_INFO_BTF 会 select 它），而本设备内核槽位只有 6 MiB，
# 不能为了拿 pahole 就把 BTF 开进内核 Image。所以直接让 tools 阶段无条件编 dwarves
# （1.31，带 PKG_HASH 校验）；没编出来就让这一步尽早失败，别等到两小时后包编译才炸。
if grep -qx 'CONFIG_PACKAGE_honk-btf=y' ./.config; then
	sed -i 's#^\([[:space:]]*\)tools-$(if $(CONFIG_BUILD_ALL_HOST_TOOLS)$(CONFIG_DWARVES),y) += dwarves$#\1tools-y += dwarves#' tools/Makefile
	if grep -q 'tools-y += dwarves' tools/Makefile; then
		echo "dwarves (pahole) forced into host tools"
	else
		echo "!! tools/Makefile no longer matches; cannot force dwarves, honk-btf will fail"
	fi
fi

# vnstat-wifi 覆盖层：带入自定义文件（无线接口自动纳入 vnStat）
# WiFi 采集相关的保留：hotplug 脚本 + NSS 字节回填补丁；另外用
# files/etc/init.d/vnstat 修掉持久化数据库在重启后的假流量问题。
# vnStat 默认 DatabaseDir 在 /var（tmpfs），重启清零；但如果把 DatabaseDir 改到
# 持久目录（例如 /mnt/mmcblk0p27/vnstat 或 /etc/config/userdata/vnstat），以下两个
# 问题会叠加出重启后的 GB 级假流量：
#   1) 上游 init 脚本每次 start_service 都跑 `vnstatd --initdb`，而 vnstatd 在
#      处理 --initdb 之前就先调用 detectboot()，把数据库里的 btime 改成当前开机
#      时间再退出；随后真正的守护进程读到 db_btime == current_btime，判定没有重启，
#      于是沿用重启前的原始计数器基准。
#   2) 新计数器比重启前的旧值小（网卡计数清零），如果旧值和新值都小于 4 GiB，
#      vnstat 会按 32 位计数器回绕算出 2^32 - old + new 的差值；1 Gbps 口在 5 分钟
#      采样间隔内阈值约 5.4 GB，回绕差值可能低于该阈值，超速保护抓不住，就直接
#      当成真实流量写进 5 分钟桶（wan/lan4 等旧值超过 4 GiB 的会走 64 位减法被保护
#      丢弃，lan2 等 100 Mbit 口阈值低也会被丢弃，所以"中招"的接口每次不同）。
# 修法（两层）：
#   a) files/etc/init.d/vnstat 覆盖包的 init 脚本，仅在数据库文件不存在时才执行
#      --initdb，保留数据库里的 btime，让 vnstatd 正常识别重启并把基准归零；
#   b) files/etc/uci-defaults/99-vnstat-counters 开机时把 /etc/vnstat.conf 改成
#      64bitInterfaceCounters 1（负差值按 64 位算必然超速被丢弃），并给
#      /etc/init.d/vnstat 的 vnstatd 启动命令加 --sync（首次采样只同步基准）。
#      用 uci-defaults 是因为 /etc/vnstat.conf、/etc/init.d/vnstat 都在 sysupgrade
#      保留范围内，直接放 files/ 可能被旧固件文件盖掉；脚本幂等。
#
# 自定义文件必须落在构建树的 files/ 目录：include/image.mk 里
#   $(call prepare_rootfs,$(mkfs_cur_target_dir),$(TOPDIR)/files)
# 只把这个目录合并进 rootfs。以前这里 cp 到 "./"，实际进了构建树根 ./etc、./usr，
# 那些目录没人打包，文件等于没进固件（固件里查不到 96-honk-bpffs 就是这个原因）。
mkdir -p ./files
cp -a "$GITHUB_WORKSPACE/files/." ./files/
# 从 Windows 提交时 git 不记录可执行位，这里强制补回，否则 hotplug / uci-defaults / init 不会执行
chmod 755 ./files/etc/hotplug.d/net/50-vnstat-wifi \
	./files/etc/init.d/vnstat \
	./files/etc/uci-defaults/99-vnstat-counters 2>/dev/null || true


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
# honk-bpffs 只在真的编译 honk 的配置里进固件：否则会留下一个空服务，开机自动
# enable 并挂 /sys/fs/bpf。不编 honk 的配置（如 NoWifi-ZNM2&360V6）直接把文件删掉。
if grep -qx 'CONFIG_PACKAGE_honk=y' ./.config; then
	chmod 755 ./files/etc/uci-defaults/96-honk-bpffs ./files/etc/init.d/honk-bpffs 2>/dev/null || true
	echo "honk: enabled; honk-bpffs staged"
else
	rm -f ./files/etc/uci-defaults/96-honk-bpffs ./files/etc/init.d/honk-bpffs
	echo "honk: disabled; honk-bpffs files removed from rootfs"
fi
[ -f ./files/etc/uci-defaults/99-vnstat-counters ] && \
	echo "vnstat: counter-sync uci-defaults staged (64bit counters + --sync on boot)"

# nlbwmon 协议名表（files/usr/share/nlbwmon/protocols 覆盖包里那份）
# ---------------------------------------------------------------------------
# 报表里的 "协议" 列不是内核 L7 探测，就是这张表按 (协议号, 目标端口) 查出来的：
# nlbwmon 的 cli 在 dump 时调 lookup_protocol(proto, dst_port)，查不到才显示 other。
# 所以表里没有的端口一律显示 other —— 补条目就能直接看到名字，连 nlbwmon 都不用重启
# （守护进程不读这张表，只有 dump 时才读）。
#
# 格式见 nlbwmon 的 protocol.h：fscanf "%hhu %hu %32[^\n]\n"，即
#   协议号 端口 名字        # 6 = TCP，17 = UDP，1 = ICMP，58 = ICMPv6
# 名字可以带空格、最长 32 字节。**任何注释行或非数据行都会让解析在那里停止**，
# 后面的条目全部失效，所以那个文件是纯数据，一行注释都没有；要加条目就接在最后一行。
# 内容 = 上游 protocols.txt 的 46 条 + 本仓库补的 40 条（邮件提交/打印/串流/BT/
# VPN/MQTT/NAS/SIP/游戏等），上游更新后重编会整份替换，注意把新条目再补回去。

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

# nlbwmon：只统计 DHCP 静态租约里的终端
# ---------------------------------------------------------------------------
# 现象一：主机表里什么都有——访客随手连上来的设备、休眠后 ARP 过期的终端、
# 路由器自身和上游侧的地址，末尾还有一条归不了类的「其他」。真正要看的其实
# 是自己在「网络 → DHCP/DNS → 静态地址分配」里登记过的那几台。
#
# nlbwmon 本体没有白名单：它的归属键是 MAC，只要 conntrack 里有流量就记账，
# 连 dhcp 配置都不读。能改的只有前端取数这一层——display.js 的 query() 是主机
# 表、协议表、IPv6 表、明细弹窗共用的唯一取数入口，在它循环开头按白名单筛一遍，
# 四处显示和合计就自动是同一个口径。
#
# 白名单取 /etc/config/dhcp 里的 config host：记录的 IP 命中租约的 ip，或者
# MAC 命中租约的 mac 才留下。带上 MAC 是为了让同一台设备走 IPv6 的流量也算在
# 它头上，不至于只绑了 IPv4 地址就把 IPv6 整段丢掉。一条静态租约都没配时不过滤
# （照旧列出全部终端），并在页面上提示一次，免得以为统计坏了。
#
# MAC 这一侧有个坑：一个 host 可以绑多块网卡（option mac 'aa:..' 'bb:..'），
# uci RPC 这时返回的是数组。直接 String() 会被逗号拼成 "aa:..,bb:.." 这么一条
# 假 MAC，白名单里永远匹配不上，于是绑了两块网卡的机器只剩 IPv4 的 IP 命中，
# IPv6 那条全被滤掉（表现为「这台机器没有 IPv6 流量」）。必须 [].concat 摊平。
#
# 现象二：主机表里点任意一行的 MAC，弹窗里是「无数据」，可该行自己明明有连接
# 数和流量。明细表的取数逻辑是拿锚点回查原始记录：
#
#     const key = node.getAttribute('href').substr(1);
#     ... (r[c.mac] === key || r[c.ip] === key) ...
#
# 主机表渲染的是大写 MAC（rec.mac.toUpperCase()），而锚点必须用数据库里的原值
# （nlbwmon 存小写）。拿大写当锚点，r[c.mac] === key 永远不成立，明细自然是空的。
# 所以锚点单独取 ref：有 MAC 用 rec.mac 原值，没有就用 rec.ip。
#
# 现象三：主机表的"IP"列时不时显示成「其他」，点开也只有一堆混在一起的流量。
# nlbwmon 按 MAC 归属终端，ARP / 邻居表查不到就写 00:00:00:00:00:00——设备休眠、
# ARP 过期、NUD 掉到 STALE、路由器自身或上游侧地址都会命中。这类行没有归属，
# 直接整行不显示（表格、两张饼图和合计都吃同一份 hostData，一次全都去掉）。
#
# 主机名再补一层 rDNS 反查（hostNames 以 IP 为键），无 MAC 时也能显示名字。
NLBW_JS=$(find ./feeds/luci -path '*luci-app-nlbwmon/htdocs/luci-static/resources/view/nlbw/display.js' 2>/dev/null | head -n 1)
if [ -n "$NLBW_JS" ]; then
	if ! python3 - "$NLBW_JS" <<'PYEOF'
import sys
p = sys.argv[1]
src = open(p, encoding='utf-8').read()

pairs = [
# 0) 读静态租约需要 uci 模块
("""'require dom';
""",
 """'require dom';
'require uci';
"""),
# 1) 模块级状态 + 白名单判定（放在 ouiData 之后、view.extend 之前）
("""let ouiData = [];

return view.extend({
""",
 """let ouiData = [];

/* DHCP 静态租约白名单：{ ip: {...}, mac: {...}, count: n }。
 * null 表示一条都没配（或 uci 读不出来），这时不过滤，保持原样列出全部终端。 */
let staticLeases = null;
let leaseHintShown = false;

function isStaticLeaseRecord(columns, record) {
\tif (!staticLeases)
\t\treturn true;

\tconst ip = record[columns.ip] ? String(record[columns.ip]).toLowerCase() : '';
\tconst mac = record[columns.mac] ? String(record[columns.mac]).toLowerCase() : '';

\treturn !!(staticLeases.ip[ip] || staticLeases.mac[mac]);
}

/* 客户端明细弹窗分页：IPv4/IPv6 流量明细每页 10 条，表格右下角带页码按钮与每页条数选择。 */
function renderDetailPagedTable(table, rows, state) {
\tif (!table)
\t\treturn;

\tconst size = state.size;
\tconst pages = Math.max(1, Math.ceil(rows.length / size));
\tconst cur = Math.min(Math.max(1, state.page), pages);
\tstate.page = cur;
\tconst start = (cur - 1) * size;
\tcbi_update_table(table, rows.slice(start, start + size));

\tlet pager = table.nextElementSibling;
\tif (!pager || !pager.classList || !pager.classList.contains('nlbw-detail-pager')) {
\t\tpager = E('div', { 'class': 'nlbw-detail-pager' });
\t\ttable.parentNode.insertBefore(pager, table.nextSibling);
\t}

\twhile (pager.firstChild)
\t\tpager.removeChild(pager.firstChild);

\tpager.style.cssText = 'display:flex;justify-content:flex-end;align-items:center;gap:6px;margin:8px 0 0;flex-wrap:wrap;';
\tif (!rows.length || pages <= 1) {
\t\tpager.style.display = 'none';
\t\treturn;
\t}
\tpager.style.display = '';

\tconst btnStyle = 'min-width:30px;height:30px;padding:0 8px;border:1px solid #dcdfe6;border-radius:4px;background:#fff;color:#606266;cursor:pointer;font-size:13px;line-height:28px;text-align:center;box-sizing:border-box;';
\tconst activeStyle = 'border-color:#409eff;color:#409eff;';
\tconst disabledStyle = 'opacity:.45;cursor:not-allowed;';

\tfunction mkBtn(label, page, opts) {
\t\tconst b = E('button', {
\t\t\t'type': 'button',
\t\t\t'style': btnStyle + (opts && opts.active ? activeStyle : '') + (opts && opts.disabled ? disabledStyle : '')
\t\t}, label);
\t\tb.disabled = !!(opts && opts.disabled);
\t\tb.addEventListener('click', function(ev) {
\t\t\tev.preventDefault();
\t\t\tev.stopPropagation();
\t\t\tif (b.disabled)
\t\t\t\treturn;
\t\t\tstate.page = page;
\t\t\trenderDetailPagedTable(table, rows, state);
\t\t});
\t\treturn b;
\t}

\tpager.appendChild(mkBtn('<', cur - 1, { disabled: cur <= 1 }));

\tconst items = [];
\tif (pages <= 5) {
\t\tfor (let i = 1; i <= pages; i++)
\t\t\titems.push(i);
\t}
\telse {
\t\titems.push(1);
\t\tconst s = Math.max(2, cur - 1), e = Math.min(pages - 1, cur + 1);
\t\tif (s > 2)
\t\t\titems.push('...');
\t\tfor (let i = s; i <= e; i++)
\t\t\titems.push(i);
\t\tif (e < pages - 1)
\t\t\titems.push('...');
\t\titems.push(pages);
\t}
\tfor (let it of items) {
\t\tif (it === '...')
\t\t\tpager.appendChild(E('span', { 'style': 'padding:0 2px;color:#909399;' }, '...'));
\t\telse
\t\t\tpager.appendChild(mkBtn(String(it), it, { active: it === cur }));
\t}

\tpager.appendChild(mkBtn('>', cur + 1, { disabled: cur >= pages }));

\tconst sel = E('select', {
\t\t'style': 'height:30px;border:1px solid #dcdfe6;border-radius:4px;background:#fff;color:#606266;padding:0 6px;font-size:13px;box-sizing:border-box;'
\t});
\tfor (let n of [10, 20, 50, 100])
\t\tsel.appendChild(E('option', { 'value': n }, n + ' 条/页'));
\tsel.value = String(size);
\tsel.addEventListener('change', function(ev) {
\t\tev.stopPropagation();
\t\tstate.size = parseInt(sel.value, 10) || 10;
\t\tstate.page = 1;
\t\trenderDetailPagedTable(table, rows, state);
\t});
\tpager.appendChild(sel);
}

return view.extend({
"""),
# 2) load()：先加载静态租约，再走原来的 loadHosts/loadPeriods/loadData；并定义 loadStaticLeases
("""\tload() {
\t\tthis.loadOUI();
\t\treturn Promise.all([
\t\t\tthis.loadHosts(),
\t\t\tthis.loadPeriods(),
\t\t\tthis.loadData()
\t\t]);
\t},
""",
 """\tload() {
\t\tthis.loadOUI();
\t\t/* 先把静态租约读进来，后面所有统计口径都以它为准 */
\t\treturn this.loadStaticLeases().then(L.bind(function() {
\t\t\treturn Promise.all([
\t\t\t\tthis.loadHosts(),
\t\t\t\tthis.loadPeriods(),
\t\t\t\tthis.loadData()
\t\t\t]);
\t\t}, this));
\t},

\t/* /etc/config/dhcp 里的 config host（网络 → DHCP/DNS → 静态地址分配），
\t * 取 ip 与 mac。一条都没有时置 null，调用方据此不过滤。
\t *
\t * 注意：一个 host 可以绑多个 MAC（option mac 'aa:..' 'bb:..'），uci RPC
\t * 这时返回的是数组，直接 String() 会被逗号拼成一个 "aa:..,bb:.." 的假
\t * MAC，白名单里就永远匹配不上——绑了两块网卡的机器会被当成没有 MAC，
\t * 只剩 IPv4 那条 IP 命中，IPv6 全被滤掉。所以统一用 [].concat 摊平再切。 */
\tloadStaticLeases() {
\t\tconst leases = { ip: {}, mac: {}, count: 0 };

\t\treturn L.resolveDefault(uci.load('dhcp'), null).then(function() {
\t\t\ttry {
\t\t\t\tfor (let s of uci.sections('dhcp', 'host')) {
\t\t\t\t\tfor (let ip of [].concat(s.ip || []).join(' ').toLowerCase().split(/\\s+/))
\t\t\t\t\t\tif (ip) {
\t\t\t\t\t\t\tleases.ip[ip] = true;
\t\t\t\t\t\t\tleases.count++;
\t\t\t\t\t\t}

\t\t\t\t\tfor (let mac of [].concat(s.mac || []).join(' ').toLowerCase().split(/\\s+/))
\t\t\t\t\t\tif (mac) {
\t\t\t\t\t\t\tleases.mac[mac] = true;
\t\t\t\t\t\t\tleases.count++;
\t\t\t\t\t\t}
\t\t\t\t}
\t\t\t}
\t\t\tcatch (e) {
\t\t\t\tleases.count = 0;
\t\t\t}

\t\t\tstaticLeases = leases.count ? leases : null;

\t\t\treturn staticLeases;
\t\t}).catch(function() {
\t\t\tstaticLeases = null;
\t\t\treturn null;
\t\t});
\t},
"""),
# 3) query()：白名单过滤，主机表 / 协议表 / IPv6 表 / 明细弹窗共用
("""\t\tfor (let record of trafficData.data) {

\t\t\tif (typeof(filter) === 'function' && filter(columns, record) !== true)
\t\t\t\tcontinue;
""",
 """\t\tfor (let record of trafficData.data) {

\t\t\t/* 只留 DHCP 静态租约里的终端：IP 命中租约地址，或 MAC 命中租约网卡
\t\t\t * （后者把同一台设备的 IPv6 流量也带上）。放在这里过滤，主机表、
\t\t\t * 协议表、IPv6 表和明细弹窗才是同一个口径。 */
\t\t\tif (!isStaticLeaseRecord(columns, record))
\t\t\t\tcontinue;

\t\t\tif (typeof(filter) === 'function' && filter(columns, record) !== true)
\t\t\t\tcontinue;
"""),
# 4) 没有静态租约时提示一次；顺带屏蔽没有 MAC 的记录（旧版的「其他」）
("""\t\tconst hostData = this.query(
\t\t\tfunction(c, r) {
\t\t\t\treturn (r[c.rx_bytes] > 0 || r[c.tx_bytes] > 0);
\t\t\t},
\t\t\t['mac'],
""",
 """\t\tif (!staticLeases && !leaseHintShown && trafficData.data.length) {
\t\t\tleaseHintShown = true;
\t\t\tui.addNotification(null, E('p', _('No DHCP static lease configured, listing every host.')));
\t\t}

\t\tconst hostData = this.query(
\t\t\tfunction(c, r) {
\t\t\t\t// 屏蔽没有归属到终端的记录（nlbwmon 的 MAC 全零）：这类行就是
\t\t\t\t// 旧版前端里的「其他」，会把休眠设备、路由器自身和上游侧流量
\t\t\t\t// 混成一条，点开也只有一坨分不清的数。
\t\t\t\treturn ((r[c.rx_bytes] > 0 || r[c.tx_bytes] > 0) &&
\t\t\t\t        String(r[c.mac]).toUpperCase() !== '00:00:00:00:00:00');
\t\t\t},
\t\t\t['mac'],
"""),
# 5) key 只留给饼图标签（大写好看），锚点另取 ref 保留数据库原值
("""\t\tfor (let rec of hostData) {
\t\t\tconst mac = rec.mac.toUpperCase();
\t\t\tconst key = (mac !== '00:00:00:00:00:00') ? mac : rec.ip;
\t\t\tconst dns = hostInfo[mac] ? hostInfo[mac].name : null;
""",
 """\t\tfor (let rec of hostData) {
\t\t\tconst mac = rec.mac.toUpperCase();
\t\t\tconst hasMac = (mac !== '00:00:00:00:00:00');
\t\t\tconst key = hasMac ? mac : rec.ip;
\t\t\t// 明细表拿 href 里的值去比对原始记录（r[c.mac] === key || r[c.ip] === key），
\t\t\t// 而 nlbwmon 的 MAC 是小写、key 是大写，直接比会全部落空，弹窗就剩「无数据」。
\t\t\t// 锚点单独取 ref，保留数据库原值。
\t\t\tconst ref = hasMac ? rec.mac : rec.ip;
\t\t\tconst dns = (hostInfo[mac] ? hostInfo[mac].name : null) || hostNames[rec.ip] || null;
"""),
# 6) IP 列：锚点用 ref，文案仍用大写 MAC / IP
("""\t\t\t\tE('a', {
\t\t\t\t\t'href':         '#' + rec.mac,
\t\t\t\t\t'data-col':     'ip',
\t\t\t\t\t'data-tooltip': _('Source IP')
\t\t\t\t}, (mac !== '00:00:00:00:00:00') ? mac : _('other')),
""",
 """\t\t\t\tE('a', {
\t\t\t\t\t'href':         '#' + ref,
\t\t\t\t\t'data-col':     'ip',
\t\t\t\t\t'data-tooltip': _('Source IP')
\t\t\t\t}, hasMac ? mac : (rec.ip || _('other'))),
"""),
# 7) 协议列：同一个锚点，否则两列点开的明细不一样
("""E('a', {
\t\t\t\t\t'href':         '#' + rec.mac,
\t\t\t\t\t'data-col':     'layer7',
""",
 """E('a', {
\t\t\t\t\t'href':         '#' + ref,
\t\t\t\t\t'data-col':     'layer7',
"""),
# 8) 客户端明细弹窗（点击 MAC/IP 弹出的 IPv4/IPv6 流量表）改为分页渲染，每页 10 条
("""\t\tcbi_update_table(tooltip.lastElementChild, rows);""",
 """\t\trenderDetailPagedTable(tooltip.querySelector('table'), rows, { page: 1, size: 10 });"""),
]

for old, new in pairs:
    n = src.count(old)
    if n != 1:
        raise SystemExit("ERROR: anchor found %d times, expected 1:\n%s" % (n, old))
for old, new in pairs:
    src = src.replace(old, new)
open(p, 'w', encoding='utf-8', newline='').write(src)
print("patched OK")
PYEOF
	then
		echo "!! nlbwmon: display.js patch FAILED (upstream format changed); static-lease filter not applied"
		exit 1
	fi
else
	echo "!! nlbwmon: display.js not found under feeds/luci; static-lease filter not applied"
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

# 无线已连接站点排序：主界面“已连接站点”、WIFI 客户端历史记录、网络 -> 无线设置
# 先按无线接口顺序 phy0-ap0 -> phy1-ap0（同类按 phy/ap 编号升序），同一接口内再按
# 主机 IPv4 地址升序，无 IPv4 的设备排在组内最后；WIFI 历史记录中未连接的历史站点
# 保持原有按最近发现时间倒序。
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
HISTORY_JS = "./feeds/luci/applications/luci-app-wifihistory/htdocs/luci-static/resources/view/status/wifihistory.js"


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

# 3) WIFI 客户端历史记录（wifihistory.js）
patch(HISTORY_JS, [
	("return view.extend({", HELPERS + "return view.extend({"),
	("\t\t/* Sort connected stations first, then by most recently seen */\n"
	 "\t\tstations.sort((a, b) => {\n"
	 "\t\t\tif (a.connected !== b.connected)\n"
	 "\t\t\t\treturn a.connected ? -1 : 1;\n\n"
	 "\t\t\treturn (b.last_seen || 0) - (a.last_seen || 0);\n"
	 "\t\t});",
	 "\t\t/* 已连接站点先按无线接口 phy0-ap0 → phy1-ap0，再按主机 IPv4 升序；\n"
	 "\t\t * 历史（未连接）站点保持按最近发现时间倒序。 */\n"
	 "\t\tstations.sort((a, b) => {\n"
	 "\t\t\tif (a.connected !== b.connected)\n"
	 "\t\t\t\treturn a.connected ? -1 : 1;\n\n"
	 "\t\t\tif (a.connected)\n"
	 "\t\t\t\treturn wifiStationCompare(a.ifname, a.ipv4, a.mac, b.ifname, b.ipv4, b.mac);\n\n"
	 "\t\t\treturn (b.last_seen || 0) - (a.last_seen || 0);\n"
	 "\t\t});"),
])

print("wifi-station-sort: connected stations ordered by phy0-ap0 -> phy1-ap0 then IPv4 ascending")
PY_WIFI_SORT
then
	echo "!! wifi-station-sort: patch NOT applied (upstream format changed); station ordering unchanged"
	exit 1
fi

#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

#安装和更新软件包
UPDATE_PACKAGE() {
	local PKG_NAME=$1
	local PKG_REPO=$2
	local PKG_BRANCH=$3
	local PKG_SPECIAL=$4
	local PKG_LIST=("$PKG_NAME" $5)  # 第5个参数为自定义名称列表
	local REPO_NAME=${PKG_REPO#*/}
	local REPO_PATH="./package/$REPO_NAME"

	echo " "

	# 删除本地可能存在的不同名称的软件包
	for NAME in "${PKG_LIST[@]}"; do
		# 查找匹配的目录
		echo "Search directory: $NAME"
		local FOUND_DIRS=$(find ./feeds/luci/ ./feeds/packages/ -maxdepth 3 -type d -iname "*$NAME*" 2>/dev/null)

		# 删除找到的目录
		if [ -n "$FOUND_DIRS" ]; then
			while read -r DIR; do
				rm -rf "$DIR"
				echo "Delete directory: $DIR"
			done <<< "$FOUND_DIRS"
		else
			echo "Not fonud directory: $NAME"
		fi
	done

	# 克隆 GitHub 仓库
	git clone --depth=1 --single-branch --branch $PKG_BRANCH "https://github.com/$PKG_REPO.git" $REPO_PATH

	# 处理克隆的仓库
	if [[ "$PKG_SPECIAL" == "pkg" ]]; then
		find $REPO_PATH/*/ -maxdepth 3 -type d -iname "*$PKG_NAME*" -prune -exec cp -rf {} ./package \;
		rm -rf $REPO_PATH
	fi
}

# 调用示例
# UPDATE_PACKAGE "OpenAppFilter" "destan19/OpenAppFilter" "master" "" "custom_name1 custom_name2"
# UPDATE_PACKAGE "open-app-filter" "destan19/OpenAppFilter" "master" "" "luci-app-appfilter oaf" 这样会把原有的open-app-filter，luci-app-appfilter，oaf相关组件删除，不会出现coremark错误。

# UPDATE_PACKAGE "包名" "项目地址" "项目分支" "pkg，可选，从大杂烩中单独提取包名插件"
# Argon 主题按 jerrykuku/luci-theme-argon 的 v2.4.8 tag 锁定版本
# （sbwml/luci-theme-argon 的 openwrt-25.12 分支仍停在 2.4.2）。
UPDATE_PACKAGE "argon" "jerrykuku/luci-theme-argon" "v2.4.8"
if [ ! -f "./package/luci-theme-argon/Makefile" ]; then
	echo "!! argon: luci-theme-argon clone failed or missing Makefile"
	exit 1
fi
if ! grep -q '^PKG_VERSION:=2\.4\.8$' "./package/luci-theme-argon/Makefile"; then
	echo "!! argon: expected luci-theme-argon 2.4.8, got: $(grep -m1 '^PKG_VERSION:=' ./package/luci-theme-argon/Makefile)"
	exit 1
fi
echo "argon: luci-theme-argon pinned to 2.4.8 (jerrykuku/luci-theme-argon v2.4.8)"

# Argon 配置应用：jerrykuku/luci-app-argon-config v2.5.0-beta.1
# （与 luci-theme-argon v2.4.8 配套，提供 Argon 配色/壁纸/登录样式等设置页）
UPDATE_PACKAGE "argon-config" "jerrykuku/luci-app-argon-config" "v2.5.0-beta.1"
if [ ! -f "./package/luci-app-argon-config/Makefile" ] || [ ! -f "./package/luci-app-argon-config/root/etc/config/argon" ]; then
	echo "!! argon-config: luci-app-argon-config clone failed or incomplete"
	exit 1
fi
echo "argon-config: luci-app-argon-config pinned to v2.5.0-beta.1 (jerrykuku/luci-app-argon-config)"
UPDATE_PACKAGE "aurora" "eamonxg/luci-theme-aurora" "master"
UPDATE_PACKAGE "aurora-config" "eamonxg/luci-app-aurora-config" "master"
UPDATE_PACKAGE "fluent" "LazuliKao/luci-theme-fluent" "main"
UPDATE_PACKAGE "footstrap" "VizzleTF/luci-theme-footstrap" "main"
UPDATE_PACKAGE "kucat" "sirpdboy/luci-theme-kucat" "master"
UPDATE_PACKAGE "kucat-config" "sirpdboy/luci-app-kucat-config" "master"
UPDATE_PACKAGE "shadcn" "eamonxg/luci-theme-shadcn" "main"

UPDATE_PACKAGE "momo" "nikkinikki-org/OpenWrt-momo" "main"
UPDATE_PACKAGE "nikki" "nikkinikki-org/OpenWrt-nikki" "main"
UPDATE_PACKAGE "openclash" "vernesong/OpenClash" "dev" "pkg"
UPDATE_PACKAGE "passwall" "Openwrt-Passwall/openwrt-passwall" "main" "pkg"
UPDATE_PACKAGE "passwall2" "Openwrt-Passwall/openwrt-passwall2" "main" "pkg"

UPDATE_PACKAGE "easytier" "EasyTier/luci-app-easytier" "main"
UPDATE_PACKAGE "qmodem" "FUjr/QModem" "main"
UPDATE_PACKAGE "viking" "VIKINGYFY/packages" "main" "" "axonhub diskmanager gecoosac miniupnpd sing-box luci-app-homeproxy luci-app-timewol luci-app-upnp luci-app-wolplus luci-app-wolultra"

UPDATE_PACKAGE "diskman" "sbwml/luci-app-diskman" "main"
UPDATE_PACKAGE "mosdns" "sbwml/luci-app-mosdns" "v5" "" "v2dat"
UPDATE_PACKAGE "openlist2" "sbwml/luci-app-openlist2" "main"
UPDATE_PACKAGE "qbittorrent" "sbwml/luci-app-qbittorrent" "master" "" "qt6base qt6tools rblibtorrent"
UPDATE_PACKAGE "quickfile" "sbwml/luci-app-quickfile" "main"

UPDATE_PACKAGE "ddns-go" "sirpdboy/luci-app-ddns-go" "main"
UPDATE_PACKAGE "netspeedtest" "sirpdboy/netspeedtest" "main" "" "homebox ookla-speedtest"
UPDATE_PACKAGE "netwizard" "sirpdboy/luci-app-netwizard" "main"
UPDATE_PACKAGE "timecontrol" "sirpdboy/luci-app-timecontrol" "main"

UPDATE_PACKAGE "natmapt" "muink/openwrt-natmapt" "master"
UPDATE_PACKAGE "stuntman" "muink/openwrt-stuntman" "master"
UPDATE_PACKAGE "luci-app-natmapt" "muink/luci-app-natmapt" "master"

UPDATE_PACKAGE "airpi3000m-fancontrol" "LianXia233/luci-app-airpi3000m-fancontrol" "main"
UPDATE_PACKAGE "chfs" "LianXia233/luci-app-chfs" "main"
UPDATE_PACKAGE "fm350" "LianXia233/luci-app-fm350" "main"
UPDATE_PACKAGE "h5000m-netmode" "LianXia233/luci-app-h5000m-netmode" "main"
UPDATE_PACKAGE "mt5700" "LianXia233/luci-app-mt5700" "main"
UPDATE_PACKAGE "mt5700m" "LianXia233/luci-app-mt5700m" "main"
UPDATE_PACKAGE "netmonitor" "LianXia233/luci-app-netmonitor" "main"
UPDATE_PACKAGE "qmodem-generic" "LianXia233/luci-app-qmodem-generic" "main"

#更新软件包版本
UPDATE_VERSION() {
	local PKG_NAME=$1
	local PKG_MARK=${2:-false}
	local PKG_FILES=$(find ./package/ ./feeds/packages/ -maxdepth 3 -type f -wholename "*/$PKG_NAME/Makefile")

	if [ -z "$PKG_FILES" ]; then
		echo "$PKG_NAME not found!"
		return
	fi

	echo -e "\n$PKG_NAME version update has started!"

	for PKG_FILE in $PKG_FILES; do
		local PKG_REPO=$(grep -Po "PKG_SOURCE_URL:=https://.*github.com/\K[^/]+/[^/]+(?=.*)" $PKG_FILE)
		local PKG_TAG=$(curl -sL "https://api.github.com/repos/$PKG_REPO/releases" | jq -r "map(select(.prerelease == $PKG_MARK)) | first | .tag_name")

		local OLD_VER=$(grep -Po "PKG_VERSION:=\K.*" "$PKG_FILE")
		local OLD_URL=$(grep -Po "PKG_SOURCE_URL:=\K.*" "$PKG_FILE")
		local OLD_FILE=$(grep -Po "PKG_SOURCE:=\K.*" "$PKG_FILE")
		local OLD_HASH=$(grep -Po "PKG_HASH:=\K.*" "$PKG_FILE")

		local PKG_URL=$([[ "$OLD_URL" == *"releases"* ]] && echo "${OLD_URL%/}/$OLD_FILE" || echo "${OLD_URL%/}")

		local NEW_VER=$(echo $PKG_TAG | sed -E 's/[^0-9]+/\./g; s/^\.|\.$//g')
		local NEW_URL=$(echo $PKG_URL | sed "s/\$(PKG_VERSION)/$NEW_VER/g; s/\$(PKG_NAME)/$PKG_NAME/g")
		local NEW_HASH=$(curl -sL "$NEW_URL" | sha256sum | cut -d ' ' -f 1)

		echo "old version: $OLD_VER $OLD_HASH"
		echo "new version: $NEW_VER $NEW_HASH"

		if [[ "$NEW_VER" =~ ^[0-9].* ]] && dpkg --compare-versions "$OLD_VER" lt "$NEW_VER"; then
			sed -i "s/PKG_VERSION:=.*/PKG_VERSION:=$NEW_VER/g" "$PKG_FILE"
			sed -i "s/PKG_HASH:=.*/PKG_HASH:=$NEW_HASH/g" "$PKG_FILE"
			echo "$PKG_FILE version has been updated!"
		else
			echo "$PKG_FILE version is already the latest!"
		fi
	done
}

#UPDATE_VERSION "软件包名" "测试版，true，可选，默认为否"
#UPDATE_VERSION "sing-box"

#引入私有扩展脚本
if [ -f "$GITHUB_WORKSPACE/Scripts/PRIVATE.sh" ]; then
	source "$GITHUB_WORKSPACE/Scripts/PRIVATE.sh"
fi

# Honk（kenzok8/openwrt-honk）：仓库里 honk 与 luci-app-honk 是两个并列的包，
# 没有大杂烩目录，整仓克隆后分别拷进 ./package。
# 两个包的 Build/Compile 都是空的：honk 核心和 Doona 面板都是预编译归档，
# Makefile 里已经把下载地址钉死在不可变的 release tag（HONK_SOURCE_TAG）上，
# 连同 sha256 一起写死，所以既不需要 Zig / Rust / Node 工具链，也不需要
# generated-stage.mk 之类的覆盖文件，直接 feed 式下载即可。
# 依赖：内核开完整 DWARF（CONFIG_KERNEL_DEBUG_INFO=y 且 REDUCED=n，见 Config-Athena*.txt），
#       honk-btf 用 pahole 从 vmlinux 抽 BTF；v2ray-geoip / v2ray-geosite 由 v2ray-geodata 提供。
# 只有基础配置里开了 CONFIG_PACKAGE_honk=y 的 profile（AthenaDocker / AthenaNoDocker）
# 才克隆；NoWifi-ZNM2&360V6 不编译 honk，源码和 honk-btf 都不必进构建树。
HONK_ENABLED=0
if [ "${WRT_HONK:-0}" = "1" ]; then
	HONK_ENABLED=1
elif [ -n "${WRT_BASE:-}" ] && grep -qx 'CONFIG_PACKAGE_honk=y' "$GITHUB_WORKSPACE/Config/$WRT_BASE.txt" 2>/dev/null; then
	HONK_ENABLED=1
fi

if [ "$HONK_ENABLED" = "1" ]; then
	HONK_REPO="./openwrt-honk"
	if [ ! -d "./package/honk" ] || [ ! -d "./package/luci-app-honk" ]; then
		rm -rf "$HONK_REPO"
		git clone --depth=1 --single-branch --branch main \
			https://github.com/kenzok8/openwrt-honk.git "$HONK_REPO"
		for HONK_PKG in honk luci-app-honk; do
			rm -rf "./package/$HONK_PKG"
			cp -a "$HONK_REPO/$HONK_PKG" "./package/$HONK_PKG"
		done
		rm -rf "$HONK_REPO"
		echo "Honk packages installed from kenzok8/openwrt-honk"
	else
		echo "./package/honk already exists; skip cloning Honk"
	fi

	# honk-btf：本仓库自带的包，内核编完后用 pahole 从 $(LINUX_DIR)/vmlinux 抽 detached BTF。
	# 不能直接把 BTF 开进内核：jdcloud_re-cs-02 的内核槽位只有 6 MiB，.BTF 会进 rodata 撑破 Image。
	if [ -d "$GITHUB_WORKSPACE/packages/honk-btf" ]; then
		rm -rf "./package/honk-btf"
		mkdir -p ./package
		cp -a "$GITHUB_WORKSPACE/packages/honk-btf" "./package/honk-btf"
		echo "honk-btf package staged from repository"
	else
		echo "!! packages/honk-btf missing; honk will report BTF missing"
	fi
else
	echo "honk: disabled for ${WRT_CONFIG:-current profile}; skip honk / luci-app-honk / honk-btf"
fi

# DDNSTO 仓库包含 ddnsto 后端和 luci-app-ddnsto
DDNSTO_DIR="./package/ddnsto"
if [ ! -d "$DDNSTO_DIR" ]; then
	git clone --depth=1 --single-branch --branch main \
		https://github.com/linkease/ddnsto-openwrt-package.git "$DDNSTO_DIR"
else
	echo "$DDNSTO_DIR already exists; skip cloning DDNSTO"
fi

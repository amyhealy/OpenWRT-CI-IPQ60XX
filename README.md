# OpenWRT-CI-IPQ60XX

基于 GitHub Actions 的云编译项目：为 qualcommax ipq60xx 平台的 京东云雅典娜（RE-CS-02）、兆能 ZN-M2、奇虎 360V6 出 ImmortalWrt 固件，包含 Docker / NoDocker 与 NoWifi（无无线）配置。

源码：`https://github.com/VIKINGYFY/immortalwrt.git`，分支 `owrt`（内核随上游更新）。

## 设备对照

| 设备 | target / subtarget | 配置符号 | 无线 |
| --- | --- | --- | --- |
| 京东云 雅典娜 RE-CS-02 | `qualcommax/ipq60xx` | `jdcloud_re-cs-02` | IPQ6010 内置 2×2 双频 + QCN9074 4×4 5G（Wi-Fi 6，AX6600） |
| 兆能 ZN-M2 | `qualcommax/ipq60xx` | `zn_m2` | IPQ6000 NoWifi |
| 奇虎 360V6 | `qualcommax/ipq60xx` | `qihoo_360v6` | IPQ6000 NoWifi |

雅典娜的 `RE-CS-02` 对应配置符号 `jdcloud_re-cs-02`，固件设备名按配置区分：Docker 配置为 `AthenaDocker`，NoDocker 配置为 `AthenaNoDocker`；ZN-M2 与 360V6 共用 `NoWifi-ZNM2&360V6` 配置，但会分别生成各自设备的固件。NoWifi 配置已将 `kmod-ath11k` 等无线驱动设为 `n`，固件不含无线功能，仅作有线路由使用。

## 固件配置

| 项目名 | 配置文件 | 说明 |
| --- | --- | --- |
| `IPQ60XX-AthenaDocker` | `Config/Config-AthenaDocker.txt` | 雅典娜专用，含 Docker（dockerman） |
| `IPQ60XX-AthenaNoDocker` | `Config/Config-AthenaNoDocker.txt` | 雅典娜专用，不含 Docker |
| `IPQ60XX-NoWifi-ZNM2&360V6` | `Config/Config-ZNM2&360V6.txt` | ZN-M2 / 360V6 共用，无无线 |

固件命名：`<日期YYMMDD>-<设备名>-<镜像类型>-<时间HHMMSS>.<后缀>`，设备名固定为 `ZNM2`、`360V6`、`AthenaDocker`（Docker 配置）、`AthenaNoDocker`（NoDocker 配置），例如 `261227-ZNM2-squashfs-sysupgrade-093755.bin`、`261227-360V6-squashfs-factory-093755.ubi`、`261227-AthenaDocker-squashfs-sysupgrade-093755.bin`、`261227-AthenaNoDocker-squashfs-sysupgrade-093755.bin`；Release 标题为 `261227-ZNM2&360V6-093755` / `261227-AthenaDocker-093755` / `261227-AthenaNoDocker-093755`，Config 与 manifest 同步为 `Config-ZNM2-360V6-261227-093755.txt`、`ZNM2-360V6-261227-093755.manifest`、`Config-AthenaDocker-261227-093755.txt`、`AthenaDocker-261227-093755.manifest`、`Config-AthenaNoDocker-261227-093755.txt`、`AthenaNoDocker-261227-093755.manifest`。

默认登录地址 `192.168.10.1`，主机名 `OWRT`。

Release 的 tag 为 `YYMMDD-排序位-HHMMSS-设备名`（如 `270101-5-043029-AthenaNoDocker`、`270101-4-043032-AthenaDocker`、`270101-3-043041-ZNM2&360V6`），按名称倒序展示即先按日期倒序；同一天内按排序位倒序排列设备：`AthenaNoDocker`(5) → `AthenaDocker`(4) → `ZNM2&360V6`(3) → `R7800`(2) → `Acrh17`(1)，同一设备再按时间倒序。

`nlbwmon` 与 `vnstat` 不在项目中预置固定配置，刷机后直接使用包自带的默认配置文件（`/etc/config/nlbwmon`、`/etc/config/vnstat`、`/etc/vnstat.conf`）；需要调整时在 LuCI 页面中修改即可。

HomeProxy 面板固定为 [MetaCubeXD](https://github.com/MetaCubeX/metacubexd) v1.281.1：`Scripts/Handles.sh` 在编译前把 `luci-app-homeproxy` 包内的 `/etc/homeproxy/dashboard` 换成 MetaCubeXD（官方 `compressed-dist.tgz`，校验 SHA256），并在 `generate_client.uc` 中启用 sing-box 原生 Clash REST API（`0.0.0.0:9090`，密钥复用 HomeProxy 的 Dashboard API 密钥），同时让 `update_resources.sh` 不再用 sing-box 官方面板覆盖，资源管理页只保留 `geoip`/`geosite` 规则集（不再显示或更新「仪表盘」条目）。刷机后可在 LuCI 的 HomeProxy → 客户端设置 → Dashboard 点「打开面板」访问 `http://<设备IP>:<dashboard_port>/dashboard/`。

## 插件来源

本项目启用的定制插件统一来自 [amyhealy/packages](https://github.com/amyhealy/packages)（`main` 分支）：`Scripts/Packages.sh` 克隆该仓库后，把每个含 `Makefile` 的顶层目录复制到 `./package/<包名>`，并先删除上游 feeds 中的同名包目录与 `package/feeds` 软链，避免同名包重复定义。目前包含：

- `luci-theme-argon`、`luci-app-argon-config`（Argon 主题与默认配色）
- `nlbwmon`、`luci-app-nlbwmon`（自定义协议表、总流量/今日流量/最后一次连接列、每日流量柱状图）
- `vnstat2`、`luci-app-vnstat2`（无线接口自动纳入监控、重启假流量修复）
- `luci-app-wifihistory`（已连接站点按接口与 IPv4 排序）
- `ddns-go`、`luci-app-ddns-go`（菜单精简为「基础设置」+ Log）

其余未定制的第三方插件仍由 `Scripts/Packages.sh` 从上游仓库拉取；`Scripts/Handles.sh` 只保留菜单顺序/位置适配、HomeProxy 的 MetaCubeXD 面板/Clash API 适配与未被 `amyhealy/packages` 收录的包补丁，`Scripts/Settings.sh` 只保留内核补丁与 router-tool 端口概览覆盖文件。

## 致谢

项目骨架来自 [VIKINGYFY/OpenWRT-CI](https://github.com/VIKINGYFY/OpenWRT-CI)，上游为 [VIKINGYFY/openwrt-ci](https://github.com/VIKINGYFY/openwrt-ci)，MIT 许可。

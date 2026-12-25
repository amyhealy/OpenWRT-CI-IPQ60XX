# OpenWRT-CI-IPQ60XX

基于 GitHub Actions 的云编译项目：为 qualcommax ipq60xx 平台的 京东云雅典娜（RE-CS-02）、兆能 ZN-M2、奇虎 360V6 出 ImmortalWrt 固件，包含 Docker / NoDocker 与 NoWifi（无无线）配置。

源码：`https://github.com/VIKINGYFY/immortalwrt.git`，分支 `owrt`（内核随上游更新）。

## 设备对照

| 设备 | target / subtarget | 配置符号 | 无线 |
| --- | --- | --- | --- |
| 京东云 雅典娜 RE-CS-02 | `qualcommax/ipq60xx` | `jdcloud_re-cs-02` | IPQ6010 内置 2×2 双频 + QCN9074 4×4 5G（Wi-Fi 6，AX6600） |
| 兆能 ZN-M2 | `qualcommax/ipq60xx` | `zn_m2` | IPQ6000 内置 2×2 双频（Wi-Fi 6，AX1800） |
| 奇虎 360V6 | `qualcommax/ipq60xx` | `qihoo_360v6` | IPQ6000 内置 2×2 双频（Wi-Fi 6，AX1800） |

雅典娜的 `RE-CS-02` 对应配置符号 `jdcloud_re-cs-02`，固件文件名里出现 `AthenaDocker` / `AthenaNoDocker` 是项目名；ZN-M2 与 360V6 共用 `NoWifi-ZNM2&360V6` 配置，但会分别生成各自设备的固件。NoWifi 配置已将 `kmod-ath11k` 等无线驱动设为 `n`，固件不含无线功能，仅作有线路由使用。

## 固件配置

| 项目名 | 配置文件 | 说明 |
| --- | --- | --- |
| `IPQ60XX-AthenaDocker` | `Config/Config-AthenaDocker.txt` | 雅典娜专用，含 Docker（dockerman）、Honk |
| `IPQ60XX-AthenaNoDocker` | `Config/Config-AthenaNoDocker.txt` | 雅典娜专用，不含 Docker，含 Honk、OpenList、qBittorrent、VLMCSD、DDNS-GO、DDNSTO |
| `IPQ60XX-NoWifi-ZNM2&360V6` | `Config/Config-ZNM2&360V6.txt` | ZN-M2 / 360V6 共用，无无线，不含 Docker 与 Honk，含 DDNS-GO、DDNSTO、VLMCSD、WOL Ultra |

固件命名：`Qualcommax-IPQ60XX-<设备名>-owrt-<日期-时间>-<镜像类型>.<后缀>`，设备名固定为 `ZNM2`、`360V6`、`Athena`，例如 `Qualcommax-IPQ60XX-ZNM2-owrt-26.12.25-10.27.16-squashfs-sysupgrade.bin`、`Qualcommax-IPQ60XX-360V6-owrt-26.12.25-10.27.16-squashfs-factory.ubi`、`Qualcommax-IPQ60XX-Athena-owrt-26.12.25-10.27.19-squashfs-sysupgrade.bin`。

默认登录地址 `192.168.10.1`，主机名 `OWRT`。

## 致谢

项目骨架来自 [VIKINGYFY/OpenWRT-CI](https://github.com/VIKINGYFY/OpenWRT-CI)，上游为 [VIKINGYFY/openwrt-ci](https://github.com/VIKINGYFY/openwrt-ci)，MIT 许可。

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
| `IPQ60XX-AthenaDocker` | `Config/Config-AthenaDocker.txt` | 雅典娜专用，含 Docker（dockerman）、Honk |
| `IPQ60XX-AthenaNoDocker` | `Config/Config-AthenaNoDocker.txt` | 雅典娜专用，不含 Docker |
| `IPQ60XX-NoWifi-ZNM2&360V6` | `Config/Config-ZNM2&360V6.txt` | ZN-M2 / 360V6 共用，无无线 |

固件命名：`<设备名>-<镜像类型>-<日期-时间>.<后缀>`，设备名固定为 `ZNM2`、`360V6`、`AthenaDocker`（Docker 配置）、`AthenaNoDocker`（NoDocker 配置），日期时间格式 `YYYYMMDD-HH.MM.SS`，例如 `ZNM2-squashfs-sysupgrade-20261225-17.31.01.bin`、`360V6-squashfs-factory-20261225-17.31.01.ubi`、`AthenaDocker-squashfs-sysupgrade-20261225-17.31.01.bin`、`AthenaNoDocker-squashfs-sysupgrade-20261225-17.31.01.bin`；Release 标题为 `ZNM2&360V6-squashfs-sysupgrade-20261225-17.31.01` / `AthenaDocker-squashfs-sysupgrade-20261225-17.31.01` / `AthenaNoDocker-squashfs-sysupgrade-20261225-17.31.01`，Config 与 manifest 同步为 `Config-ZNM2-360V6-20261225-17.31.01.txt`、`ZNM2-360V6-20261225-17.31.01.manifest`、`Config-AthenaDocker-20261225-17.31.01.txt`、`AthenaDocker-20261225-17.31.01.manifest`、`Config-AthenaNoDocker-20261225-17.31.01.txt`、`AthenaNoDocker-20261225-17.31.01.manifest`。

默认登录地址 `192.168.10.1`，主机名 `OWRT`。

## 致谢

项目骨架来自 [VIKINGYFY/OpenWRT-CI](https://github.com/VIKINGYFY/OpenWRT-CI)，上游为 [VIKINGYFY/openwrt-ci](https://github.com/VIKINGYFY/openwrt-ci)，MIT 许可。

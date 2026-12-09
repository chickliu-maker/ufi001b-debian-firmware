# UFI001B Debian 小服务器固件

为 UFI001B（Qualcomm MSM8916 / Snapdragon 410，512MB RAM，4GB eMMC，WCN3620 Wi-Fi/BT，LTE Cat 4）制作的 Debian 13 (trixie) arm64 小服务器固件。

## 下载

在 [Releases](../../releases) 里下载：

- `ufi001b-debian-20261209.zip` — 主固件包（276MB，含全部刷机文件与一键刷机脚本）
- `ufi001b-sim-alt.zip` — 备选 boot 分区：主固件刷完后若物理 SIM 不识别，只刷这个 boot 分区即可（SIM 选择脚 gpio2 极性相反，其余完全一致）

校验：主固件 zip 的 SHA256 为 `01ee3fc5a3b4a5b4d65852c86c0d1c5d5efae9da4508acc21f06c0e47bb2a0b2`（288,587,707 字节），包内另有 SHA256SUMS；备选包 `ufi001b-sim-alt.zip` 的 SHA256 为 `9304e95d002a82ebbb919cd5f6e460abd2b4ce393d5870dcc0f8d0633a51bb7c`（9,029,448 字节）。下载后先核对 SHA256 再刷机。

## 固件内容

- Debian 13 (trixie) arm64 + 主线内核 6.12.1-msm8916（DTB 为 `msm8916-thwc-ufi001c`，覆盖 UFI001B/001C）+ lk1st 引导
- 预装：SSH、ModemManager（4G）、NetworkManager、WireGuard、nftables、ZRAM 512MB、USB RNDIS 网口、Wi-Fi 热点
- 首次开机自动把 rootfs 扩满整张 eMMC
- 可选 Docker：系统内运行 `install-docker.sh`（512MB 内存只适合小容器）

默认信息：

| 项目 | 值 |
|---|---|
| 登录 | `root` / `1313144`（密码公开，登录后建议改掉） |
| USB 网口（RNDIS） | `192.168.68.1`（插电脑自动分配） |
| Wi-Fi 热点 | SSID `UFI001B` / 密码 `ufi001b123`（`192.168.69.1`） |
| 串口 | ttyMSM0, 115200 |

## 刷机

两种刷法：

1. **纯 adb/fastboot 菜单脚本（推荐先试）**：原厂系统开 USB 调试，双击包内 `一键刷入工具.bat`（Windows，platform-tools 已内置；Linux/macOS 用 `flash-menu.sh`）选「1. 首次安装」：adb 进 fastboot → 刷 lk1st → 自动用 `oem dump` 备份 NV 分区到 `work/` → 刷 GPT/引导链 → 回刷 NV → 刷 boot/rootfs。原厂 fastboot 若拒绝刷 aboot，脚本会在擦除任何分区之前停止，改走第 2 种。
2. **EDL 脚本**：进 9008 后用包内 `EDL救砖/EDL备份.bat` 全盘备份，再 `EDL救砖/EDL刷入.bat`（需 bkerler/edl 与 9008 驱动）。

完整步骤与救砖方法见 [刷机指南.md](刷机指南.md)。两种刷法都会备份射频分区（modemst1/modemst2/fsg/persist 等，含 IMEI 与射频校准），备份文件请另行保存。

注意：仅适用于 eMMC 版 MSM8916 板子（丝印 `UFI001B_MB_V01/V02` 或 `UFI001C`）；NAND 版或 ASR1802 等山寨芯片不能刷。SIM 不识别时先试备选 boot 分区（见上）。

## 构建

`builder/` 目录是构建脚本（基于 [kinsamanka/OpenStick-Builder](https://github.com/kinsamanka/OpenStick-Builder)，含 UFI001B 适配：lk1st 的 `LK2ND_COMPATIBLE=thwc,ufi001c`、4GB eMMC 的 GPT、Debian 13 + postmarketOS 6.12.1 内核、服务器向 rootfs 配置）。构建流程：`build_hyp_aboot.sh` → `extract_fw.sh` → mmdebstrap 建 rootfs（见 `scripts/setup.sh` 与 `scripts/configure_rootfs.sh`）→ `build_gt.sh` → `build_images.sh`。

## 来源与致谢

- 内核：[msm8916-mainline](https://github.com/msm8916-mainline) / postmarketOS `linux-postmarketos-qcom-msm8916`
- 引导：msm8916-mainline lk2nd（lk1st）+ qhypstub，DragonBoard 410c 引导固件（rpm/sbl1/tz）
- 构建框架：kinsamanka/OpenStick-Builder；板级参考：akbar-npj/msm8916-openwrt 的 generic-ufi001b
- 本固件尚未在实物上刷机验证，刷机风险自负；EDL 9008 可救砖，前提是已备份原厂固件

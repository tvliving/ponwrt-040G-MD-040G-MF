# 构建台账 fw-20261217-040436-13

- 编译时间：2026-12-17 12:04（北京时间）
- CI 链接：https://github.com/tvliving/ponwrt-040G-MD-040G-MF/actions/runs/49936085286

## 固件特性
- 机型：Nokia Bell XG-140G-TF (UBI)，移植自 jiang123574/OpenWRT-CI-040G-MD-140G-TF-ITB
- 主题：Argon（默认，与主仓库一致）；包体系：IPK/opkg
- 插件/配置：跟随主仓库 MD/MF 双机型正式版（seed.config + prepare.sh）
- 内核补丁：931 WAN IPv6/PPPoE 卸载修复、971 SkyHigh NAND 修复、960-964 硬件卸载调优
- 网络：fq qdisc / RPS 自适应 / performance 定频 / PPE bind_rate=2 / conntrack 压缩 65536
- 光猫：naoki66 ONU 栈 + QModem + 光猫一键配置 + 短信转发
- 代理：PassWall + Xray（其余内核显式关闭）
- 共享：ksmbd + U 盘/移动硬盘挂盘；UPnP 修复版 / AdGuardHome / udpxy / SmartDNS / SQM

## 构建明细

### xg-140g-tf

- 固件: arioha-xg-140g-tf-R03-B26-12-17.itb
- SHA256: bd9b06800dd79fcb8053923b3efb4f6323ae2b1f6a4109881555c73e9de856fb
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: nokia_xg-140g-tf-ubi（airoha/an7581）


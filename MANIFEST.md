# 构建台账 fw-20261222-054148-18

- 编译时间：2026-12-22 13:41（北京时间）
- CI 链接：https://github.com/tvliving/ponwrt-040G-MD-040G-MF/actions/runs/50933453317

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

- 固件: arioha-xg-140g-tf-R03-B26-12-22.itb
- SHA256: eac93afb409531f633e061be18ae2604066fd2f7f9e2dc1ab2eb2fd8a3f0505b
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt 22ef18f93797d21144bf9d47aac69e314372ee30（2026-12-19T20:53:55+08:00）
- Profile: nokia_xg-140g-tf-ubi（airoha/an7581）


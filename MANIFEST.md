# 构建台账 fw-20261224-100537-19

- 编译时间：2026-12-24 18:05（北京时间）
- CI 链接：https://github.com/tvliving/ponwrt-040G-MD-040G-MF/actions/runs/51526392030

## 固件特性
- 机型：FiberHome HG5382A（AN7581，parallel NAND + UBI + fitblk）
- 上游：pbs05/ponwrt master 最新（本次现拉，含 12-16 之后全部修复，内核 6.18.67）
- 主题：Argon（默认）；包体系：IPK/opkg；插件跟随 MD/MF 正式版
- 内核补丁：931/971/960-964 卸载调优 + CMA 16MB
- 网络：fq qdisc / RPS / performance 定频 / PPE bind_rate=2 / conntrack 65536
- 光猫：naoki66 ONU 栈 + QModem + 一键配置 + 短信转发；代理：PassWall + Xray
- 共享：ksmbd + U 盘挂盘；UPnP / AdGuardHome / udpxy / SmartDNS / SQM

## 构建明细

### fiberhome_hg5382a

- 固件: arioha-fiberhome_hg5382a-R03-B26-12-24.itb
- SHA256: 392eb57156fe0ec125d1a07f9f1cafd2ed8b06cc91cc103af955f08bd6977c06
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: fiberhome_hg5382a（airoha/an7581）


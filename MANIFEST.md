# 构建台账 fw-20261231-032358-23

- 编译时间：2026-12-31 11:23（北京时间）
- CI 链接：https://github.com/tvliving/ponwrt-040G-MD-040G-MF/actions/runs/52858082005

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

- 固件: arioha-fiberhome_hg5382a-R03-B26-12-31.itb
- SHA256: d2c1bff085d6e2fd09a769e46392b7c6e6f1464aadc84db1868e220c35316b8c
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: fiberhome_hg5382a（airoha/an7581）


# 构建台账 fw-20261222-102920-23

- 编译时间：2026-12-22 18:29（北京时间）
- CI 链接：https://github.com/tvliving/ponwrt-040G-MD-040G-MF/actions/runs/50997598580

## 固件特性
- 机型：Nokia XG-140G-MF (UBI)，基于 jzhou404gmail/openwrt_XG-140G-MF 的 040G-MF 修复新建 profile
- 主题：Argon（默认，与主仓库一致）；包体系：IPK/opkg
- 插件/配置：跟随主仓库 MD/MF 双机型正式版（seed.config + prepare.sh）
- 内核补丁：931/971/960-964 全量调优 + 925/926/927 AN7583 RX ring 死锁修复
- 网络：fq qdisc / RPS 自适应 / performance 定频 / PPE bind_rate=2 / conntrack 压缩 65536
- 光猫：naoki66 ONU 栈 + QModem + 光猫一键配置 + 短信转发
- 代理：PassWall + Xray（其余内核显式关闭）
- 共享：ksmbd + U 盘/移动硬盘挂盘；UPnP 修复版 / AdGuardHome / udpxy / SmartDNS / SQM

## 构建明细

### xg-140g-mf

- 固件: arioha-xg-140g-mf-R03-B26-12-22.itb
- SHA256: 14b9898a3b9b8192d6dc105f677511f8a7f64e8c138a58bb077d179d297286a9
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt 22ef18f93797d21144bf9d47aac69e314372ee30（2026-12-19T20:53:55+08:00）
- Profile: nokia_xg-140g-mf-ubi（airoha/an7583）


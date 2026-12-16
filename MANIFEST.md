# 构建台账 fw-20261216-150532-12

- 编译时间：2026-12-16 23:05（北京时间）
- CI 链接：https://github.com/tvliving/ponwrt-040G-MD-040G-MF/actions/runs/49770253861

## 固件特性
- 机型：pbs05/ponwrt master 当前全部 TARGET_DEVICES（an7581 / an7583 / en7523）
- 主题：Argon（默认，与主仓库一致）；包体系：IPK/opkg
- 插件/配置：跟随主仓库 MD/MF 双机型正式版（seed.config + prepare.sh）
- 内核补丁：971 通用 NAND 修复；an758x 额外应用 931 + 960-964 卸载调优
- 网络：fq qdisc / RPS 自适应 / performance 定频 / PPE bind_rate=2 / conntrack 压缩 65536
- 光猫：naoki66 ONU 栈 + QModem + 光猫一键配置 + 短信转发
- 代理：PassWall + Xray（其余内核显式关闭）
- 共享：ksmbd + U 盘/移动硬盘挂盘；UPnP 修复版 / AdGuardHome / udpxy / SmartDNS / SQM

## 构建明细

### airoha_an7581-evb-multievb

- 固件: arioha-airoha_an7581-evb-multievb-R03-B26-12-16.bin
- SHA256: 547357d515b232420b3c661edaa0137a528df2c93ded084896cc626a92c893d4
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: airoha_an7581-evb-multievb（airoha/an7581）

### airoha_an7583-evb-multievb

- 固件: arioha-airoha_an7583-evb-multievb-R03-B26-12-16.bin
- SHA256: 70bfd2ba099264c12acc0afebed14df89e2cc335733571acd6143e5d4b73dfbb
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: airoha_an7583-evb-multievb（airoha/an7583）

### fiberhome_an4475-g2

- 固件: arioha-fiberhome_an4475-g2-R03-B26-12-16.itb
- SHA256: 624ce60ed0fcb82c76753e8ef9bcb975089caec1dbd9cb1048a057f8d1932002
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: fiberhome_an4475-g2（airoha/an7581）

### fiberhome_hg5382a

- 固件: arioha-fiberhome_hg5382a-R03-B26-12-16.itb
- SHA256: 1fd403fd8d183cd45643d934971632a0b552f3b13c1dda1c54d74ae618879829
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: fiberhome_hg5382a（airoha/an7581）

### fiberhome_hg5585f-ct-usb-sfp

- 固件: arioha-fiberhome_hg5585f-ct-usb-sfp-R03-B26-12-16.itb
- SHA256: ec2afdbed4c5211c8ab9be9aa1a2a8a8efed12e6a59dbe1a0f481797ad32c88f
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: fiberhome_hg5585f-ct-usb-sfp（airoha/an7581）

### fiberhome_hg5585f-ct

- 固件: arioha-fiberhome_hg5585f-ct-R03-B26-12-16.itb
- SHA256: 03aa3091dc5174255706b791ba86785d1c4e407dc0280cea25b39fe93b80c553
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: fiberhome_hg5585f-ct（airoha/an7581）

### fiberhome_hg5585f-cu-usb-sfp

- 固件: arioha-fiberhome_hg5585f-cu-usb-sfp-R03-B26-12-16.itb
- SHA256: e47a639ed5094958aad12456b5e81fbf706e2ba83c069a277fa146a379086d55
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: fiberhome_hg5585f-cu-usb-sfp（airoha/an7581）

### fiberhome_hg5585f-cu

- 固件: arioha-fiberhome_hg5585f-cu-R03-B26-12-16.itb
- SHA256: 5acfaf51e77272121b75e0865fd7fa23c8f63ae6a3f91280d3350bc52d32c5c8
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: fiberhome_hg5585f-cu（airoha/an7581）

### gemtek_w1700k-ubi

- 固件: arioha-gemtek_w1700k-ubi-R03-B26-12-16.itb
- SHA256: 31545eeab334e73c233f8a0d9270f27d0e87c1129b1ba52f9ebfe7e075a27b3f
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: gemtek_w1700k-ubi（airoha/an7581）

### gemtek_xg2010g

- 固件: arioha-gemtek_xg2010g-R03-B26-12-16.itb
- SHA256: cc0ccf57f71d3b33dcad4fd2bd01fca7f81128ac548f717a8302be19faf51c5c
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: gemtek_xg2010g（airoha/an7581）

### h3c_hm2004-du

- 固件: arioha-h3c_hm2004-du-R03-B26-12-16.itb
- SHA256: 77237c9ec8ea160c8d39c4132a6e42bbe975f6296b5dfed204a90eec2856fa0b
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: h3c_hm2004-du（airoha/an7581）

### nokia_valyrian

- 固件: arioha-nokia_valyrian-R03-B26-12-16.bin
- SHA256: 066be888bc6d3375ec2fb636db32c8b6a7241b4b501ee34fc29c452b269a7548
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: nokia_valyrian（airoha/an7581）

### nokia_xg-040g-md-ubi-usb-sfp

- 固件: arioha-nokia_xg-040g-md-ubi-usb-sfp-R03-B26-12-16.itb
- SHA256: 572e20145b6005a43a03d90c86baf873cf2e30e8f627ca6cb76fc41a98be4306
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: nokia_xg-040g-md-ubi-usb-sfp（airoha/an7581）

### nokia_xg-040g-md-ubi

- 固件: arioha-nokia_xg-040g-md-ubi-R03-B26-12-16.itb
- SHA256: 5618950de7462546b499b49e4506df29eee8a86809f76a84feb7094a87bdf2a0
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: nokia_xg-040g-md-ubi（airoha/an7581）

### nokia_xg-040g-mf-ubi

- 固件: arioha-nokia_xg-040g-mf-ubi-R03-B26-12-16.itb
- SHA256: 2bff493227ed0c64a1ae187df6f0fbab69d8777583275d02476abdf871eca489
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: nokia_xg-040g-mf-ubi（airoha/an7583）

### nokia_xg-040g-mf

- 固件: arioha-nokia_xg-040g-mf-R03-B26-12-16.bin
- SHA256: 08b772833a9f990f22fddffc93ab98d1b5b5107ef9e83f5aec52ec76c13eddd3
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: nokia_xg-040g-mf（airoha/an7583）

### nokia_xg-040g-tf-ubi

- 固件: arioha-nokia_xg-040g-tf-ubi-R03-B26-12-16.itb
- SHA256: 7059dceca1f1a2aa496091094b56fcb90536f2cd3386512c557df130a572f458
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: nokia_xg-040g-tf-ubi（airoha/an7581）

### quantum_q1000k-ubi

- 固件: arioha-quantum_q1000k-ubi-R03-B26-12-16.itb
- SHA256: 7e9a3cd706549d18d77f8e7331a1090dd61b5198ff66ec5b0e3837278a48c25e
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: quantum_q1000k-ubi（airoha/an7581）

### unionman_ung00a

- 固件: arioha-unionman_ung00a-R03-B26-12-16.itb
- SHA256: 2fa53e7a75936cebcaf4bdb82dd8344dddd6478e44bc06ac7285a22cc355dff4
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: unionman_ung00a（airoha/an7581）

### znxt_zn504xg-d

- 固件: arioha-znxt_zn504xg-d-R03-B26-12-16.itb
- SHA256: f594331a564666e50f2ee5be0bf9517a3ba9fa806d00e196e0bc15b10de69ccf
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: znxt_zn504xg-d（airoha/an7581）

### znxt_zn515xg-d

- 固件: arioha-znxt_zn515xg-d-R03-B26-12-16.itb
- SHA256: 040dc72896b753f88208a0dcfa04e0a92229c9415a1c739e2b9c4c1193093af4
- 内核: Linux 6.1860
- 上游: pbs05/ponwrt f6977f2947eb355b106470354feae3d14868fbdd（2026-11-16T20:20:54+08:00）
- Profile: znxt_zn515xg-d（airoha/an7581）


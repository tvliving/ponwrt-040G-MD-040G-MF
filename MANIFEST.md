# 构建台账 fw-20261223-101948-29

- 编译时间：2026-12-23 18:19（北京时间）
- CI 链接：https://github.com/tvliving/ponwrt-040G-MD-040G-MF/actions/runs/51227367836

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

- 固件: arioha-airoha_an7581-evb-multievb-R03-B26-12-23.bin
- SHA256: 5e8ff0a9208bc7bf938b510afd0a89ee6cab19e4a61ff3ae11c546f86fc19fe2
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: airoha_an7581-evb-multievb（airoha/an7581）

### airoha_an7583-evb-multievb

- 固件: arioha-airoha_an7583-evb-multievb-R03-B26-12-23.bin
- SHA256: 8fc38a2efdc9bc3575942f9579aa22a7c1e78f6b575a0be764b4ba6831191b2b
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: airoha_an7583-evb-multievb（airoha/an7583）

### airoha_en7523-evb

- 固件: arioha-airoha_en7523-evb-R03-B26-12-23.bin
- SHA256: b1ea216288eaf9cec9863c7a3d6bae51cac61d2b2c83d14cba4890e4ab076bbb
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: airoha_en7523-evb（airoha/en7523）

### fiberhome_an4475-g2

- 固件: arioha-fiberhome_an4475-g2-R03-B26-12-23.itb
- SHA256: 5f879632a2f4faf82f615b95cafd27550fe446501901e98c88940772b2821afa
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: fiberhome_an4475-g2（airoha/an7581）

### fiberhome_hg5382a

- 固件: arioha-fiberhome_hg5382a-R03-B26-12-23.itb
- SHA256: bbf039a760eb32e8566363bd313bcdb9c6a67ac97d30aeabfe18b47f5eb725e5
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: fiberhome_hg5382a（airoha/an7581）

### fiberhome_hg5585f-ct-usb-sfp

- 固件: arioha-fiberhome_hg5585f-ct-usb-sfp-R03-B26-12-23.itb
- SHA256: e5d4d927143f3f8c10b3138d9ac936e74e4484ddcb2552ff9dab8004956747aa
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: fiberhome_hg5585f-ct-usb-sfp（airoha/an7581）

### fiberhome_hg5585f-ct

- 固件: arioha-fiberhome_hg5585f-ct-R03-B26-12-23.itb
- SHA256: f2639f9a1541bd03e40cd2e2669d0fbb2384cf8c6cd756b51ec315138ba27a3e
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: fiberhome_hg5585f-ct（airoha/an7581）

### fiberhome_hg5585f-cu-usb-sfp

- 固件: arioha-fiberhome_hg5585f-cu-usb-sfp-R03-B26-12-23.itb
- SHA256: 310b64d669742779d1ea8de3f2db688efe8e5a2011310146fba5ee195d90c243
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: fiberhome_hg5585f-cu-usb-sfp（airoha/an7581）

### fiberhome_hg5585f-cu

- 固件: arioha-fiberhome_hg5585f-cu-R03-B26-12-23.itb
- SHA256: 3316ee0624c4ca407105901eceaae6a8592b679f26e75e1759cae2e919b9093d
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: fiberhome_hg5585f-cu（airoha/an7581）

### gemtek_w1700k-ubi

- 固件: arioha-gemtek_w1700k-ubi-R03-B26-12-23.itb
- SHA256: 1416b1fcc7107fb6358001dd874f04c525808337b527618fa1113974ef986ed3
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: gemtek_w1700k-ubi（airoha/an7581）

### gemtek_xg2010g

- 固件: arioha-gemtek_xg2010g-R03-B26-12-23.itb
- SHA256: e778e4b5c380826bac6877fe2b487eb9551fec520fc7304271c7fd70cbf01308
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: gemtek_xg2010g（airoha/an7581）

### h3c_hm2004-du

- 固件: arioha-h3c_hm2004-du-R03-B26-12-23.itb
- SHA256: 8a950bed9e661d1360261bd2b5749b32ce2f5a2f7de8c172b376c76cc0934eed
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: h3c_hm2004-du（airoha/an7581）

### nokia_valyrian

- 固件: arioha-nokia_valyrian-R03-B26-12-23.bin
- SHA256: af137c5116476b01d8411bf86cdf18d48c29f93b04ee8f334ebfafb0f3299c4b
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: nokia_valyrian（airoha/an7581）

### nokia_xg-040g-md-ubi-usb-sfp

- 固件: arioha-nokia_xg-040g-md-ubi-usb-sfp-R03-B26-12-23.itb
- SHA256: 101761e4c4f29c051bcc6359be946ec64510c0513947c082ada03b25d131494f
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: nokia_xg-040g-md-ubi-usb-sfp（airoha/an7581）

### nokia_xg-040g-md-ubi

- 固件: arioha-nokia_xg-040g-md-ubi-R03-B26-12-23.itb
- SHA256: 11b8696ba3ebb864a48825f4a28b0ea5ceb1e5fed3ff7c68773ad02658c76671
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: nokia_xg-040g-md-ubi（airoha/an7581）

### nokia_xg-040g-mf-ubi

- 固件: arioha-nokia_xg-040g-mf-ubi-R03-B26-12-23.itb
- SHA256: ddb7569280197e92a551d1c64fd71520f5e791373591de4d29d64fef4e92e1ef
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: nokia_xg-040g-mf-ubi（airoha/an7583）

### nokia_xg-040g-mf

- 固件: arioha-nokia_xg-040g-mf-R03-B26-12-23.bin
- SHA256: 1e7fe55c5155a4f3154f4eddef7b3038c15a25f1bdfa9a9ee75c17f2d38740f8
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: nokia_xg-040g-mf（airoha/an7583）

### nokia_xg-040g-tf-ubi

- 固件: arioha-nokia_xg-040g-tf-ubi-R03-B26-12-23.itb
- SHA256: d754faf9bb63587d6b8e8a30f774b6020be4d0b97d6f5fbf9ae9f34b9e93b901
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: nokia_xg-040g-tf-ubi（airoha/an7581）

### quantum_q1000k-ubi

- 固件: arioha-quantum_q1000k-ubi-R03-B26-12-23.itb
- SHA256: 60f2fe1714393e66800ab1df1ede31973b805342b1c31b8fab29f4b8b3575bc7
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: quantum_q1000k-ubi（airoha/an7581）

### unionman_ung00a

- 固件: arioha-unionman_ung00a-R03-B26-12-23.itb
- SHA256: dd340e3515d1f72d4f6cb184b19ebf8408f6736eb42003d4b9cd98d08fc41c14
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: unionman_ung00a（airoha/an7581）

### znxt_zn504xg-d

- 固件: arioha-znxt_zn504xg-d-R03-B26-12-23.itb
- SHA256: f5288cd8f77e6aa41fbe2916786b996759f73e160c1bef25a9b888b05d534ac2
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: znxt_zn504xg-d（airoha/an7581）

### znxt_zn515xg-d

- 固件: arioha-znxt_zn515xg-d-R03-B26-12-23.itb
- SHA256: da87dc65996fa5f9fa153a9e3d0e34f514d625ac4c3c1826a9d6114d5e640cab
- 内核: Linux 6.1867
- 上游: pbs05/ponwrt c2dec6dfb81255ba739eec13f186573318316fb8（2026-12-22T20:32:36+08:00）
- Profile: znxt_zn515xg-d（airoha/an7581）


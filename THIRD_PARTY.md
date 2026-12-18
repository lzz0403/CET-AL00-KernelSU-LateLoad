# 第三方来源、借用内容与许可证

本仓库不 vendoring、不镜像第三方 APK/KO/`ksud`/固件。使用者从上游自行取得输入；第三方代码和生成的派生二进制继续受各自许可证约束。

## 实际使用

### DFRoot

- 上游：[diabl0w/DFRoot](https://github.com/diabl0w/DFRoot)
- 固定版本：v4.7 / `49e992ef3c9f7ec03c8efea6e3cf552f7ec6a347`
- 许可证：GPL-2.0
- 借用内容：DFRoot 的 init-domain libc++ hook 机制与官方 v4.7 APK 布局。
- 本仓库贡献：自包含的 0x1d0-byte trace bridge、严格布局补丁器和可复现重打包脚本。
- 生成的 modified DFRoot APK 是 DFRoot 的派生物，应按 GPL-2.0 合规分发；本仓库本身不提供 APK。

### sesame-root

- 上游：[Haoyu-UT/sesame-root](https://github.com/Haoyu-UT/sesame-root)
- 固定 commit：`39a53c0399e1802760d7e5f6bc3db90d51b2759c`
- 许可证：Apache-2.0
- 借用内容：InfinityCore Timer / CVE-2026-98260 standalone native target、profile schema、fake credential、conditional W1s、handoff 和 vr-tag-clear 路径。
- 本仓库贡献：CET exact-build Timer profile、bridge 前置条件、handoff target 和设备门控。
- Timer 必须从固定源码自行构建；仓库不提供二进制。

### DCO-AL00-43499-FullRoot-Chain

- 上游：[xixiaobei-bei/DCO-AL00-43499-FullRoot-Chain](https://github.com/xixiaobei-bei/DCO-AL00-43499-FullRoot-Chain)
- 固定 commit：`800c3e2a31c5ef5413fd0936995b8b25680f73ba`
- 许可证：GPL-3.0
- 借用内容：`assets/kernelsu_shim_v3.ko`、`assets/libksud.so` 和 BakaSU/KernelSU late-load 交接思路。
- 本仓库贡献：定位 donor hard-coded resolver 与 CET link address 的差异，并提供 fail-closed 三指令补丁器。
- 补丁生成的 KO 是 DCO/BakaSU 资产的派生物，服从相应 GPL-3.0 条款；仓库不提供 KO 或 `ksud`。

### BakaSU

- 上游：[Baka-SU/BakaSU](https://github.com/Baka-SU/BakaSU)
- 实机 manager：GitHub Actions run `49481745458`，artifact `BakaSU_v4.2.0-rc3_35309-arm64-v8a-release.apk`
- 许可证：GPL-3.0
- 借用内容：KernelSU-based driver/manager、UAPI 6 Superuser 与 Modules UI。
- 仓库不提供 manager APK。实机记录哈希仅用于校验上游 artifact。

### KernelSU

- 上游：[tiann/KernelSU](https://github.com/tiann/KernelSU)
- 审计时固定 commit：`0c0fdb960178fa12d80d6cbcfdcb6ad8be6a865d`
- 许可证：GPL-3.0
- 角色：BakaSU/DCO 所基于的 KernelSU 设计与用户态语义参考。本次不是直接构建并加载该 commit 的模块。

## 研究参考，但不是成功链依赖

### ic-timer-lpe

- 上游：[kzktor/ic-timer-lpe](https://github.com/kzktor/ic-timer-lpe)
- 固定 commit：`0e94991f57f457f992705f90f8f50383faa2b5f5`
- 许可证：GPL-3.0
- 角色：Timer 漏洞实现与研究参考。实机成功使用的 Timer 二进制来自 sesame-root，而不是该仓库。

### RebirthRoot

- 上游：[xplicit-dev/RebirthRoot](https://github.com/xplicit-dev/RebirthRoot)
- 研究时 commit：`e1b3152c375c8fcc2cc6170071721134a4450db2e`
- 角色：曾评估 CVE-2026-143204 路线，未用于最终 CET 成功链，没有复制其代码或二进制。

## 厂商材料

Huawei/HarmonyOS 固件、内核镜像、安全引擎日志和设备数据属于各自权利人或设备所有者。本仓库不提供、镜像或授权这些材料。公开的符号地址、结构偏移、错误码和脱敏观测仅用于互操作与安全研究记录。

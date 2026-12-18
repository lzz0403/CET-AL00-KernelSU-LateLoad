# CET-AL00 KernelSU 临时 late-load 适配

这是 Huawei Mate 50（`CET-AL00` / `HWCET`）在 **HarmonyOS 4.0.0.128(C00E116R5P6)**、内核 **`5.10.136-ga9c554378a4c-dirty`** 上实机验证的临时 KernelSU/BakaSU late-load 适配记录。

仓库只提供配置、源代码、补丁器、执行保护和研究记录，不分发固件、`vmlinux`、APK、KO、`ksud`、设备日志或任何用户数据。使用者必须从各上游项目和自己的合法固件副本取得输入文件。

> 高风险：该流程会利用内核漏洞、临时修改内核状态并加载模块。错误版本或重复执行可能造成 panic、数据损坏或循环重启。先备份数据，保持电量充足，只在自己拥有并获授权的设备上研究。

## 已验证结果

| 项目 | 实机结果 |
|---|---|
| 产品 | `HWCET` / CET-AL00 |
| 系统 | `4.0.0.128(C00E116R5P6)` |
| 内核 | `5.10.136-ga9c554378a4c-dirty` |
| KernelSU 模块 | `/proc/modules` 显示 `kernelsu ... Live (OE)` |
| BakaSU 驱动 | `v4.1.0-a81e0c94-dirty@BakaSU`，版本 30702，UAPI 6 |
| 管理器 | BakaSU `v4.2.0-rc3`，build 35309，包名 `com.resukisu.resukisu` |
| App root | Termux 中 `su -c id` 返回 `uid=0(root)`、`context=u:r:ksu:s0` |
| SELinux | 完成后恢复为 `Enforcing` |
| 持久性 | **临时**；重启后模块和 root 消失 |

这不是刷 boot，也不修改启动分区。一次干净启动最多运行一次 DFRoot bridge、一次 Timer；成功后不要重复触发。

## 实际成功链

```mermaid
flowchart LR
    A[官方 DFRoot v4.7<br/>替换 libcxx blob] --> B[init-domain 一次性 worker<br/>启用 3 个 kmem trace event]
    B --> C[Sesame Timer<br/>CVE-2026-98260]
    C --> D[fake full-cap cred<br/>W1s 清 sig_enforce]
    D --> E[CET 三指令补丁后的<br/>DCO/BakaSU shim]
    E --> F[KernelSU late-load<br/>绑定 BakaSU manager]
    F --> G[SELinux Enforcing<br/>App 经授权获得 su]
```

实际使用的是 [sesame-root](https://github.com/Haoyu-UT/sesame-root) 的 Timer 路径（CVE-2026-98260）。此前研究过 RebirthRoot/CVE-2026-143204，但它不是本次成功链的一部分。DCO 项目提供了 BakaSU/KernelSU late-load 资产和关键交接思路；本仓库解决了其 donor 模块在 CET 内核上的地址差异。

## 前提

- 设备必须精确匹配 `HWCET`、版本 `4.0.0.128(C00E116R5P6)`、内核 release `5.10.136-ga9c554378a4c-dirty`。仅“内核大版本相同”不够。
- 手机屏幕已解锁，已开启 USB 调试，并在手机上授权这台电脑的 ADB RSA 指纹。流程不以 bootloader 解锁为前提。
- Windows PowerShell 7、`adb`、Git、Python 3.11+、Android NDK、Android SDK Build Tools。
- 已安装 BakaSU manager `v4.2.0-rc3` build 35309（UAPI 6），包名 `com.resukisu.resukisu`。
- 从固定上游版本自行取得：
  - DFRoot v4.7 官方 APK；
  - DCO 仓库的 `assets/kernelsu_shim_v3.ko` 和 `assets/libksud.so`；
  - sesame-root 源码并自行编译 `timer`；
  - 自己固件提取的精确 `vmlinux.elf`（只在重新推导/审计 profile 时需要）。
- 做完整备份；关闭会自动重启/反复运行脚本的任务。

固定版本、许可证和输入哈希见 [THIRD_PARTY.md](THIRD_PARTY.md)、[UPSTREAMS.lock.json](UPSTREAMS.lock.json) 和 [checksums.sha256](checksums.sha256)。

## 1. 准备 Python 工具

```powershell
py -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```

## 2. 构建并重打包 DFRoot trace bridge

bridge 不负责获取 root。它只借 DFRoot v4.7 的 init-domain 执行窗口，一次性打开 Timer 需要的三项事件：

```text
kmem:kmem_cache_alloc
kmem:mm_page_free
kmem:mm_page_alloc
```

构建固定 0x1d0 字节的 blob：

```powershell
.\tools\build_dfroot_bridge.ps1 -NdkRoot C:\Android\Sdk\ndk\<version>
```

脚本要求输出 SHA-256 为：

```text
9a184de176756cc4ba6da3f6fba8fb036bc7ab5f7ac3b15f5c8e9ab85f80c269
```

准备自己的 APK 签名密钥，把密码仅放在当前进程环境变量，然后重打包：

```powershell
$env:CET_KEYSTORE_PASS = '<your password>'
.\tools\repack_dfroot.ps1 `
  -OfficialApk .\private\DFRoot_4.7-official.apk `
  -BridgeBlob .\out\dfroot_trace_bridge.bin `
  -BuildTools C:\Android\Sdk\build-tools\<version> `
  -Keystore .\private\research.jks `
  -KeyAlias research
Remove-Item Env:CET_KEYSTORE_PASS
```

若手机已有不同签名的 DFRoot，Android 不允许覆盖安装；先确认其中没有需要保留的数据，再手工卸载旧包并安装新签名 APK。

## 3. 编译 Sesame Timer

```powershell
git clone https://github.com/Haoyu-UT/sesame-root.git .\private\sesame-root
git -C .\private\sesame-root checkout 39a53c0399e1802760d7e5f6bc3db90d51b2759c
$env:NDK_ROOT = 'C:\Android\Sdk\ndk\<version>'
make -C .\private\sesame-root\src timer
```

产物是 `private/sesame-root/build/native/timer`。构建目标使用 Android NDK API 24。不要使用来源不明的预编译 Timer。

## 4. 生成 CET 适配模块

从固定 DCO commit 取得 donor 模块后运行：

```powershell
python .\tools\patch_dco_kernelsu_cet.py `
  .\private\DCO-AL00-43499-FullRoot-Chain\assets\kernelsu_shim_v3.ko `
  .\private\dco-kernelsu-shim-v3-cet.ko
```

补丁器会校验输入、ELF 符号布局和三条原始指令。期望输出 SHA-256：

```text
9e8b67368ab04f5e3e9a735327fa3ae6c9ac02fef079b2c0a2281fdc82738d68
```

补丁原因、地址公式和 BTI 崩溃定位见 [docs/ROOT_CAUSE.md](docs/ROOT_CAUSE.md)。

## 5. 安装并准备设备

先安装自己重签名的 DFRoot APK和 BakaSU manager。然后只推送文件，不触发漏洞：

```powershell
.\host\prepare-device.ps1 `
  -Serial '<adb serial>' `
  -Timer .\private\sesame-root\build\native\timer `
  -Ksud .\private\DCO-AL00-43499-FullRoot-Chain\assets\libksud.so `
  -Module .\private\dco-kernelsu-shim-v3-cet.ko
```

脚本会先验证产品、build、kernel release，以及 donor `libksud` 和 CET 模块的 SHA-256；不匹配就拒绝继续。

## 6. 每次干净启动的使用顺序

1. 确保本次启动没有运行过 DFRoot bridge 或 Timer，也没有加载 `kernelsu`。
2. 打开重签名 DFRoot，运行一次。界面出现 `libc++: loading custom module` 后超时是这条 bridge 的预期表现；DFRoot 会恢复被替换的 libc++ 路径。
3. 确认 `/dev/df` 已出现。它是本次启动的一次性标记。
4. 在电脑运行：

```powershell
.\host\run-timer-once.ps1 -Serial '<adb serial>'
```

5. 保持这个前台终端和 Timer holder 不动。不要在同一启动再次点 DFRoot、再次运行 Timer，也不要杀 holder。
6. 打开 BakaSU manager。只给确实需要的 App 授权；例如给 Termux 授权后执行：

```sh
su -c id
```

7. 从另一终端验收：

```powershell
.\host\verify.ps1 -Serial '<adb serial>'
```

期望同时看到 `kernelsu ... Live`、BakaSU 信息、管理器版本，以及 `SELinux : Enforcing`。

## 为什么模块签名不再是失败点

原始 `insmod` 在 HISEC 中留下 `mod-sign ... result=-61`。`-61` 是 `-ENODATA`，说明模块没有签名；此内核强制模块签名，因此直接拒绝。Timer profile 中记录了 `sig_enforce`，成功获得 W1s 后在交接前清除此门禁，再由 handoff 加载 CET 适配模块。加载结束后，流程把 SELinux 恢复到 Enforcing。

模块本身仍然没有厂商签名，本项目也没有伪造华为签名。它利用的是本次启动内存里的临时内核写能力。

## 重要限制

- 这是**精确 build 适配**，不是“所有 Mate 50”通用包。
- root 在重启后消失；这正是临时 late-load 的预期属性。
- 首次成功时使用的是前台 holder。尚未验证安全地关闭/后台化它，所以请保持运行。
- profile 中的地址和结构偏移只适用于列出的精确内核。相近固件也必须重新提取和验证。
- 不要把 App 数据、完整 `/proc/kallsyms`、pstore、序列号或个人日志提交到 issue。

## 文档

- [架构与各组件职责](docs/ARCHITECTURE.md)
- [故障根因和三指令补丁](docs/ROOT_CAUSE.md)
- [移植到其他版本的方法](docs/PORTING.md)
- [常见故障和安全停止点](docs/TROUBLESHOOTING.md)
- [脱敏的实机证据](docs/EVIDENCE.md)
- [第三方来源与许可证](THIRD_PARTY.md)

## 许可证

本仓库原创部分按 `GPL-2.0-only` 发布。第三方项目和用户自行取得的输入文件继续服从各自许可证；详见 [THIRD_PARTY.md](THIRD_PARTY.md)。

# 架构与信任边界

## 目标

在不刷写 boot/启动分区的前提下，把一次启动内由漏洞获得的内核能力交接给 KernelSU/BakaSU，并在完成后维持 SELinux Enforcing。所有改变都在 RAM 中，重启即失效。

## 组件职责

| 组件 | 来源 | 本适配中的职责 | 不负责什么 |
|---|---|---|---|
| DFRoot v4.7 | diabl0w/DFRoot | 取得 init-domain 的短执行窗口 | 不直接加载 KSU，不提供最终 root |
| `dfroot_trace_bridge.S` | 本仓库 | 一次性启用 3 个 kmem trace event，写 `/dev/df` 标记 | 不关闭模块签名，不修改 cred |
| Timer | Haoyu-UT/sesame-root | CVE-2026-98260、fake cred、W1s、handoff | 不携带 CET 的 KO/ksud |
| Timer profile | 本仓库 | 精确内核地址、结构和 allocator 几何 | 不适用于其他 build |
| DCO/BakaSU shim | DCO 上游资产，经本仓库补丁器适配 | 注册 KernelSU/BakaSU driver | 原 donor 的硬编码地址不适用于 CET |
| `ksu-cet-handoff.sh` | 本仓库 | `insmod allow_shell=1`，再执行 late-load | 不绕过 device/build 检查 |
| BakaSU Manager | Baka-SU/BakaSU | 管理 App 授权、模块 UI | 不产生内核漏洞能力 |

## 状态时序

```mermaid
sequenceDiagram
    participant U as 研究者
    participant D as Patched DFRoot
    participant I as init-domain worker
    participant T as Sesame Timer
    participant K as Kernel
    participant B as BakaSU/KSU
    participant A as Authorized App

    U->>D: 每次干净启动运行一次
    D->>I: 临时 libc++ hook
    I->>K: enable 3 kmem trace events
    I->>K: create /dev/df one-shot marker
    D-->>U: timeout（预期）并清理 hook
    U->>T: run-timer-once.ps1
    T->>K: TimerUAF -> fake full-cap cred
    T->>K: conditional W1s clears sig_enforce
    T->>B: handoff -> insmod CET shim
    B->>K: KernelSU late-load
    T->>K: restore SELinux Enforcing
    U->>B: manager grants one app
    A->>B: su -c id
    B-->>A: uid=0, u:r:ksu:s0
```

## 为什么需要 DFRoot bridge

Timer 的 page-event 发现依赖 tracefs 中的 `kmem_cache_alloc`、`mm_page_free` 和 `mm_page_alloc`。普通 ADB shell 无权打开这些事件。bridge 借 DFRoot 已有的 init-domain hook，在 init 主线程中建立一次性互斥标记，然后 fork worker 写入 `/sys/kernel/tracing/set_event`。父路径立即恢复保存的寄存器并执行 DFRoot 提供的 displaced instruction，降低对 init 的占用时间。

bridge 固定占用 DFRoot v4.7 的 0x1d0-byte libcxx blob，并保留 `libcxx_ko_target_off`、`libcxx_start`、displaced instruction 和 jump-back 的布局。补丁脚本对官方 APK 内 ELF 的每个关键字节做结构校验。

执行参数保留上游的 `--vr-tag-clear auto`。按固定上游逻辑，Auto 在本机 5.10 路径不会强制执行 6.x 的 task-tag 写入；它不是本次 CET 成功的绕过点。成功所需的是 Timer fake cred、conditional W1s、模块签名门禁处理和 CET 模块地址补丁。

## 为什么需要模块适配

模块签名门禁解决后，DCO donor shim 仍会从错误地址调用 `commit_creds`。CET 与 donor 的同名符号地址不是同一组，二者差值导致间接跳转落到 CET `commit_creds+0x1d4`，触发 ARM64 BTI bad mode。三指令补丁只替换 donor wrapper 中物化地址常量的 immediate，不改变模块布局、符号、重定位或大小。

## 生命周期

```text
clean boot
  -> one DFRoot bridge attempt
  -> one Timer attempt
  -> module loaded + manager active
  -> selected apps use su
  -> reboot
  -> all temporary kernel state and root are gone
```

本仓库不建立开机自启，不写 boot 镜像，也不建议把 Timer holder 后台化。首次实机通过时 holder 保持前台，因此公开流程保留这一已验证不变量。

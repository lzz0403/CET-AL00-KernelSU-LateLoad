# 移植到其他固件或机型

本仓库的 JSON profile 和 KO immediate **不能**按“内核版本相近”直接复用。内核 release 相同也可能有不同链接布局、配置、厂商补丁、结构偏移和安全模块。

## 需要重新推导的层

```mermaid
flowchart TD
    A[精确固件/boot 镜像] --> B[精确 vmlinux + 符号/BTF]
    B --> C[Sesame extractor<br/>Timer profile]
    B --> D[donor shim 静态审计]
    C --> E[QEMU/只读交叉验证]
    D --> F[新机型常量补丁器]
    E --> G[设备一次性安全门控]
    F --> G
    G --> H[实机一次 attempt]
```

## 1. 固定输入

记录完整系统 build、`ro.product.device`、`uname -r`、固件包哈希、boot/vendor_boot 哈希和提取工具版本。不要把厂商固件或提取出的 `vmlinux` 提交到本仓库。

## 2. 推导 Timer profile

使用 `UPSTREAMS.lock.json` 固定的 sesame-root extractor 版本，从精确 `vmlinux`/boot 输入生成候选 profile。按照上游 schema 和设计文档检查：

- kernel image base、物理加载地址和 SoC 映射；
- `cred`、`task_struct`、SELinux state 的字段偏移；
- `init_cred`、`init_task`、`root_user`、`init_user_ns`、`sig_enforce` 等符号；
- Timer site、task allocation site low bits、object/request/alloc size；
- trace record 中 GFP 字段偏移和宽度；
- 内核是否真的受 CVE-2026-98260 影响，以及 profile route 的全部 gate。

候选值必须有至少两种独立来源交叉验证（例如 ELF/BTF 静态解析与受控运行时只读观测）。不要靠版本字符串猜偏移。

## 3. 重新审计模块 wrapper

对 donor KO 运行 `disasm_module_symbols.py`，确认解析策略和 wrapper 布局没有变化。从目标 `vmlinux` 取得目标 `__arm64_sys_ni_syscall` 与 `commit_creds` link address，计算目标相对量。为新目标建立新的补丁器常量和新的已知输入/输出哈希；不要删除现有 fail-closed 校验。

如果目标内核使用不同 CFI/BTI/PAC、符号不可用或 wrapper 逻辑改变，应停止并修改设计，而不是继续写 immediate。

## 4. trace bridge 兼容性

当前 bridge 只适配 DFRoot v4.7 官方 `libdfroot.so` 的固定布局。DFRoot 更新后必须重新确认：

- blob offset/length；
- mutex、KO target slot、start symbol；
- displaced instruction 与 jump-back；
- init 主线程调用约定和保存寄存器集合；
- hook 清理路径。

`patch_dfroot_trace_bridge.ps1` 的结构检查必须随审计结果一起更新。

## 5. 实机 gate

新端口必须把精确 product/build/release 写进准备和运行脚本。每次 clean boot 只允许一次 attempt，创建 boot-ID sentinel；检测到已加载模块、已有 sentinel、缺少 bridge marker 或 SELinux 终态异常时立即停止。

## 6. 发布证据

可以公开：符号差值、指令补丁、哈希、脱敏 kernel message 摘要、模块状态、SELinux 状态和 manager/UAPI 版本。

不要公开：设备序列号、IMEI、个人 App 列表、完整 logcat/kallsyms/pstore、固件解密材料、专有二进制或签名密钥。

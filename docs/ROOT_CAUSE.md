# 唯一失败点的演化：签名门禁与 donor 地址

## 1. 原始模块为什么被拒绝

实机 logcat 中 HISEC 记录：

```text
I/HISEC: [ENGINE] mod-sign: ... pcomm=insmod, result=-61
```

Linux errno `-61` 是 `-ENODATA`。在 `module_sig_check()` 语境中，它表示模块完全没有签名。该内核强制模块签名，因此未签名的 DCO/BakaSU shim 被拒绝；HISEC 同时把它记为 `mod-sign RISK`。

本适配不伪造厂商签名。Sesame Timer profile 给出 `sig_enforce` 的内核镜像偏移 `0x280e1c0`；当运行时确认签名门禁启用且 W1s 可用时，handoff 前执行一次 8-byte zero write，临时移除本次启动的门禁。

## 2. 签名门禁通过后为什么发生 panic

DCO donor shim 的 `commit_creds` wrapper 不是通过模块重定位解析内核导出，而是：

1. 从运行时的 `__arm64_sys_ni_syscall` 推导 KASLR slide；
2. 加上 donor 内核的硬编码 `commit_creds` link address。

两套精确地址为：

| 符号 | DCO donor | CET-AL00 exact build | 差值 |
|---|---:|---:|---:|
| `__arm64_sys_ni_syscall` | `ffffffc0100b1eac` | `ffffffc0100b1ec8` | `+0x1c` |
| `commit_creds` | `ffffffc01017f448` | `ffffffc01017f290` | `-0x1b8` |

donor 使用的相对量：

```text
0xffffffc01017f448 - 0xffffffc0100b1eac = 0x0cd59c
```

CET 正确相对量：

```text
0xffffffc01017f290 - 0xffffffc0100b1ec8 = 0x0cd3c8
```

差值正好是 `0x1d4`。因此 donor 在 CET 上的间接目标成为：

```text
CET commit_creds + 0x1d4
```

这与 previous-boot pstore 中的 ARM64 BTI bad-mode 现场一致。

## 3. 三条指令补丁

`tools/patch_dco_kernelsu_cet.py` 要求 donor SHA-256 和 wrapper 布局精确匹配，然后修改：

| `.text` 偏移 | donor word | CET word | 用途 |
|---:|---:|---:|---|
| `0x9ffc` | `0x929c2a68` | `0x929c26e8` | anchor compare 的 low16 |
| `0xa044` | `0xd29c2a88` | `0xd29c2708` | anchor subtraction 的 low16 |
| `0xa05c` | `0x928176e8` | `0x9281ade8` | `commit_creds` target 的 low16 |

模块长度前后都是 451,960 字节。三条 4-byte 指令中实际只有 5 个 byte 改变；其余内容必须逐字节相同。

```text
donor SHA-256:
253d6cfb5085a25ca65270c4916b8a645da36d6ea6426599bad82b8b3c052419

CET output SHA-256:
9e8b67368ab04f5e3e9a735327fa3ae6c9ac02fef079b2c0a2281fdc82738d68
```

## 4. 如何独立审计

```powershell
python .\tools\disasm_module_symbols.py .\private\kernelsu_shim_v3.ko commit_creds
python .\tools\patch_dco_kernelsu_cet.py .\private\kernelsu_shim_v3.ko .\private\cet.ko
python .\tools\disasm_module_symbols.py .\private\cet.ko commit_creds
```

再用二进制 diff 检查只有补丁器报告的三条指令范围变化。不要对未知 DCO release 强行跳过哈希或布局检查。

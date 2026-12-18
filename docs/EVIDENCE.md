# 脱敏实机证据

本页只记录足以复核技术结论的最小证据，不包含序列号、完整日志、kallsyms、pstore、App 数据或用户标识。

## 目标环境

```text
product  = HWCET
model    = CET-AL00
build    = 4.0.0.128(C00E116R5P6)
kernel   = 5.10.136-ga9c554378a4c-dirty
Android  = 12 compatibility base
```

## 原始失败

脱敏 logcat 摘要：

```text
I/HISEC: [ENGINE] mod-sign: ... pcomm=insmod, result=-61
```

解释：模块无签名，强制签名门禁拒绝。

签名门禁临时清除后，未适配 donor 模块的 previous-boot panic 指向 ARM64 BTI bad-mode。静态地址计算表明错误目标是 CET `commit_creds+0x1d4`，与三指令修复的差值一致。

## 成功终态

```text
/proc/modules: kernelsu ... Live (OE)
BakaSU driver: v4.1.0-a81e0c94-dirty@BakaSU
driver version: 30702
UAPI: 6
late-load: true
SELinux: Enforcing
```

仅授权 Termux 后：

```text
$ su -c id
uid=0(root) gid=0(root) groups=0(root) context=u:r:ksu:s0
```

## 可复现哈希

| 输入/输出 | SHA-256 |
|---|---|
| 官方 DFRoot v4.7 APK | `9e193ffdaada8577e14a04fb19403256b3fa4991fae1331c7956e083c098a7b1` |
| 官方 APK 内 `libdfroot.so` | `1dc45a41991c7db2e23e21d3ecd769640dfce3a9eeb2c9fd1b2248b1578ad3db` |
| 本仓库生成的 bridge blob | `9a184de176756cc4ba6da3f6fba8fb036bc7ab5f7ac3b15f5c8e9ab85f80c269` |
| 注入 bridge 后的 `libdfroot.so` | `42f164cfcbe6c28fdb418d3205c6bbb731791a679f5dc01080400a10d1b74510` |
| DCO donor `kernelsu_shim_v3.ko` | `253d6cfb5085a25ca65270c4916b8a645da36d6ea6426599bad82b8b3c052419` |
| CET patched KO | `9e8b67368ab04f5e3e9a735327fa3ae6c9ac02fef079b2c0a2281fdc82738d68` |
| DCO `libksud.so` | `df44c8b1d06a11c394b72b65bc292c40616abcfec4f00a08e7f8f46b98c5bf58` |
| BakaSU manager build 35309 APK | `bb3cf8cd3b9ffad000143c87f521074d675672ba0c803c444c50262e26c2fd69` |

这些二进制均不在仓库中；哈希用于让研究者确认自己从固定上游取得了同一输入或生成了同一输出。

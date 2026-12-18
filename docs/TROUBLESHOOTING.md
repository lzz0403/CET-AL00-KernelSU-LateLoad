# 故障排查与停止条件

## 手机反复重启或卡住

立即停止所有会自动运行 DFRoot/Timer/ADB 命令的任务，不要在同一启动重试。等待设备完整启动；若能进入系统，先只读取 `getprop`、`uname -r` 和上一次启动的脱敏 panic 摘要。此流程不应修改 boot 分区，因此正常情况下干净重启会清除临时状态。

若设备无法稳定进入系统，先使用厂商恢复方式保护数据；不要为了“再试一次”继续触发漏洞。

## `/dev/df` 不存在

bridge 没有成功进入 init-domain worker，或者本次启动使用了未打补丁/错误签名的 APK。检查：

- APK 是否由 `repack_dfroot.ps1` 从哈希匹配的官方 v4.7 输入生成；
- Android 是否实际启动了新签名 APK；
- UI 是否出现 `libc++: loading custom module`；
- 是否已经在本次启动运行过 bridge。

不要连续点击。重启后只进行一次受控尝试。

## HISEC 显示 `mod-sign ... result=-61`

`-61`/`-ENODATA` 表示模块没有签名。在成功链中，Timer 的 W1s 必须在 handoff 前清除本次启动的 `sig_enforce`。若仍出现此记录，停止检查 Timer 日志和 profile 的 `sig_enforce`；不要把 `insmod` 放进循环。

## `Bad mode`、BTI 或在 `commit_creds` 附近 panic

最常见原因是使用了未适配 donor KO、未知 KO 版本或错误目标地址。只接受：

```text
9e8b67368ab04f5e3e9a735327fa3ae6c9ac02fef079b2c0a2281fdc82738d68
```

不要关闭 `patch_dco_kernelsu_cet.py` 的输入哈希和 wrapper 布局校验。

## profile release mismatch

这是正确的 fail-closed 行为。不要编辑 JSON 的 `release` 字段来绕过。必须从目标固件重新推导完整 profile。

## Timer 已经运行过

`run-timer-once.ps1` 会用 boot ID 建 sentinel。即使第一次看似失败，也不要在同一启动重跑；重启后从头确认设备状态。

## 模块已加载，但管理器只有“越狱模式”或没有 Superuser

确认安装的是 BakaSU manager build 35309/UAPI 6，包名 `com.resukisu.resukisu`。早期 build 35171 是 UAPI 4，在本次驱动上不会显示完整 Superuser/Modules 导航。

## `su` 在 Termux 中被拒绝

先在 BakaSU Manager 中只给 Termux 授权，然后重新打开 Termux。验证：

```sh
su -c id
```

不要全局允许所有 App，也不要把微信或其他私密 App 的数据复制到电脑或 issue。

## SELinux 不是 Enforcing

停止使用 root 并重启。发布的成功终态要求 `getenforce` 返回 `Enforcing`；Permissive 不是可接受的“完成”。

## 重启后 root 消失

这是设计行为。该方案没有刷 boot，也没有建立持久化。需要 root 时，在新的 clean boot 中严格执行一次 bridge + 一次 Timer。

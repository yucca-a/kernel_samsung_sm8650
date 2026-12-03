# kernel_samsung_sm8650

面向骁龙 8 Gen 3（SM8650）三星 Galaxy S24 系列的自定义 GKI 内核，基于 Google ACK `android14-6.1`（`6.1.187` / KMI `11`），仅支持 **KernelSU 官方 LKM**。

## 支持机型

| 机型 | 型号 | 代号 |
| :--- | :--- | :--- |
| Galaxy S24 | SM-S921 | `e1q` |
| Galaxy S24+ | SM-S926 | `e2q` |
| Galaxy S24 Ultra | SM-S928 | `e3q` |

> 仅适用于骁龙 SM8650 版本，不适用于 Exynos 版本。

## 主要特性

- **KernelSU LKM**：保留 `KPROBES` / `KRETPROBES` / `KALLSYMS`，不内置 Root，刷入后配合官方 KernelSU 管理器使用。
- **Re:Kernel 11.6**：Generic Netlink 通信，配合墓碑/冻结器使用。
- **Baseband-guard**：基带分区写保护。
- **快充温度 Hook**：`/proc/yucca_fast_charge`（默认 `1` 开启，写入 `0` 动态卸载，超过 `45.0°C` 自动直通真实温度）。
- **NTSync**：`/dev/ntsync`。
- **Droidspaces 容器**：`SYSVIPC`、`POSIX_MQUEUE`、`IPC_NS`、`PID_NS`、`DEVTMPFS`。
- **网络与文件系统**：默认 `FQ + BBR`、`IPv6 NAT`、`ipset`（含 `xt_set`）、`xt_HL`、`NTFS3`、`TMPFS` ACL / xattr / inode64。

## 编译与刷入

工具链：`clang-r487747c`

```bash
./build.sh lkm --pack
```

产物位于 `out/lkm/`：
- `SM8650_LKM_*.zip`：AnyKernel3 卡刷包
- `SM8650_LKM_*_boot.img`：三星 v4 `boot.img`（可直接刷入 `boot` 分区）

也支持直接在 GitHub Actions 手动触发编译。

## 许可

GPL-2.0。

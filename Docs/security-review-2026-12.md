# PVE 9 专项漏洞复查 · 2026 年 12 月

在每台节点进入 **9 安全中心 → 4 专项漏洞复查**。选 1 查看全部，选 2、3、4 分别复查 PVE、QEMU、KVM。记录更新前的结果，在维护后重跑同一项。

本次清单截至 **2026-12-24**，按 12 月发布的公告和修复记录选取，部分补丁早于披露日期。复查读取本机包状态、Corosync 文件属性、VM 进程和运行内核，不取密钥内容，不联网更新规则，不自动改源、升级或重启。原有「CVE 漏洞修补」的批量操作不处理本清单。

## 如何判断

- **低于基线** 表示当前版本早于表列参考版本。先确认包来源、设备和权限等适用条件，再安排处置。
- **达到基线** 只表示版本比较通过，不能证明补丁已经在所有进程中生效。锁定包、定制 QEMU、回移补丁、其他内核分支需查实际变更记录。
- **未知、待核对、人工复核** 需要补充证据。未安装的可选组件可在确认无相应服务后排除。采集命令报错时仍检查其余项目，菜单保留本次操作失败状态。
- 复查范围仅限下表。它无法判断此前是否已发生入侵，也不代表上游当月所有漏洞都已修复。

## PVE 官方公告

下表使用 PSA-2026-xxxxx-1 的五位序号。参见 Proxmox 官方的 [12 月 10 日公告](https://forum.proxmox.com/threads/proxmox-virtual-environment-security-advisories.149331/page-6) 和 [12 月 10 日至 23 日公告](https://forum.proxmox.com/threads/proxmox-virtual-environment-security-advisories.149331/page-7)。只列 PVE 9 相关运行包。

| PSA 序号 | PVE 包与最低版本 | 核查内容 |
| --- | --- | --- |
| 00120 | `libpve-cluster-perl 9.1.12` | 登录提示文本跨站脚本 |
| 00122、00123、00126 | `libpve-access-control 9.2.4` | OIDC 用户信息、旧版双因素密钥与 root@pam 保护 |
| 00124、00125 | `pve-container 6.1.29` | LXC 自定义环境与宿主机文件访问 |
| 00127 | `libpve-cluster-api-perl 9.1.18` | 入群时创建的 Corosync 认证文件权限 |
| 00128 | `qemu-server 9.2.19` | Windows Cloud-Init 凭据相关信息泄露 |
| 00130、00133、00135、00137、00138 | `qemu-server 9.2.25` | 快照状态、远程迁移、旧备份、模板与在线恢复授权 |
| 00131、00134 | `pve-container 6.1.30` | 容器挂起备份与恢复时的宿主机文件写入 |
| 00132 | `pve-container 6.1.30` **和** `lxc-pve 7.0.0-3` | 宿主机管理 DHCP 时两项都需达标 |
| 00136 | `libpve-network-api-perl 1.6.16` | SDN 子网处理，CVE-2026-158251 |
| 00140、00141 | `libpve-access-control 9.2.5`、`9.2.6` | 分别处理空密码或过期 PAM 账户、认证错误传递 |
| 00142 | `libpve-rs-perl 0.16.9` | perlmod 字符串校验 |
| 00144 | [vncterm 1.9.3](https://github.com/proxmox/vncterm/blob/master/debian/changelog) | CVE-2026-157310、CVE-2026-157866，含内置 LibVNCServer 补丁 |
| 00144 | [spiceterm 3.4.3](https://github.com/proxmox/spiceterm/blob/master/debian/changelog) | CVE-2026-157311、CVE-2026-157312、CVE-2026-157313 |
| 00148 | `pve-qemu-kvm 11.1.3-5` 首次修补，复查采用 `11.1.3-7` | CVE-2026-137688，见下文 |

先复核 VM.Console、SDN、迁移和恢复授权，限制不可信用户的相关操作。更新后重开控制台会话，复核用户和双因素认证配置。若凭据可能已泄露，应评估影响并安排轮换。检查 `/etc/corosync/authkey` 时仅比对 root 属主与 [0400 权限](https://github.com/proxmox/pve-cluster/blob/master/debian/changelog)，不会修改文件。集群密钥轮换需在所有节点协调进行。

## QEMU 包与进程

按 [Proxmox QEMU 变更记录](https://github.com/proxmox/pve-qemu/blob/master/debian/changelog) 比较 `pve-qemu-kvm`。

| 版本 | 纳入本次复查的变更 |
| --- | --- |
| 11.1.3-5 | 首次修补 vhost-net 的 CVE-2026-137688，仍有未覆盖情形 |
| 11.1.3-6 | 补入 PCI 网卡相关 CVE-2026-144214 与 xHCI 的 CVE-2026-132203 |
| 11.1.3-7 | 补全 vhost-net 修复，并处理 OVMF 配合 virtiofs 的启动回归 |

以下三项未确认 PVE 对应修复版本，独立列为人工复核。用 `qm config <VMID> --current` 核对实际设备及自定义参数，并跟踪厂商公告。不要把 Debian 的 qemu 包版本直接套用到 PVE。

- [CVE-2026-148665](https://security-tracker.debian.org/tracker/CVE-2026-148665) 涉及 virtio-pci。
- [CVE-2026-157256](https://security-tracker.debian.org/tracker/CVE-2026-157256) 涉及 virtio-gpu。
- [CVE-2026-128868](https://security-tracker.debian.org/tracker/CVE-2026-128868) 涉及 rtl8139。

复查从 `qm list` 获取本机 PID，比较 `/proc/<PID>/exe` 与磁盘上的标准 QEMU 文件。**待切换** 表明程序文件已被删除或替换，**文件一致** 仅表明使用相同文件。暂停的 VM 也需核对。按 [Proxmox 维护人员说明](https://forum.proxmox.com/threads/cve-2026-137688-any-eta-for-a-patched-pve-qemu-kvm-package.188223/page-2)，更新后应完整关闭再启动仍在用旧进程的 VM，或热迁移至已更新且兼容的节点。在客户机内重启不会替换宿主机进程。

## KVM 运行内核

按 [PVE 内核变更记录](https://github.com/proxmox/pve-kernel/blob/master/debian/changelog) 的修复描述与 Linux CVE 条目对应，作为 **x86_64 的 PVE 7.0 系列内核**复查基线。这里的 7.0 是内核版本。只比较 `uname -r`，不按已安装的最高版本判断，其他分支需查对应补丁。

| 运行内核基线 | 对应问题 |
| --- | --- |
| 7.0.14-33-pve | [CVE-2026-146228](https://nvd.nist.gov/vuln/detail/CVE-2026-146228) VMX 中断投递 |
| 7.0.14-33-pve | [CVE-2026-146232](https://ubuntu.com/security/CVE-2026-146232)、[CVE-2026-146233](https://ubuntu.com/security/CVE-2026-146233)、[CVE-2026-146238](https://ubuntu.com/security/CVE-2026-146238) MMU 与 TLB 刷新 |
| 7.0.14-33-pve | [CVE-2026-146236](https://ubuntu.com/security/CVE-2026-146236)、[CVE-2026-146237](https://ubuntu.com/security/CVE-2026-146237) APIC 与 VMX 定时器 |
| 7.0.14-37-pve | [CVE-2026-157691](https://ubuntu.com/security/CVE-2026-157691) MMU 预取页映射 |

## 更新与复查

1. 用 `apt-cache policy <包名>` 核对已安装版本、来源与本地候选版本，用 `apt-mark showhold` 核对锁定项。不同仓库到达修复版本的时间可能不同。若当前渠道暂缺补丁，限制相关权限和不可信负载，跟踪官方更新。
2. 确认备份可恢复、管理控制台可用、集群有足够迁移容量和仲裁余量。按既有维护流程刷新软件包列表并审查更新计划，使用受支持的 PVE 软件源逐节点更新。
3. 内核更新后复核启动固定项，保留可回退内核。安排迁移或停机，重启节点并核对 `uname -r`。确认集群、网络、存储和 VM 正常后再继续下一节点。
4. 在每台节点重跑 **9 → 4 → 1**。处理仍低于基线、旧进程、包被锁定和未知项。遇到启动或迁移回归时暂停后续节点，按预案回退并保留风险限制。

#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Ciriu Networks

# 版本依据和适用范围见 Docs/security-review-2026-12.md。
security_review_menu() {
    run_menu "专项漏洞复查 · 2026 年 12 月" security_review_render security_review_dispatch "0-4"
}

security_review_render() {
    show_menu_option "1" "全部复查（只读）"
    show_menu_option "2" "PVE 安全公告（权限、集群、控制台、VM 与容器）"
    show_menu_option "3" "QEMU 设备与运行中的虚拟机"
    show_menu_option "4" "KVM 与当前运行内核"
}

security_review_dispatch() {
    local failed=0
    case "$1" in
        1|2|3|4) ;;
        *) return 1 ;;
    esac
    echo "本节点只读复查 · 截至 2026-12-24 · 适用于 PVE 9 官方包"
    echo "仅核对所列修复基线。定制包、回移补丁、实际暴露情况需人工确认。"
    if [[ $1 == 1 || $1 == 2 ]]; then
        security_review_pve || failed=1
    fi
    if [[ $1 == 1 || $1 == 3 ]]; then
        security_review_qemu || failed=1
    fi
    if [[ $1 == 1 || $1 == 4 ]]; then
        security_review_kernel || failed=1
    fi
    echo
    echo "处置：备份并验证回滚方案，在维护窗口用 PVE 官方源更新，逐节点复查。"
    echo "可用 apt-cache policy <包名> 查看本地候选版本。若未达标，请跟踪官方公告。"
    echo "依据：https://github.com/PVE-Tools/PVE-Tools-9/blob/main/Docs/security-review-2026-12.md"
    (( failed == 0 )) || return 2
    return 0
}

# 保留 hold 标记。未安装、残留配置和查询失败均不能当作已修复。
security_review_package() {
    local package="$1" record status version rc=0
    record=$(dpkg-query -W -f='${db:Status-Abbrev}|${Version}' "$package" 2>/dev/null) || rc=$?
    if (( rc == 1 )); then
        echo "  [未找到] $package 请确认该组件是否安装。" >&2
        return 0
    elif (( rc != 0 )); then
        echo "  [未知] 无法查询 $package，请检查 dpkg 数据库。" >&2
        return 1
    fi
    IFS='|' read -r status version <<< "$record"
    [[ $status == ?'i ' && -n $version ]] || return 0
    if [[ $status == 'h'* ]]; then
        echo "  [已锁定] $package 请核对锁定原因和包来源，常规更新可能跳过此包。" >&2
    fi
    printf '%s\n' "$version"
}

# 低于基线是有效的检查结果。比较器出错则报告采集失败。
security_review_baseline() {
    local current="$1" minimum="$2" issue="$3" result
    if [[ -z $current ]]; then
        result="未知"
    elif dpkg --compare-versions "$current" ge "$minimum" 2>/dev/null; then
        result="达到基线"
    elif [[ $? == 1 ]]; then
        result="低于基线"
    else
        echo "  [未知] $issue（版本比较失败）"
        return 1
    fi
    echo "  [$result] $issue（基线 $minimum）"
}

security_review_corosync() {
    local key="${1:-/etc/corosync/authkey}" metadata
    if [[ ! -e $key && ! -L $key ]]; then
        echo "  [跳过] 未发现 corosync/authkey，若已组建集群请人工确认。"
    elif [[ ! -f $key || -L $key ]] || ! metadata=$(stat -c '%u:%a' -- "$key" 2>/dev/null); then
        echo "  [未知] 无法核对 corosync/authkey 文件属性。"
        return 1
    elif [[ $metadata == 0:400 ]]; then
        echo "  [符合] corosync/authkey 由 root 持有，权限 0400。"
    else
        echo "  [待核对] corosync/authkey 的 UID:权限 为 $metadata，预期 0:400。请评估历史暴露。"
    fi
}

security_review_pve() {
    local package minimum issue version previous="" failed=0
    echo
    echo "【PVE 安全公告 · PSA-2026】"
    while IFS='|' read -r package minimum issue; do
        if [[ $previous != "$package" ]]; then
            version=$(security_review_package "$package") || failed=1
            echo "$package  ${version:-未安装或状态未知}"
            previous=$package
        fi
        security_review_baseline "$version" "$minimum" "$issue" || failed=1
    done <<'EOF'
vncterm|1.9.3|00144 · CVE-2026-157310 / CVE-2026-157866 VNC 控制台
spiceterm|3.4.3|00144 · CVE-2026-157311 / CVE-2026-157312 / CVE-2026-157313 SPICE 控制台
libpve-network-api-perl|1.6.16|00136 · CVE-2026-158251 SDN 子网命令注入
libpve-cluster-perl|9.1.12|00120 · 登录提示跨站脚本
libpve-cluster-api-perl|9.1.18|00127 · Corosync 认证文件权限
libpve-access-control|9.2.4|00122 / 00123 / 00126 · OIDC 与双因素认证权限
libpve-access-control|9.2.5|00140 · 空密码或过期 PAM 账户
libpve-access-control|9.2.6|00141 · PAM 认证错误处理
libpve-rs-perl|0.16.9|00142 · perlmod 字符串校验
qemu-server|9.2.19|00128 · Windows Cloud-Init 凭据泄露
qemu-server|9.2.25|00130 / 00133 / 00135 / 00137 / 00138 · 快照、远程迁移、恢复与模板权限
pve-container|6.1.29|00124 / 00125 · LXC 环境变量与宿主机文件泄露
pve-container|6.1.30|00131 / 00132 / 00134 · 容器备份、恢复与 DHCP
lxc-pve|7.0.0-3|00132 · 宿主机管理的 DHCP（同时要求 pve-container 达标）
EOF
    security_review_corosync || failed=1
    echo "更新前收紧 VM.Console 与 SDN 管理授权。更新后重开控制台会话，核查各节点 SDN 配置和权限。"
    echo "核查 PAM 与双因素认证设置。若曾暴露凭据，请安排轮换。更新前避免恢复不可信备份。"
    (( failed == 0 ))
}

# qm list 的 PID 列也覆盖暂停的 VM。只比对宿主机可执行文件，不读客户机数据。
security_review_vms() {
    local listing vmid state pid extra exe target count=0 failed=0
    local proc_root="${1:-/proc}" bin_dir="${2:-/usr/bin}"
    if ! listing=$(LC_ALL=C qm list 2>/dev/null); then
        echo "  [未知] 无法读取 qm list，请检查 PVE 服务。"
        return 1
    fi
    while read -r vmid _ state _ _ pid extra; do
        [[ -z $vmid || ( $vmid == VMID && $pid == PID ) ]] && continue
        if [[ ! $vmid =~ ^[0-9]+$ || ! $pid =~ ^[0-9]+$ || -n $extra ]]; then
            echo "  [未知] 无法解析 qm list 记录。"
            failed=1
            continue
        fi
        [[ $state == stopped && $pid == 0 ]] && continue
        count=$((count + 1))
        exe="$proc_root/$pid/exe"
        if [[ $pid == 0 ]] || ! target=$(readlink "$exe" 2>/dev/null); then
            echo "  [未知] VM $vmid 无法读取进程，请复查。"
            failed=1
        elif [[ $target == *' (deleted)' ]]; then
            echo "  [待切换] VM $vmid 仍运行已被替换的程序。"
        elif [[ ! $exe -ef "$bin_dir/qemu-system-x86_64" && ! $exe -ef "$bin_dir/qemu-system-aarch64" ]]; then
            echo "  [待核对] VM $vmid 的程序与标准 QEMU 文件不一致。"
        else
            echo "  [文件一致] VM $vmid 使用当前磁盘上的 QEMU。"
        fi
    done <<< "$listing"
    if (( count == 0 && failed == 0 )); then
        echo "  本节点没有运行中的 VM。"
    fi
    (( failed == 0 ))
}

security_review_qemu() {
    local version failed=0
    echo
    echo "【QEMU 包与运行进程】"
    version=$(security_review_package pve-qemu-kvm) || failed=1
    echo "pve-qemu-kvm  ${version:-未安装或状态未知}"
    security_review_baseline "$version" 11.1.3-6 "CVE-2026-144214 / CVE-2026-132203 PCI 网卡与 xHCI" || failed=1
    security_review_baseline "$version" 11.1.3-7 "CVE-2026-137688 vhost-net（PSA-2026-00148，含后续补丁）" || failed=1
    echo "  [人工复核] CVE-2026-148665 virtio-pci、CVE-2026-157256 virtio-gpu、CVE-2026-128868 rtl8139"
    echo "  请核对 VM 设备及最新 PVE 修复公告。以上版本基线不涵盖这三项。"
    security_review_vms || failed=1
    echo "更新后完整关闭再启动仍用旧程序的 VM，或热迁移到已更新节点。仅在客户机内重启无效。"
    (( failed == 0 ))
}

security_review_kernel() {
    local release current="" failed=0
    echo
    echo "【KVM x86 · 当前运行内核】"
    if ! release=$(uname -r) || [[ -z $release ]]; then
        echo "  [未知] 无法读取运行内核版本。"
        return 1
    fi
    echo "uname -r  $release"
    if [[ $release =~ ^7\.0\.[0-9]+-[0-9]+-pve$ && $(uname -m) == x86_64 ]]; then
        current=${release%-pve}
    else
        echo "  [人工复核] 仅对 PVE 7.0 系列 x86_64 内核比较版本，其他分支请核对对应变更记录。"
    fi
    security_review_baseline "$current" 7.0.14-33 "CVE-2026-146236 / CVE-2026-146237 APIC 与 VMX 定时器" || failed=1
    security_review_baseline "$current" 7.0.14-33 "CVE-2026-146228 VMX 中断投递" || failed=1
    security_review_baseline "$current" 7.0.14-33 "CVE-2026-146232 / CVE-2026-146233 / CVE-2026-146238 MMU 刷新" || failed=1
    security_review_baseline "$current" 7.0.14-37 "CVE-2026-157691 MMU 预取页映射" || failed=1
    echo "更新内核后检查引导固定项，安排迁移或停机并重启宿主机，再以 uname -r 复查。"
    (( failed == 0 ))
}

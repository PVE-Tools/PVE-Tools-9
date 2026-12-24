#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Ciriu Networks
# shellcheck disable=SC2034,SC2317
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
# shellcheck source=/dev/null
source lib/menu.sh
# shellcheck source=/dev/null
source src/modules/09-security/init.sh
# shellcheck source=/dev/null
source src/modules/09-security/security-review.sh

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
checks=0
expect() {
    if [[ $output != *"$1"* ]]; then
        printf 'FAIL: expected %s in\n%s\n' "$1" "$output" >&2
        exit 1
    fi
    checks=$((checks + 1))
}
run_case() {
    local expected=$1 status=0
    shift
    output=$("$@" 2>&1) || status=$?
    if [[ $status != "$expected" ]]; then
        printf 'FAIL: %s returned %s (expected %s)\n%s\n' "$*" "$status" "$expected" "$output" >&2
        exit 1
    fi
    checks=$((checks + 1))
}

# CI uses Debian dpkg. Git Bash only needs numeric fixture comparisons.
if ! command -v dpkg >/dev/null; then
    # shellcheck disable=SC2329
    dpkg() {
        [[ $1 == --compare-versions && $3 == ge ]] || return 2
        [[ $(printf '%s\n' "$2" "$4" | sort -V | tail -1) == "$2" ]]
    }
fi
qemu_version=11.1.3-6
dpkg-query() {
    case "${!#}" in
        pve-qemu-kvm) echo "hi |$qemu_version" ;;
        libpve-network-api-perl) echo 'ii |1.6.15' ;;
        spiceterm) echo 'rc |3.4.3' ;;
        vncterm) echo 'ii |1.9.3' ;;
        libpve-access-control) echo 'ii |9.2.5' ;;
        qemu-server) echo 'ii |9.2.24' ;;
        pve-container) echo 'ii |6.1.30' ;;
        lxc-pve) echo 'ii |7.0.0-2' ;;
        *) return "${query_rc:-1}" ;;
    esac
}
kernel=7.0.14-33-pve
arch=x86_64
uname() {
    case "$1" in
        -r) echo "$kernel" ;;
        -m) echo "$arch" ;;
        *) return 1 ;;
    esac
}
qm() {
    [[ $1 == list ]] || return 2
    echo "${vms:-}"
    return "${qm_rc:-0}"
}

run_case 0 security_review_dispatch 1
expect '[低于基线] 00136'
expect '[达到基线] 00144 · CVE-2026-157310'
expect '[未知] 00144 · CVE-2026-157311'
expect '[未知] 00120'
expect '[达到基线] 00140'
expect '[低于基线] 00141'
expect '[达到基线] 00128'
expect '[低于基线] 00130'
expect '[达到基线] 00131'
expect '[低于基线] 00132'
expect '[已锁定] pve-qemu-kvm'
expect '[达到基线] CVE-2026-144214'
expect '[低于基线] CVE-2026-137688'
expect '[人工复核] CVE-2026-148665'
expect '本节点没有运行中的 VM'
expect '[达到基线] CVE-2026-146236'
expect '[低于基线] CVE-2026-157691'
[[ $(grep -oE 'CVE-2026-[0-9]+' <<< "$output" | sort -u | wc -l) == 19 ]]
query_rc=2 run_case 2 security_review_dispatch 2
expect '无法查询'
qemu_version=11.1.3-7 run_case 0 security_review_dispatch 3
expect '[达到基线] CVE-2026-137688'
qemu_version=11.1.3-5 run_case 0 security_review_dispatch 3
expect '[低于基线] CVE-2026-144214'
expect '[低于基线] CVE-2026-137688'
kernel=7.0.14-37-pve run_case 0 security_review_dispatch 4
expect '[达到基线] CVE-2026-157691'
kernel=7.0.14-9-pve run_case 0 security_review_dispatch 4
expect '[低于基线] CVE-2026-146236'
kernel=7.1.0-1-pve run_case 0 security_review_dispatch 4
expect '[未知] CVE-2026-146236'
arch=aarch64 run_case 0 security_review_dispatch 4
expect '[未知] CVE-2026-157691'
run_case 1 security_review_dispatch 8

# Verify permissions without opening the key. Exercise real inode comparisons
# on hard links, stubbing readlink for the Linux /proc deleted-file suffix.
: > "$tmp/key"
permissions=0:400
stat() { echo "$permissions"; }
run_case 0 security_review_corosync "$tmp/key"
expect '[符合]'
permissions=0:644 run_case 0 security_review_corosync "$tmp/key"
expect '[待核对]'
mkdir "$tmp/11" "$tmp/12" "$tmp/13"
: > "$tmp/qemu-system-x86_64"
ln "$tmp/qemu-system-x86_64" "$tmp/11/exe"
: > "$tmp/13/exe"
readlink() {
    case "$1" in
        */11/exe) echo "$tmp/qemu-system-x86_64" ;;
        */12/exe) echo '/usr/bin/qemu-system-x86_64 (deleted)' ;;
        */13/exe) echo '/custom/kvm' ;;
        *) return 1 ;;
    esac
}
vms=' VMID NAME STATUS MEM(MiB) BOOTDISK(GiB) PID
  100 web running 512 32.00 11
  101 app paused 512 32.00 12
  102 db running 512 32.00 13
  103 off stopped 512 32.00 0'
run_case 0 security_review_vms "$tmp" "$tmp"
expect '[文件一致] VM 100'
expect '[待切换] VM 101'
expect '[待核对] VM 102'
[[ $output != *'VM 103'* ]]
vms='104 vm running 512 32.00 14' run_case 2 security_review_dispatch 3
expect '[未知] VM 104'
vms='bad record' run_case 2 security_review_dispatch 3
expect '无法解析'

# Real nested menu dispatch preserves a failed collection through later success.
PRIMARY='' CYAN='' RED='' NC='' UI_DIVIDER=''
clear() { :; }
pause_function() { :; }
show_menu_option() { :; }
show_menu_header() { :; }
show_menu_footer() { :; }
log_error() { echo "$*"; }
log_warn() { echo "$*"; }
qm_rc=1 run_case 2 security_center_menu <<< $'4\n1\n4\n0\n0'
expect '无法读取 qm list'
expect 'CVE-2026-157691'
run_case 0 security_center_menu <<< $'4\n0\n0'
[[ $output != *CVE-* ]]
dpkg() { return 2; }
run_case 2 security_review_dispatch 4
expect '版本比较失败'
echo "PASS: $checks security review checks"

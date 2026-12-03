#!/usr/bin/env bash
# Preflight probe for the TB375FC test rig (TB373FU firmware, KernelSU LKM, Shizuku-Next).
# Reads the device through adb, prints what the gate assumes, and exits non-zero on a mismatch.
# Not a gate: it records no route result. See docs/development/device-test-environment.md
#
# Usage: bash tools/device-gate/probe-env.sh [--release <uname -r>] [--loose]
#   --release  expect another kernel release (default: the TB375FC profile release)
#   --loose    report mismatches without a non-zero exit

set -uo pipefail

default_release="6.1.138-android14-11-g151cf2b6bfbe-ab13719792"
release="$default_release"
strict=1
adb_bin="${ADB:-adb}"

while [ $# -gt 0 ]; do
    case "$1" in
        --release)
            [ $# -ge 2 ] || { echo "--release needs a value" >&2; exit 2; }
            release="$2"
            shift 2
            ;;
        --loose)
            strict=0
            shift
            ;;
        -h|--help)
            sed -n '2,11p' "$0"
            exit 0
            ;;
        *)
            echo "unknown argument: $1" >&2
            exit 2
            ;;
    esac
done

repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
profile="${repo_root}/app/src/main/assets/kernel_profiles/${release}.conf"
index="${repo_root}/app/src/main/assets/kernel_profiles/index.conf"

fails=0
section() { printf '\n%s\n' "$1"; }
ok() { printf '  ok     %s\n' "$1"; }
bad() { printf '  FAIL   %s\n' "$1"; fails=$((fails + 1)); }
info() { printf '  info   %s\n' "$1"; }
strip_cr() { tr -d '\r'; }
sh_() { "$adb_bin" shell "$@" 2>/dev/null | strip_cr; }
prop() { sh_ getprop "$1"; }

command -v "$adb_bin" >/dev/null 2>&1 || {
    echo "adb not found: install platform-tools or set ADB=/path/to/adb" >&2
    exit 2
}

section "device"
serial="$("$adb_bin" devices | awk 'NR > 1 && $2 == "device" { print $1 }')"
device_count="$(printf '%s' "$serial" | grep -c . || true)"
if [ "$device_count" -ne 1 ]; then
    "$adb_bin" devices
    bad "expected exactly one authorised device, found ${device_count}"
    printf '\n%s\n' "aborted: no single device to probe"
    exit 1
fi
info "serial ${serial}"

model="$(prop ro.product.model)"
name="$(prop ro.product.device)"
build="$(prop ro.build.display.id)"
fingerprint="$(prop ro.build.fingerprint)"
sdk="$(prop ro.build.version.sdk)"
kernel="$(sh_ uname -r)"
selinux="$(sh_ getenforce)"

info "model    ${model}"
info "device   ${name}"
info "build    ${build}"
info "api      ${sdk}"
info "selinux  ${selinux}"
case "$fingerprint" in
    *TB373FU* | *tb373fu*) ok "firmware fingerprinted as TB373FU" ;;
    "") info "no fingerprint reported" ;;
    *) info "firmware is not obviously TB373FU: ${fingerprint}" ;;
esac

section "kernel"
info "uname -r ${kernel}"
if [ "$kernel" = "$release" ]; then
    ok "kernel release matches ${release}"
else
    bad "kernel release is '${kernel}', expected '${release}' (the app refuses a non-matching profile)"
fi

section "profile in this tree"
if [ -f "$profile" ]; then
    ok "$(basename "$profile") exists"
else
    bad "$(basename "$profile") missing"
fi
if [ -f "$index" ] && grep -q "\"${release}\"" "$index"; then
    ok "release listed in index.conf"
elif [ -f "$index" ] && grep -q "${release}" "$index"; then
    ok "release listed in index.conf"
else
    bad "release not listed in index.conf"
fi

section "root manager"
packages="$("$adb_bin" shell pm list packages 2>/dev/null | strip_cr | sed 's/^package://')"
managers="$(printf '%s\n' "$packages" | grep -Ei 'kernelsu|sukisu|resukisu|badasu|kowsu|apatch' || true)"
if [ -z "$managers" ]; then
    info "none installed: W1/W2 still grant uid 0, but no module is loaded"
else
    while IFS= read -r pkg; do
        [ -n "$pkg" ] || continue
        version="$("$adb_bin" shell dumpsys package "$pkg" 2>/dev/null | strip_cr \
            | grep -m1 -E 'versionName=' | sed 's/.*versionName=//')"
        info "${pkg} versionName=${version:-unknown}"
    done <<< "$managers"
fi
info "kernel-side root not probed: run 'adb shell su -c id' and approve the prompt on the device"

section "shell entry"
shizuku_pkgs="$(printf '%s\n' "$packages" | grep -i shizuku || true)"
if [ -z "$shizuku_pkgs" ]; then
    info "no Shizuku package installed: the app falls back to its own entry (W3 runs)"
else
    printf '%s\n' "$shizuku_pkgs" | while IFS= read -r pkg; do
        [ -n "$pkg" ] || continue
        info "package ${pkg}"
    done
    server="$(sh_ 'ps -A -o USER,NAME 2>/dev/null | grep -i shizuku_server || ps -A | grep -i shizuku_server' | head -1)"
    if [ -n "$server" ]; then
        info "server ${server}"
        case "$server" in
            root* | u0_a*)
                info "server does not run as shell: this run cannot be attributed to the shell entry"
                ;;
            *) ok "server runs unprivileged (shell entry)" ;;
        esac
    else
        info "server not running: start it through USB debugging before a gate run"
    fi
fi

section "app"
if printf '%s\n' "$packages" | grep -qx 'org.lsposed.lsprivilege'; then
    version="$("$adb_bin" shell dumpsys package org.lsposed.lsprivilege 2>/dev/null | strip_cr \
        | grep -m1 -E 'versionName=' | sed 's/.*versionName=//')"
    ok "LSPrivilege installed, versionName=${version:-unknown}"
else
    bad "org.lsposed.lsprivilege is not installed"
fi

section "gate preconditions"
info "cold boot and a single route are operator steps; this probe cannot check them"
info "logs land in Download/lsprivilege-debug-log/<time>/ on the device"

printf '\n%s\n' "summary: ${fails} mismatch(es)"
if [ "$fails" -gt 0 ] && [ "$strict" -eq 1 ]; then
    exit 1
fi
exit 0

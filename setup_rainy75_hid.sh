#!/usr/bin/env bash
# =============================================================================
# Rainy75 V2 (WOB LAB, VID 36b0) Linux hidraw 权限配置
#
# 作用：让普通用户和 Chrome/Edge 的 WebHID（网页驱动 wobwxe.com）能读写
#       Rainy75 V2 的 hidraw 接口（含 2.4G 接收器与有线模式）。
#
# 用法：sudo bash setup_rainy75_hid.sh
# 验证：google-chrome https://www.wobwxe.com/
# =============================================================================
set -euo pipefail

RULE_FILE="/etc/udev/rules.d/60-rainy75.rules"
VENDOR_ID="36b0"          # 真实 idVendor 是 36b0，不是 036b（HID_ID 拆位易错）
REAL_USER="${SUDO_USER:-$(logname 2>/dev/null || echo ubuntu)}"

if [[ ${EUID} -ne 0 ]]; then
    echo "请用 root 运行：sudo bash $0" >&2
    exit 1
fi

# --- 1. 写入 udev 规则 -------------------------------------------------------
cat <<EOF >"${RULE_FILE}"
# WOB LAB Rainy75 V2 / Evision (VID ${VENDOR_ID}) —— 允许普通用户读写 hidraw
# 用途：Chrome WebHID 网页驱动（wobwxe.com）、rainy75 电量脚本
# 2.4G 接收器 idProduct=3071；有线模式为其他 PID，故只按 VID 匹配
SUBSYSTEM=="hidraw", ATTRS{idVendor}=="${VENDOR_ID}", MODE="0660", GROUP="input", TAG+="uaccess", \\
  TAG+="snap_chromium_chromium", TAG+="snap_chromium_chromedriver", \\
  TAG+="snap_brave_brave", TAG+="snap_vivaldi_vivaldi", TAG+="snap_opera_opera"
SUBSYSTEM=="usb", ATTRS{idVendor}=="${VENDOR_ID}", MODE="0660", GROUP="input", TAG+="uaccess", \\
  TAG+="snap_chromium_chromium", TAG+="snap_chromium_chromedriver", \\
  TAG+="snap_brave_brave", TAG+="snap_vivaldi_vivaldi", TAG+="snap_opera_opera"
EOF
chmod 0644 "${RULE_FILE}"
echo "[1/4] 规则已写入 ${RULE_FILE}"

# --- 2. 重载并触发 -----------------------------------------------------------
udevadm control --reload-rules
udevadm trigger --subsystem-match=hidraw --action=add
udevadm trigger --subsystem-match=hid    --action=change
udevadm trigger --subsystem-match=usb    --action=change
sleep 1
echo "[2/4] udev 规则已重载并触发"

# --- 3. 收集本设备的 hidraw 节点 --------------------------------------------
mapfile -t NODES < <(
    for d in /sys/class/hidraw/hidraw*; do
        [[ -e ${d} ]] || continue
        if udevadm info -a -p "${d}" 2>/dev/null | grep -q "ATTRS{idVendor}==\"${VENDOR_ID}\""; then
            basename "${d}"
        fi
    done
)

if [[ ${#NODES[@]} -eq 0 ]]; then
    echo "[3/4] 未发现 Rainy75 V2（VID ${VENDOR_ID}）的 hidraw 节点。"
    echo "      请确认 2.4G 接收器已插入或键盘已用 USB 线连接，然后重跑本脚本。"
    exit 0
fi
echo "[3/4] 识别到接口：${NODES[*]}"

# --- 4. 校验权限；未生效则临时补齐 -------------------------------------------
NEED_FIX=0
for n in "${NODES[@]}"; do
    perm=$(stat -c '%a %U %G' "/dev/${n}")
    if [[ ${perm} != "660 root input" ]]; then
        NEED_FIX=1
    fi
done

if [[ ${NEED_FIX} -eq 1 ]]; then
    echo "[4/4] udev 未重放 hidraw 节点权限（常见），先临时补齐："
    for n in "${NODES[@]}"; do
        chgrp input "/dev/${n}"
        chmod 660 "/dev/${n}"
        setfacl -m "u:${REAL_USER}:rw" "/dev/${n}" 2>/dev/null || true
    done
    echo "      已临时修复；若重启后失效，拔插一次接收器即可让 udev 规则接管。"
else
    echo "[4/4] 节点权限已符合预期（root:input 0660）。"
fi

# --- 结果输出 ----------------------------------------------------------------
echo
echo "================ 当前状态 ================"
for n in "${NODES[@]}"; do
    ls -l "/dev/${n}"
    getfacl "/dev/${n}" 2>/dev/null | grep -E '^user:' || true
done

echo
echo "以普通用户 ${REAL_USER} 验证 O_RDWR 打开："
VERIFY_PY="$(mktemp /tmp/rainy75_verify.XXXXXX.py)"
cat >"${VERIFY_PY}" <<'PY'
import os, sys
for n in sys.argv[1:]:
    p = "/dev/" + n
    try:
        fd = os.open(p, os.O_RDWR | os.O_NONBLOCK)
        os.close(fd)
        print(f"  {p:16s} O_RDWR OK")
    except OSError as e:
        print(f"  {p:16s} FAIL: {e}")
PY
chmod 0644 "${VERIFY_PY}"
if command -v runuser >/dev/null 2>&1; then
    runuser -u "${REAL_USER}" -- python3 "${VERIFY_PY}" "${NODES[@]}" || true
else
    su -s /bin/bash "${REAL_USER}" -c "python3 ${VERIFY_PY} ${NODES[*]}" || true
fi
rm -f "${VERIFY_PY}"

cat <<'TIP'

下一步：用 Chrome/Edge 打开网页驱动
    google-chrome https://www.wobwxe.com/
点连接 → 弹窗选 "Rainy75 V2 - 2.4G"（多条目时优先 vendor collection）。

若页面一直"正在加载设备信息"：插 USB 线改有线模式再试
（2.4G vendor 回包需 5~12 秒，网页驱动可能按有线超时设计）。
排障日志：chrome://device-log ；占用检查：lsof /dev/hidraw5
TIP


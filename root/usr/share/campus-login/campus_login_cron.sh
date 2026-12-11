#!/bin/sh
# =============================================================================
# campus_login_cron.sh —— 定时 / 启动 / WAN 热插拔守卫脚本
#   - 优先读取 OpenWrt UCI（campus_login.main.enabled / log_file）
#   - 先跑 --status，已在线直接返回，避免无谓重登
#   - 默认失败重试 3 次（间隔 60 秒）；传入 --once 时只尝试 1 次（用于启动/热插拔）
#   - 锁放在 /tmp（内存盘），避免意外断电残留闪存死锁
# =============================================================================

DIR="${CAMPUS_DIR:-/usr/share/campus-login}"
LOG_SIZE_LIMIT=204800
MAX_TRIES=3
[ "$1" = "--once" ] && MAX_TRIES=1

LOG_FILE="${CAMPUS_LOG_FILE:-}"
ENABLED="1"
CRON_RELOGIN="0"
if command -v uci >/dev/null 2>&1; then
    _u_en=$(uci -q get campus_login.main.enabled 2>/dev/null)
    _u_log=$(uci -q get campus_login.main.log_file 2>/dev/null)
    _u_relogin=$(uci -q get campus_login.main.cron_relogin 2>/dev/null)
    [ -n "$_u_en" ] && ENABLED="$_u_en"
    [ -z "$LOG_FILE" ] && [ -n "$_u_log" ] && LOG_FILE="$_u_log"
    [ -n "$_u_relogin" ] && CRON_RELOGIN="$_u_relogin"
fi
LOG_FILE="${LOG_FILE:-/var/log/campus_login.log}"
mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true

logf() {
    printf '[%s] %s\n' "$(date '+%F %H:%M:%S')" "$*" >> "$LOG_FILE"
}

if [ "$ENABLED" != "1" ]; then
    exit 0
fi

# 日志轮转
if [ -f "$LOG_FILE" ]; then
    _sz=$(wc -c < "$LOG_FILE" 2>/dev/null | tr -d ' ')
    if [ -n "$_sz" ] && [ "$_sz" -gt "$LOG_SIZE_LIMIT" ]; then
        mv -f "$LOG_FILE" "${LOG_FILE}.1" 2>/dev/null
    fi
fi

# 串行化防重入（放在 /tmp 内存盘）
LOCK="${CAMPUS_LOCK_DIR:-/tmp/campus_login.lock}"
if ! mkdir "$LOCK" 2>/dev/null; then
    logf "上一次任务仍在运行，跳过"
    exit 0
fi
trap 'rmdir "$LOCK" 2>/dev/null' EXIT INT TERM

if [ "$MAX_TRIES" = 1 ]; then
    logf "=== 自动触发检查开始 ==="
else
    logf "=== 定时任务开始 ==="
fi

i=1
while [ "$i" -le "$MAX_TRIES" ]; do
    if [ "$MAX_TRIES" != 1 ] && [ "$CRON_RELOGIN" = "1" ]; then
        logf "已开启定时重锚（先下线再重登），执行强制重登（第 $i 次尝试）"
        if sh "$DIR/campus_login.sh" --force >> "$LOG_FILE" 2>&1; then
            logf "定时重登成功（24h 周期已重置）"
            exit 0
        fi
    else
        sh "$DIR/campus_login.sh" --status >/dev/null 2>&1
        case $? in
            0)
                logf "已在线，跳过登录"
                exit 0
                ;;
            1)
                logf "未认证，发起登录（第 $i 次尝试）"
                ;;
            *)
                logf "无法判断认证状态，按未认证处理（第 $i 次尝试）"
                ;;
        esac

        if sh "$DIR/campus_login.sh" >> "$LOG_FILE" 2>&1; then
            logf "登录成功"
            exit 0
        fi
    fi

    i=$((i + 1))
    if [ "$i" -le "$MAX_TRIES" ]; then
        logf "登录失败，等待 ${CAMPUS_RETRY_WAIT:-60} 秒后重试"
        sleep "${CAMPUS_RETRY_WAIT:-60}"
    fi
done

logf "认证尝试失败，请检查：账号/运营商绑定、网关地址、网络连通性"
exit 1

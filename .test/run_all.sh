#!/bin/sh
# =============================================================================
# luci-app-campus-login 离线回归测试套件（不访问真实网络）
# 用法：cd content/luci-app-campus-login && sh .test/run_all.sh
# =============================================================================
set -u

PKG=$(cd "$(dirname "$0")/.." && pwd) || exit 1
CORE="$PKG/root/usr/share/campus-login"
RPCD="$PKG/root/usr/libexec/rpcd/luci.campus_login"

PY=""
for _p in python3 python; do
    if command -v "$_p" >/dev/null 2>&1 && "$_p" -c "import sys" >/dev/null 2>&1; then
        PY="$_p"
        break
    fi
done

M=$(mktemp -d)
trap 'rm -rf "$M"' EXIT

PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); }
bad() { FAIL=$((FAIL + 1)); echo "    FAIL: $1"; }
eq()  { if [ "$1" = "$2" ]; then ok; else bad "$3 (got [$1] want [$2])"; fi; }

echo "== 1. 静态检查：Shell 语法 (sh -n) 与 LF 换行符"
SHELL_FILES="
$CORE/campus_lib.sh
$CORE/campus_login.sh
$CORE/campus_login_cron.sh
$PKG/root/usr/bin/campus-login
$RPCD
$PKG/root/etc/init.d/campus_login
$PKG/root/etc/hotplug.d/iface/95-campus-login
$PKG/root/etc/uci-defaults/99-luci-app-campus-login
$PKG/scripts/build_apk.sh
$PKG/scripts/install_on_router.sh
"
for f in $SHELL_FILES; do
    if sh -n "$f" 2>/dev/null; then
        ok
    else
        bad "sh -n 语法检查失败: $f"
    fi
    if [ -n "$PY" ]; then
        _crlf=$("$PY" -c "import sys; print(sys.stdin.buffer.read().count(b'\r\n'))" < "$f")
        eq "$_crlf" "0" "不得含 CRLF: $f"
    fi
done

echo "== 2. 静态检查：LuCI menu.d / acl.d JSON 合法性"
if [ -n "$PY" ]; then
    for jf in \
        "$PKG/root/usr/share/luci/menu.d/luci-app-campus-login.json" \
        "$PKG/root/usr/share/rpcd/acl.d/luci-app-campus-login.json"; do
        if PYTHONUTF8=1 "$PY" -m json.tool < "$jf" >/dev/null 2>&1; then
            ok
        else
            bad "JSON 格式错误: $jf"
        fi
    done
else
    echo "    WARN: 未检测到 python，跳过 JSON 校验"
fi

echo "== 3. HAR 第 29 条 redirect_uri 逐字符编码回归（622 字符）"
. "$CORE/campus_lib.sh"
RAW='http://10.10.16.101:8080/eportal/login_sso.jsp?wlanuserip=55e66d76b0920c7a02b06de98309e56c&wlanacname=0132ecad19b9517b2b858c2ea937b6e6&ssid=&nasip=e390d472bf1d29acd58af20ee185d666&snmpagentip=&mac=6f28a12c507a6ad21748a8c9ab3d0d2d&t=wireless-v2&url=3438af89ee38ade4fc7b6030da840fd054354a28deb6dd0de16249f830afd2b948ffea5cd0b492173088e4bce3ba1d34568039a61519082345132f5339a14887&apmac=&nasid=0132ecad19b9517b2b858c2ea937b6e6&vid=600bc4cc50f403d1&port=a06155d91561839b&nasportid=5b9da5b08a53a540415dbe3ede93ee4d5119fe250d57534ddd3f6952b9f09a94ffcf7a1011803567'
EXPECTED='http%3A%2F%2F10.10.16.101%3A8080%2Feportal%2Flogin_sso.jsp%253Fwlanuserip%3D55e66d76b0920c7a02b06de98309e56c%26wlanacname%3D0132ecad19b9517b2b858c2ea937b6e6%26ssid%3D%26nasip%3De390d472bf1d29acd58af20ee185d666%26snmpagentip%3D%26mac%3D6f28a12c507a6ad21748a8c9ab3d0d2d%26t%3Dwireless-v2%26url%3D3438af89ee38ade4fc7b6030da840fd054354a28deb6dd0de16249f830afd2b948ffea5cd0b492173088e4bce3ba1d34568039a61519082345132f5339a14887%26apmac%3D%26nasid%3D0132ecad19b9517b2b858c2ea937b6e6%26vid%3D600bc4cc50f403d1%26port%3Da06155d91561839b%26nasportid%3D5b9da5b08a53a540415dbe3ede93ee4d5119fe250d57534ddd3f6952b9f09a94ffcf7a1011803567'
eq "$(redirect_uri_enc "$RAW")" "$EXPECTED" "redirect_uri 编码必须与抓包一致"

# 构造离线 mock 环境 + mock uci 命令
mkdir -p "$M/bin"
cat > "$M/bin/uci" <<EOF
#!/bin/sh
[ "\$1" = "-q" ] && shift
[ "\$1" = "get" ] || exit 0
case "\$2" in
    campus_login.main.enabled) echo "1" ;;
    campus_login.main.phone) echo "13900001234" ;;
    campus_login.main.uid_last8) echo "87654321" ;;
    campus_login.main.service) echo "chinaMobile" ;;
    campus_login.main.gateway) echo "10.20.30.40" ;;
    campus_login.main.wan_iface) echo "wan_test" ;;
    campus_login.main.cron_relogin) [ -f "$M/relogin_on" ] && echo "1" || echo "0" ;;
    campus_login.main.auto_on_up) echo "1" ;;
    campus_login.main.client_id) echo "6d6bc6f3b5f04107a5fc1c62e39dd5f4" ;;
    campus_login.main.log_file) echo "$M/campus.log" ;;
esac
EOF
chmod +x "$M/bin/uci"

echo '{"success":true,"message":"ok","code":200,"data":{"tokenName":"satoken","token":"FIXTURE"}}' > "$M/h_login"
echo '{"success":true,"message":"ok","code":200,"data":true}' > "$M/h_islogin"
echo '{"success":true,"message":"ok","code":200,"data":"http://GW/eportal/login_sso.jsp?wlanuserip=55&code=ABC"}' > "$M/h_oauth"
printf 'HTTP/1.1 302\r\nLocation: http://GW/eportal/success.jsp?userIndex=6533AABBCCDD&keepaliveInterval=0\r\n\r\n' > "$M/h_302"
echo '{"result":"success","message":""}' > "$M/h_logout_ok"

cat > "$M/mock.sh" <<'EOF'
MOCK_DIR=$CAMPUS_DRY_RUN
http_get() {
    printf 'GET %s token=%s\n' "$1" "$3" >> "$MOCK_DIR/calls.log"
    _h=$2
    case "$1" in
        *oauthRedirect*) cat "$MOCK_DIR/h_oauth" ;;
        *) touch "$MOCK_DIR/online"; cat "$MOCK_DIR/h_302" > "$_h" ;;
    esac
}
http_post() {
    printf 'POST %s token=%s json=%s\n' "$1" "$3" "$2" >> "$MOCK_DIR/calls.log"
    case "$1" in
        *loginByPhoneAndUid*) cat "$MOCK_DIR/h_login" ;;
        *) cat "$MOCK_DIR/h_islogin" ;;
    esac
}
http_post_form() {
    printf 'POST_FORM %s data=%s\n' "$1" "$2" >> "$MOCK_DIR/calls.log"
    cat "$MOCK_DIR/h_logout_ok"
}
wan_reset_mock() {
    printf 'WAN_RESET iface=%s wait=%s\n' "$1" "$2" >> "$MOCK_DIR/calls.log"
    rm -f "$MOCK_DIR/online"
}
probe_mock() {
    if [ -f "$MOCK_DIR/online" ]; then
        PROBE_CODE=204; PROBE_LOC=""; return 1
    fi
    PROBE_CODE=302; PROBE_LOC="http://10.20.30.40:8080/eportal/index.jsp?wlanuserip=55&nasip=e3"; return 0
}
EOF

echo "0 4 * * * /usr/share/campus-login/campus_login_cron.sh # campus_login_managed" > "$M/crontab"

echo "== 4. UCI 配置加载 + 登录 + 退出全链路测试"
: > "$M/calls.log"
rm -f "$M/online"
PATH="$M/bin:$PATH" CAMPUS_DRY_RUN="$M" CAMPUS_STATE_DIR="$M" \
    sh "$CORE/campus_login.sh" --force > "$M/out" 2>&1
eq "$?" "0" "UCI 驱动登录应返回 0"
eq "$(grep -c 'json={"phone":"13900001234","uid":"87654321","captchaKey":""}' "$M/calls.log")" "1" "应从 UCI 读取手机号和识别号"
eq "$(grep -c 'serviceName=chinaMobile' "$M/calls.log")" "1" "应从 UCI 读取运营商"
eq "$(cat "$M/campus_login.userindex" 2>/dev/null)" "6533AABBCCDD" "应缓存 userIndex"

: > "$M/calls.log"
PATH="$M/bin:$PATH" CAMPUS_DRY_RUN="$M" CAMPUS_STATE_DIR="$M" \
    sh "$CORE/campus_login.sh" --logout > "$M/out" 2>&1
eq "$?" "0" "UCI 驱动退出应返回 0"
eq "$(grep -c 'WAN_RESET iface=wan_test wait=5' "$M/calls.log")" "1" "退出登录应通过重置 UCI 配置的 wan_iface"
eq "$(test -s "$M/campus_login.suppress_hotplug" && echo yes || echo no)" "yes" "退出登录应写入热插拔抑制时间戳"

echo "== 4b. 已在线时 --force 应先重置 WAN 再重登，且 cron_relogin=1 应触发重登"
touch "$M/online"
: > "$M/calls.log"
PATH="$M/bin:$PATH" CAMPUS_DRY_RUN="$M" CAMPUS_STATE_DIR="$M" \
    sh "$CORE/campus_login.sh" --force > "$M/out" 2>&1
eq "$?" "0" "已在线 --force 应返回 0"
eq "$(grep -c 'WAN_RESET iface=wan_test wait=5' "$M/calls.log")" "1" "已在线 --force 应先重置 WAN"
eq "$(grep -c 'GET .*oauthRedirect' "$M/calls.log")" "1" "重置后应重新完成 SSO 认证"

touch "$M/online" "$M/relogin_on"
: > "$M/calls.log"
PATH="$M/bin:$PATH" CAMPUS_DIR="$CORE" CAMPUS_DRY_RUN="$M" CAMPUS_STATE_DIR="$M" \
    CAMPUS_LOCK_DIR="$M/lock" CAMPUS_LOG_FILE="$M/cron.log" \
    sh "$CORE/campus_login_cron.sh" > /dev/null 2>&1
eq "$?" "0" "cron_relogin=1 时定时任务应返回 0"
eq "$(grep -c 'WAN_RESET iface=wan_test wait=5' "$M/calls.log")" "1" "cron_relogin=1 已在线也应重置 WAN 重登"
rm -f "$M/relogin_on" "$M/online"

echo "== 5. LuCI RPCD (luci.campus_login) JSON-RPC 契约测试"
rpcd_call() {
    PATH="$M/bin:$PATH" \
    CAMPUS_DIR="$CORE" \
    CAMPUS_DRY_RUN="$M" \
    CAMPUS_STATE_DIR="$M" \
    CAMPUS_CRON_FILE="$M/crontab" \
    CAMPUS_LOG_FILE="$M/campus.log" \
        sh "$RPCD" "$@"
}

_list=$(rpcd_call list)
_st_off=$(rpcd_call call get_status)
_login=$(printf '{"force":true}\n' | rpcd_call call do_login)
_st_on=$(rpcd_call call get_status)
_log=$(printf '{"lines":50}\n' | rpcd_call call get_log)
_logout=$(rpcd_call call do_logout)
_clear=$(rpcd_call call clear_log)
_log_empty=$(printf '{"lines":50}\n' | rpcd_call call get_log)

printf '%s\n' "$_list" > "$M/r_list.json"
printf '%s\n' "$_st_off" > "$M/r_off.json"
printf '%s\n' "$_login" > "$M/r_login.json"
printf '%s\n' "$_st_on" > "$M/r_on.json"
printf '%s\n' "$_log" > "$M/r_log.json"
printf '%s\n' "$_logout" > "$M/r_logout.json"
printf '%s\n' "$_clear" > "$M/r_clear.json"
printf '%s\n' "$_log_empty" > "$M/r_empty.json"

if [ -n "$PY" ]; then
    (cd "$M" && PYTHONUTF8=1 "$PY" - <<'PYEOF'
import json

def load(name):
    with open(name, 'r', encoding='utf-8') as f:
        return json.load(f)

j_list = load('r_list.json')
j_off = load('r_off.json')
j_login = load('r_login.json')
j_on = load('r_on.json')
j_log = load('r_log.json')
j_logout = load('r_logout.json')
j_clear = load('r_clear.json')
j_empty = load('r_empty.json')

assert "get_status" in j_list and "do_login" in j_list and "do_logout" in j_list, j_list
assert j_off["state"] == "offline" and j_off["code"] == 1 and j_off["cron_active"] is True and j_off["wan_iface"] == "wan_test", j_off
assert j_login["ok"] is True and j_login["code"] == 0 and "认证成功" in j_login["output"], j_login
assert j_on["state"] == "online" and j_on["code"] == 0 and j_on["user_index_short"].startswith("6533AABBCCDD"), j_on
assert "LuCI 强制重登" in j_log["log"], j_log
assert j_logout["ok"] is True and j_logout["code"] == 0 and "复核通过" in j_logout["output"], j_logout
assert j_clear["ok"] is True, j_clear
assert j_empty["log"] == "", j_empty
print("    OK: 全部 8 个 RPCD JSON 响应校验通过")
PYEOF
    )
    if [ "$?" = 0 ]; then ok; else bad "RPCD JSON 校验失败"; fi
fi

echo
echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" = 0 ]

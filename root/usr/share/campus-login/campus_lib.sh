# =============================================================================
# campus_lib.sh —— campus_login.sh 与 rpcd 用到的纯 shell 函数（busybox 兼容）
# 单独成文件便于测试；不依赖网络，也不读取任何配置。
# =============================================================================

# json_str <json> <key>：取第一个字符串字段值
json_str() {
    printf '%s\n' "$1" | sed -n 's/.*"'"$2"'"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1
}

# json_flag <json> <key>：取 true / false
json_flag() {
    printf '%s\n' "$1" | sed -n 's/.*"'"$2"'"[[:space:]]*:[[:space:]]*\([a-z]*\).*/\1/p' | head -n 1
}

# get_param <name> <url>：取 URL 查询参数（原样返回，不做百分号解码）
# 纯 shell 实现：不依赖 tr，busybox 与 GNU 工具链下行为一致
get_param() {
    _gp_q=${2#*\?}
    _gp_rest=$_gp_q
    while [ -n "$_gp_rest" ]; do
        _gp_kv=${_gp_rest%%&*}
        case "$_gp_kv" in
            "$1="*) printf '%s\n' "${_gp_kv#"$1="}"; return 0 ;;
        esac
        case "$_gp_rest" in
            *'&'*) _gp_rest=${_gp_rest#*&} ;;
            *)     return 0 ;;
        esac
    done
    return 0
}

# urlenc <str>：通用百分号编码（busybox 无 urlencode）
urlenc() {
    printf '%s' "$1" | sed -e 's/%/%25/g' -e 's/:/%3A/g' -e 's|/|%2F|g' \
        -e 's/?/%3F/g' -e 's/&/%26/g' -e 's/=/%3D/g' -e 's/ /%20/g'
}

# redirect_uri_enc <portal_url>：生成 oauthRedirect 的 redirect_uri。
# 依据抓包第 29 条那次成功请求（HTTP 200，返回带 code 的网关地址）逐字符还原：
#   ? 变成 %253F；& = : / 分别变成 %26 %3D %3A %2F。
redirect_uri_enc() {
    printf '%s' "$1" | sed -e 's/?/%3F/' \
        -e 's/%/%25/g' -e 's/:/%3A/g' -e 's|/|%2F|g' \
        -e 's/&/%26/g' -e 's/=/%3D/g' -e 's/ /%20/g'
}

# json_num <json> <key>：取数字字段（如 "code":201）
json_num() {
    printf '%s\n' "$1" | sed -n 's/.*"'"$2"'"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' | head -n 1
}

# json_escape <str>：将多行文本安全转义为 JSON 字符串内容（不含外层双引号）
json_escape() {
    printf '%s' "$1" | awk '
    BEGIN { ORS="" }
    {
        gsub(/\\/, "\\\\")
        gsub(/"/, "\\\"")
        gsub(/\r/, "")
        gsub(/\t/, "\\t")
        gsub(/[[:cntrl:]]/, "")
        if (NR > 1) printf "\\n"
        printf "%s", $0
    }'
}

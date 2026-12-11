#!/bin/sh
# =============================================================================
# build_apk.sh —— 在 Linux / WSL / Alpine 环境下使用 apk-tools v3 (apk mkpkg)
# 快速打包架构无关（noarch）的 OpenWrt/ImmortalWrt .apk 软件包。
#
# 用法：
#   fakeroot sh scripts/build_apk.sh   # 推荐（保留 root:root 文件属主）
#   sh scripts/build_apk.sh            # 无 fakeroot 时也可运行
#
# 产物：
#   dist/luci-app-campus-login-<VERSION>-r<RELEASE>.apk
# =============================================================================
set -eu

PKG_DIR=$(cd "$(dirname "$0")/.." && pwd)
PKG_NAME="luci-app-campus-login"
PKG_VERSION="${PKG_VERSION:-1.1.0}"
PKG_RELEASE="${PKG_RELEASE:-1}"
DIST_DIR="$PKG_DIR/dist"
OUT_APK="$DIST_DIR/${PKG_NAME}-${PKG_VERSION}-r${PKG_RELEASE}.apk"

if ! command -v apk >/dev/null 2>&1; then
    echo "ERROR: 未找到 apk 命令，需要支持 'apk mkpkg' 的 apk-tools v3。" >&2
    exit 1
fi

if ! apk --help 2>&1 | grep -q 'mkpkg'; then
    echo "ERROR: 当前 apk ($(apk --version 2>&1 | head -n 1)) 不支持 'apk mkpkg'，需要 apk-tools v3（例如 Alpine 3.23+ / Edge 或 OpenWrt 25.12+ SDK）。" >&2
    echo "提示：在装有 Docker 的 Linux 机器上可直接运行：" >&2
    echo "  docker run --rm -v \"\$PWD:/src\" -w /src alpine:edge sh -c 'apk add --no-cache fakeroot && fakeroot sh scripts/build_apk.sh'" >&2
    exit 1
fi

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
STAGE="$WORK/stage"
mkdir -p "$STAGE/www" "$DIST_DIR"

# 1. 组装文件树（与 OpenWrt luci.mk 完全一致：root/ -> /，htdocs/ -> /www/）
cp -r "$PKG_DIR/root/." "$STAGE/"
cp -r "$PKG_DIR/htdocs/." "$STAGE/www/"

# 2. 保护用户配置文件（对应 OpenWrt conffiles -> protected_paths.d）
mkdir -p "$STAGE/etc/apk/protected_paths.d"
printf '+etc/config/campus_login\n' > "$STAGE/etc/apk/protected_paths.d/${PKG_NAME}.list"

# 3. 归一化权限（确保可执行位与配置文件 600 权限正确）
chmod 0755 \
    "$STAGE/etc/init.d/campus_login" \
    "$STAGE/etc/hotplug.d/iface/95-campus-login" \
    "$STAGE/etc/uci-defaults/99-luci-app-campus-login" \
    "$STAGE/usr/bin/campus-login" \
    "$STAGE/usr/libexec/rpcd/luci.campus_login" \
    "$STAGE/usr/share/campus-login/campus_login.sh" \
    "$STAGE/usr/share/campus-login/campus_login_cron.sh"

chmod 0644 \
    "$STAGE/usr/share/campus-login/campus_lib.sh" \
    "$STAGE/usr/share/luci/menu.d/luci-app-campus-login.json" \
    "$STAGE/usr/share/rpcd/acl.d/luci-app-campus-login.json" \
    "$STAGE/etc/apk/protected_paths.d/${PKG_NAME}.list" \
    "$STAGE/www/luci-static/resources/view/campus_login/overview.js" \
    "$STAGE/www/luci-static/resources/view/campus_login/log.js"

chmod 0600 "$STAGE/etc/config/campus_login"

# 4. 生成 APK v3 生命周期脚本
cat > "$WORK/post-install" <<'EOF'
#!/bin/sh
if [ -x /etc/uci-defaults/99-luci-app-campus-login ]; then
    /etc/uci-defaults/99-luci-app-campus-login && rm -f /etc/uci-defaults/99-luci-app-campus-login
fi
exit 0
EOF

cat > "$WORK/post-upgrade" <<'EOF'
#!/bin/sh
if [ -x /etc/uci-defaults/99-luci-app-campus-login ]; then
    /etc/uci-defaults/99-luci-app-campus-login && rm -f /etc/uci-defaults/99-luci-app-campus-login
fi
exit 0
EOF

cat > "$WORK/pre-deinstall" <<'EOF'
#!/bin/sh
if [ -x /etc/init.d/campus_login ]; then
    /etc/init.d/campus_login stop >/dev/null 2>&1 || true
    /etc/init.d/campus_login disable >/dev/null 2>&1 || true
fi
rm -f /tmp/luci-indexcache* 2>/dev/null || true
rm -rf /tmp/luci-modulecache/ 2>/dev/null || true
[ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd reload >/dev/null 2>&1 || true
exit 0
EOF
chmod 0755 "$WORK/post-install" "$WORK/post-upgrade" "$WORK/pre-deinstall"

# 5. 使用 apk mkpkg 生成 APK v3 软件包
apk mkpkg \
    --info "name:${PKG_NAME}" \
    --info "version:${PKG_VERSION}-r${PKG_RELEASE}" \
    --info "description:Campus Broadband Auto Login (eportal + SSO) for OpenWrt/ImmortalWrt" \
    --info "arch:noarch" \
    --info "license:MIT" \
    --info "depends:luci-base rpcd curl ca-bundle" \
    --script "post-install:$WORK/post-install" \
    --script "post-upgrade:$WORK/post-upgrade" \
    --script "pre-deinstall:$WORK/pre-deinstall" \
    --files "$STAGE" \
    --output "$OUT_APK"

echo "OK: 已生成 $OUT_APK ($(wc -c < "$OUT_APK" | tr -d ' ') 字节)"

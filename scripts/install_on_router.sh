#!/bin/sh
# =============================================================================
# install_on_router.sh —— 在路由器上直接安装 / 卸载 luci-app-campus-login 文件树
# 适用于尚未下载 .apk 包前即时体验 LuCI「服务 -> 校园宽带认证」界面。
#
# 用法（在路由器上解压包目录后执行）：
#   sh scripts/install_on_router.sh             安装（保留已有 /etc/config/campus_login）
#   sh scripts/install_on_router.sh --uninstall 卸载（保留 /etc/config/campus_login）
#   sh scripts/install_on_router.sh --uninstall --purge  卸载并删除配置文件
# =============================================================================
set -eu

PKG_DIR=$(cd "$(dirname "$0")/.." && pwd)
UNINSTALL=0
PURGE=0
for arg in "$@"; do
    case "$arg" in
        --uninstall) UNINSTALL=1 ;;
        --purge)     PURGE=1 ;;
    esac
done

if [ "$UNINSTALL" = 1 ]; then
    echo "正在卸载 luci-app-campus-login ..."
    if [ -x /etc/init.d/campus_login ]; then
        /etc/init.d/campus_login stop >/dev/null 2>&1 || true
        /etc/init.d/campus_login disable >/dev/null 2>&1 || true
    fi
    rm -rf /usr/share/campus-login /www/luci-static/resources/view/campus_login
    rm -f /usr/bin/campus-login \
          /usr/libexec/rpcd/luci.campus_login \
          /usr/share/luci/menu.d/luci-app-campus-login.json \
          /usr/share/rpcd/acl.d/luci-app-campus-login.json \
          /etc/init.d/campus_login \
          /etc/hotplug.d/iface/95-campus-login \
          /etc/uci-defaults/99-luci-app-campus-login
    if [ "$PURGE" = 1 ]; then
        rm -f /etc/config/campus_login
    fi
    rm -f /tmp/luci-indexcache* 2>/dev/null || true
    rm -rf /tmp/luci-modulecache/ 2>/dev/null || true
    [ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd reload >/dev/null 2>&1 || true
    echo "卸载完成。"
    exit 0
fi

echo "正在安装 luci-app-campus-login ..."
mkdir -p \
    /etc/config \
    /etc/init.d \
    /etc/hotplug.d/iface \
    /etc/uci-defaults \
    /usr/bin \
    /usr/libexec/rpcd \
    /usr/share/campus-login \
    /usr/share/luci/menu.d \
    /usr/share/rpcd/acl.d \
    /www/luci-static/resources/view/campus_login

# 保留已有 UCI 配置，不覆盖用户凭据
if [ ! -f /etc/config/campus_login ]; then
    cp "$PKG_DIR/root/etc/config/campus_login" /etc/config/campus_login
fi
chmod 0600 /etc/config/campus_login

cp "$PKG_DIR/root/etc/init.d/campus_login" /etc/init.d/campus_login
cp "$PKG_DIR/root/etc/hotplug.d/iface/95-campus-login" /etc/hotplug.d/iface/95-campus-login
cp "$PKG_DIR/root/etc/uci-defaults/99-luci-app-campus-login" /etc/uci-defaults/99-luci-app-campus-login
cp "$PKG_DIR/root/usr/bin/campus-login" /usr/bin/campus-login
cp "$PKG_DIR/root/usr/libexec/rpcd/luci.campus_login" /usr/libexec/rpcd/luci.campus_login
cp "$PKG_DIR/root/usr/share/campus-login/campus_lib.sh" /usr/share/campus-login/campus_lib.sh
cp "$PKG_DIR/root/usr/share/campus-login/campus_login.sh" /usr/share/campus-login/campus_login.sh
cp "$PKG_DIR/root/usr/share/campus-login/campus_login_cron.sh" /usr/share/campus-login/campus_login_cron.sh
cp "$PKG_DIR/root/usr/share/luci/menu.d/luci-app-campus-login.json" /usr/share/luci/menu.d/luci-app-campus-login.json
cp "$PKG_DIR/root/usr/share/rpcd/acl.d/luci-app-campus-login.json" /usr/share/rpcd/acl.d/luci-app-campus-login.json
cp "$PKG_DIR/htdocs/luci-static/resources/view/campus_login/overview.js" /www/luci-static/resources/view/campus_login/overview.js
cp "$PKG_DIR/htdocs/luci-static/resources/view/campus_login/log.js" /www/luci-static/resources/view/campus_login/log.js

chmod 0755 \
    /etc/init.d/campus_login \
    /etc/hotplug.d/iface/95-campus-login \
    /etc/uci-defaults/99-luci-app-campus-login \
    /usr/bin/campus-login \
    /usr/libexec/rpcd/luci.campus_login \
    /usr/share/campus-login/campus_login.sh \
    /usr/share/campus-login/campus_login_cron.sh

# 运行一次 uci-defaults（迁移旧配置、刷新 LuCI 缓存、重载 rpcd、同步 cron）
/etc/uci-defaults/99-luci-app-campus-login && rm -f /etc/uci-defaults/99-luci-app-campus-login

echo "安装完成！请刷新路由器管理页，在「服务 -> 校园宽带认证」中查看。"

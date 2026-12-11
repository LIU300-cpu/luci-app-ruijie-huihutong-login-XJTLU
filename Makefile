# Copyright (C) 2026 campus-login contributors
# SPDX-License-Identifier: MIT

include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-campus-login
PKG_VERSION:=1.1.0
PKG_RELEASE:=1
PKG_LICENSE:=MIT

LUCI_TITLE:=Campus Broadband Auto Login (eportal + SSO)
LUCI_DESCRIPTION:=OpenWrt/ImmortalWrt LuCI app and service for campus broadband eportal + SSO auto login and logout.
LUCI_DEPENDS:=+luci-base +rpcd +curl +ca-bundle
LUCI_PKGARCH:=all

define Package/$(PKG_NAME)/conffiles
/etc/config/campus_login
endef

define Package/$(PKG_NAME)/prerm
#!/bin/sh
if [ -z "$${IPKG_INSTROOT}" ]; then
	[ -x /etc/init.d/campus_login ] && {
		/etc/init.d/campus_login stop >/dev/null 2>&1 || true
		/etc/init.d/campus_login disable >/dev/null 2>&1 || true
	}
	rm -f /tmp/luci-indexcache* 2>/dev/null || true
	rm -rf /tmp/luci-modulecache/ 2>/dev/null || true
fi
exit 0
endef

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature

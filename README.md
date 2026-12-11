# `luci-app-campus-login` —— OpenWrt / ImmortalWrt 校园宽带认证软件包

基于 `content/campus-login` 升级封装的 OpenWrt / ImmortalWrt 24.10 / 25.12+（`apk` 包管理器）**单包合一**应用。

- **架构无关（`noarch`）**：核心为纯 POSIX `sh`（依赖 `curl` + `ca-bundle`），前端为现代 OpenWrt 原生 **Client-Side JavaScript LuCI 视图**，无需旧版 Lua，可在 `x86_64`、`aarch64`、`mipsel` 等任意架构路由器通用安装。
- **图形化操作（「服务 → 校园宽带认证」）**：
  - **状态与配置**：实时在线状态徽标、最近认证时间、受控 WAN 接口、定时任务状态；一键 **立即登录 / 强制重登（已在线时自动先重置 WAN 再认证）/ 退出登录（重置 WAN 下线）/ 刷新状态**；UCI 表单配置账号、运营商、Cron 定时策略、可选的「定时先下线再重登（把网关 24 小时断网窗口固定在凌晨）」与「开机 / WAN 上线自动检测登录」（均默认关闭）及高级参数。
  - **运行日志**：网页内实时查看最近日志、手动刷新与一键清空。
- **平滑迁移**：安装时自动检测旧版 `/root/campus-login/campus_login.conf`，自动导入账号到 `/etc/config/campus_login`（权限 `600`）并清理旧的重复 crontab 条目。

---

## 一、获取与构建 `.apk` 软件包

### 方式 1：GitHub Actions 自动构建（推荐，无需本地 Linux）

本目录已内置 [.github/workflows/build-apk.yml](.github/workflows/build-apk.yml)，可直接把 `content/luci-app-campus-login` 作为独立 Git 仓库推送到 GitHub：
1. 推送至 GitHub 的 `main` / `master` 分支，或在 Actions → **Build OpenWrt/ImmortalWrt APK (luci-app-campus-login)** 手动运行；
2. 约 15 秒后在 Artifacts 中下载 `luci-app-campus-login-1.2.0-r1.apk`（`noarch` 全架构通用）；
3. 如需同时验证官方 ImmortalWrt SDK 编译，可在手动触发时勾选 `build_with_sdk`。

### 方式 2：在任意 Linux / WSL / Docker 下秒级打包

```sh
cd content/luci-app-campus-login

# 若本机已有 apk-tools v3（如 Alpine Edge）：
fakeroot sh scripts/build_apk.sh

# 或通过 Docker 一键打包（无需安装 SDK）：
docker run --rm -v "$PWD:/src" -w /src alpine:edge \
    sh -c 'apk add --no-cache fakeroot && fakeroot sh scripts/build_apk.sh'
```

产物位于 `dist/luci-app-campus-login-1.2.0-r1.apk`。

### 方式 3：使用 OpenWrt / ImmortalWrt 官方 SDK 编译

将本目录复制到 SDK 的 `package/luci-app-campus-login`：

```sh
./scripts/feeds update luci
./scripts/feeds install luci-base
make defconfig
make package/luci-app-campus-login/compile V=s
```

---

## 二、在路由器上安装 `.apk`

1. 从 Windows 上传 `.apk` 到路由器（注意加 `-O`）：
   ```powershell
   scp -O content\luci-app-campus-login\dist\luci-app-campus-login-1.2.0-r1.apk root@192.168.1.1:/tmp/
   ```
2. 在路由器 SSH 中安装或升级（自编译包需加 `--allow-untrusted`）：
   ```sh
   apk add --allow-untrusted /tmp/luci-app-campus-login-1.2.0-r1.apk
   ```
3. 刷新路由器管理页面，在顶部 **服务 → 校园宽带认证** 即可使用图形界面；SSH 中也可直接运行：
   ```sh
   campus-login --status
   campus-login --force
   campus-login --logout
   ```
4. 卸载：
   ```sh
   apk del luci-app-campus-login
   ```

---

## 三、无需等待编译：Windows SSH 直装体验图形界面

在尚未通过 GitHub Actions 或 Linux 生成 `.apk` 前，可直接从 Windows PowerShell 将文件树推送到路由器立即体验 LuCI 界面：

```powershell
cd D:\liuchenyu\Documents\net\content
tar -cf - luci-app-campus-login | ssh root@192.168.1.1 "mkdir -p /tmp/pkg && tar -xf - -C /tmp/pkg && sh /tmp/pkg/luci-app-campus-login/scripts/install_on_router.sh && rm -rf /tmp/pkg"
```

如需卸载直装版本（保留配置文件）：
```powershell
cd D:\liuchenyu\Documents\net\content
tar -cf - luci-app-campus-login/scripts/install_on_router.sh | ssh root@192.168.1.1 "mkdir -p /tmp/pkg && tar -xf - -C /tmp/pkg && sh /tmp/pkg/luci-app-campus-login/scripts/install_on_router.sh --uninstall && rm -rf /tmp/pkg"
```

---

## 四、本地离线回归测试

```sh
cd content/luci-app-campus-login
sh .test/run_all.sh
```

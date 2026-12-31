# 发布 iOS 版本

iOS 端位于声册仓库的 `ios/` 目录：

- 仓库：<https://github.com/Ay-cc-coder/shengce>
- Release 页面：<https://github.com/Ay-cc-coder/shengce/releases>

服务器端与 iOS 端的发布相互独立：服务器镜像由 `.github/workflows/docker.yml` 构建，iOS 安装包由 `.github/workflows/ios-release.yml` 发布。

> 1.0.13 及更早版本是 RootHide `.deb`；1.0.14 起改为独立 TrollStore `.ipa`，不再包含 root 守护进程。

## 1. 准备版本

1. 修改 `ios/control` 与 `ios/Resources/Info.plist` 里的版本号（`Version` / `CFBundleShortVersionString` / `CFBundleVersion`）。
2. 构建安装包（在 `ios/` 目录）：

   ```bash
   cd ios
   make clean
   make -j1 FINALPACKAGE=1
   make package FINALPACKAGE=1
   ```

3. 记录产物与 SHA-256：

   ```bash
   shasum -a 256 packages/*.ipa
   ```

4. 更新 `ios/README.md` 的下载文件名、SHA-256 和实机验证记录，并更新 `ios/CHANGELOG.md`。

构建需要 Theos 与 iPhoneOS SDK；`Makefile` 已设置 `PACKAGE_FORMAT := ipa`，产物为 `ios/packages/com.liseng.audiowatch_<version>.ipa`。在 Linux 上构建时，需要为 Theos 安装 iOS 工具链和 SDK。

## 2. 提交并推送

在仓库根目录执行：

```bash
git add ios/
git commit -m "release: 录音监控 1.0.18 (IPA)"
git push origin main
```

提交前检查：

```bash
git diff --cached --stat
git diff --cached | grep -iE 'password|secret|token' || true
```

不要把真实的 WebDAV 密码、账号、设备 IP 或私人录音提交进仓库。不要把 `.theos/`、`.modulecache/`、临时解包目录或本机工具链提交进仓库。

## 3. 打标签并发布

```bash
git tag ios-v1.0.18
git push origin ios-v1.0.18
```

推送 `ios-v*` 标签后，[`.github/workflows/ios-release.yml`](../../.github/workflows/ios-release.yml) 会自动创建 Release，并把 `ios/packages/*.ipa` 作为附件。

然后到 **Actions → iOS Release** 查看运行结果；成功后到 **Releases** 下载 `.ipa`。

如果不想用 Actions，也可以在 GitHub 页面：

**Releases → Draft a new release → 选择/创建 tag `ios-v1.0.18` → 上传 `ios/packages/com.liseng.audiowatch.standalone_1.0.18.ipa` → Publish release**。

> 服务器镜像使用 `v*` 标签，iOS 使用 `ios-v*` 标签，两者不会互相触发。

## 4. 安全检查

```bash
# 确认没有构建缓存被提交
git ls-files ios/ | grep -E '\.theos/|\.modulecache/|\.ipa-inspect/' || true

# 检查 IPA 内文件
unzip -l ios/packages/*.ipa

# 解包检查 Info.plist 和架构
rm -rf /tmp/shengce-ipa && mkdir -p /tmp/shengce-ipa
unzip -q ios/packages/*.ipa -d /tmp/shengce-ipa
file /tmp/shengce-ipa/Payload/AudioWatch.app/AudioWatch
# 签名包才有 entitlements；未签名包没有这一步输出：
# ldid -e /tmp/shengce-ipa/Payload/AudioWatch.app/AudioWatch
```

确认 `AudioWatch.app/Info.plist` 含有 `UIBackgroundModes = audio`、`MinimumOSVersion = 15.0`、`CFBundleSupportedPlatforms = iPhoneOS`；确认 executable 是 `arm64`。CI 同时产出带 entitlements 的签名包和未签名包；签名包应确认 entitlements 中保留 `platform-application`、`no-sandbox`、网络客户端/服务端权限。未签名包不含这些权限，无法读取 `/var/mobile`，需要在安装前自行签名并保留同样的 entitlements。

截图中的 `trycloudflare.com` / `awtest` 是测试环境，不是真实账号；如果不想公开测试截图，可以删除 `ios/docs/screenshots/` 下的对应文件或替换成自己的截图。

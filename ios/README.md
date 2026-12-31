# 录音监控（TrollStore IPA）

> **本目录是 [声册 / Shengce](../README.md) 仓库的 iPhone 客户端**，服务器端在仓库根目录。

> **作者与开发方式**：项目所有者 **liseng** 负责需求、产品方向、设计审阅和实机验证；本项目代码由 **AI coding agent** 编写。详见 [AUTHORS.md](AUTHORS.md)。

一个独立的 TrollStore IPA：选择文件夹，先验证 HTTPS WebDAV，再把已有和新文件按**原文件名**上传；断网时保留队列，网络恢复后自动继续。上传、WebDAV 和资料库代理全部在 App 进程内完成，不再依赖越狱 root 守护进程。

![录音监控](docs/screenshots/02-monitoring.png)

> 截图使用临时测试 WebDAV 与测试文件，仅用于展示；示例地址已失效，安装后不会预置任何服务器、账号或监控路径。

> 下方截图来自较早的扁平界面。从 1.0.21 起 App 改为暖白背景、白色圆角卡片和底部五个标签（工作台 / 录音 / 待办 / 动态 / 设置），新的真机截图待补充。

## 安装

GitHub 仓库：<https://github.com/Ay-cc-coder/shengce>  
Release 页面：<https://github.com/Ay-cc-coder/shengce/releases>

### 安装包

推荐安装带 TrollStore entitlements 的签名包（需要读取系统录音目录）：

[com.liseng.audiowatch.standalone_1.0.26.ipa](packages/com.liseng.audiowatch.standalone_1.0.26.ipa)

SHA-256：`2c20aa5f7ccd351a505352372529669bbc9aea67c4601f05911755a9872ddc9b`

需要 **iOS 15+** 和 **TrollStore**。

在 TrollStore 里打开或分享这个 `.ipa` 安装。App 需要读取 `/var/mobile` 下的通话录音、语音备忘录等目录，因此必须保留 [`entitlements.plist`](entitlements.plist) 中的 `no-sandbox` 等权限；普通个人证书或 AltStore / SideStore 重签不会保留这些权限，文件夹会无法访问。

如果只安装未签名包，iOS 会以沙盒方式运行，打开 `/var/mobile` 文件夹时会提示“没有查看权限”。需要使用未签名包自行签名时，请同时保留上述 entitlements：

[com.liseng.audiowatch.standalone_1.0.26-unsigned.ipa](packages/com.liseng.audiowatch.standalone_1.0.26-unsigned.ipa)

SHA-256：`b920a1bb2b64627d4a552f4c1379235507ebc9faa05be175590ede93559bb3b2`

> 1.0.22 及更早的未签名包无法读取 `/var/mobile`。如果已经安装了 1.0.22，请改用上面的 1.0.26 签名包。

从 1.0.17 起 IPA 的 Bundle ID 是 `com.liseng.audiowatch.standalone`，用于避开旧 deb 及早期 IPA 在 LaunchServices 中遗留的 `com.liseng.audiowatch` 注册记录。App 内的共享配置目录仍然是 `/var/mobile/Library/Preferences/com.liseng.audiowatch/`，已有的 WebDAV 地址、文件夹、密码和上传队列会继续使用；App 本机保存的资料库管理员密码可能需要重新输入一次。1.0.22 恢复了独立的声册资料库地址，升级后如果「录音」或「待办」提示未填写地址，请在设置里补上。

### 从旧版 deb 升级

1. 如果设备上装过 1.0.13 及更早的 `.deb`，请先用 **Sileo / Zebra / Filza 卸载旧版「录音监控」deb**。
2. 重启 SpringBoard 或重新登录，确保 `com.liseng.audiowatch.daemon` 的 root 守护进程已经停止。
3. 用 TrollStore 安装上面的 `.ipa`，打开 App。
4. 原来的服务器、账号、文件夹、队列保存在 `/var/mobile/Library/Preferences/com.liseng.audiowatch/`，新的 App 会继续使用它们；如果旧版 App 的数据被卸载清除，重新输入 WebDAV 密码并测试一次即可。

如果旧版 root 守护进程还在运行，App 会继续连接它，并在首页显示提示和横幅。此时请先卸载旧 deb，再重新打开 App，让 App 内的后台服务接管端口。

## 后台运行（重要）

- 开始监控后，App 会用一段静音的音频会话保持在后台运行；App 退到后台、锁屏时仍继续监听和上传。
- **强制结束 App（从多任务界面划掉）会停止监听。** 重新打开 App 后会自动读取已保存的配置并继续。
- 来电、其他音频打断等 iOS 中断可能暂停静音会话；重新打开 App 即可恢复。
- 因为不再安装 root 守护进程，无法保证 App 被系统回收或强制结束后仍 24 小时不间断上传。需要严格的后台常驻时，请保留旧版越狱守护进程作为过渡，或等待后续版本验证结果。

## 第一次使用

1. 打开 App。
2. 填写 **HTTPS** WebDAV 目录，例如 `https://dav.example.com/recordings/`。
3. 填写账号和密码，点“测试连接”。
4. 测试会依次检查：HTTPS 地址可达、账号有效、可写入（PUT 一个探针文件后 DELETE）。三项通过才会解锁开始按钮。
5. 选择监控文件夹（支持快捷位置、上一级、手动输入路径）。文件夹浏览器会同时列出子文件夹和**所有格式**的文件；点文件可查看格式、大小和路径。
6. 点“开始监控”。**只有测试通过并点击开始后，已有文件才会开始上传。**
7. 如果要使用「录音」或「待办」标签，在设置页的「声册资料库」里单独填写资料库地址，例如 `https://record.example.com/` 或 `http://NAS-IP:3000/`；它和上面的 WebDAV 地址可以不同。首次进入标签时输入该资料库的管理员密码。

> 在文件夹浏览器里选中文件夹本身即可；列表里的文件不需要逐个选择，上传监听的是整个文件夹。

App 会保留你填写的 WebDAV 地址、账号、文件夹、密码和资料库地址；测试遗留的临时地址会被迁移清理。旧文件夹不存在时，选择器会回到 `/var/mobile/Media`。

开始后：

- 文件夹里已有的文件会先上传；
- 之后只有新文件出现时才唤醒后台服务；
- 文件名与子目录结构保持不变；
- 默认保留本地文件；可在 App 中开启“上传成功后删除本地文件”；服务器同名文件会被覆盖；
- App 退到后台或锁屏时会继续；强制结束 App 会停止，要手动停止监听请回到 App，在“工作台”或“设置”里点“停止监控”。

## 网络与本地网络权限

`SCNetworkReachability` 负责等待网络，离线时不反复轮询；网络恢复后自动继续。账号/权限/空间等永久错误会显示“需要检查”，修正后重新测试并开始即可重试。

- WebDAV 上传只接受受信任的 HTTPS，不使用自签名证书绕过。
- 资料库地址可以是局域网 HTTP 地址（例如 `http://NAS-IP:3000/`）。首次访问时 iOS 会弹出“本地网络”权限提示，请选择允许；也可以之后在系统设置里打开本机 App 的本地网络权限。
- 如果资料库使用公网 HTTPS 域名，则不依赖本地网络权限。

## 队列与本地文件

- 在“动态”里点按一行，或点右侧信息按钮/左滑，可以**重试**或**移出上传队列**。
- 重试会重新检查原路径，并按文件名在监控文件夹中寻找同名文件；仍找不到时可以移出队列。
- 移出队列只清理上传任务，不会删除本地文件。
- 已上传的记录可以手动“删除本地文件”，服务器副本保留；较早的历史记录也可以删除。
- “设置”里的“上传成功后删除本地文件”默认关闭；停止监控后可开启。开启后只有服务器确认写入成功才会删除本地文件，适合在服务器归档后释放手机空间。

## 工作台与资料库（App 内原生）

底部标签依次是“工作台 / 录音 / 待办 / 动态 / 设置”：

- 工作台：待上传、已上传、失败、最近上传四项摘要；监控状态卡片；最近 3 条上传动态。未开始监控时显示“开始自动上传”引导卡，可直接跳到设置。
- 设置：WebDAV 连接、账号密码、测试连接、声册资料库地址、监控文件夹、开始/停止监控、上传后删除本地文件和关于。
- 录音列表：标题、联系人、时间、时长、待办数量。
- 录音详情：摘要、要点、逐句对话转写、相关待办；可在转写里选中一句话后点“添加待办”，确认后才会保存，系统不会自动生成待办。
- 播放：音频由 App 内的后台服务下载后在本机播放；点击后详情页下方展开进度条，可拖动跳转到任意位置。
- 待办列表：未完成/已完成，左滑可切换完成状态。待办由用户从录音对话里手动添加。
- 首次进入“录音”或“待办”时需要输入**声册管理员密码**，保存在本机；之后打开或在标签之间切换会自动登录。

资料库地址在设置页的「声册资料库」卡片里单独填写，和 WebDAV 上传地址可以不同（服务器、端口和路径都可以不同）。「录音」和「待办」标签只读取这个资料库地址；WebDAV 地址只用于上传。资料库地址会独立保存在本机，编辑、失去焦点、切换标签和 App 切到后台时都会写入，不会变回 WebDAV 地址。

登录密码框可点标题右侧的“粘贴”按钮从剪贴板填入，也支持系统长按粘贴菜单；iOS 16 及以上使用系统粘贴控件，由系统把文本直接交给密码框，不再依赖输入框自身的粘贴能力和剪贴板授权弹窗。

## 文件规则

- 递归包含子目录；子目录在服务器上按需 `MKCOL`。
- 跳过隐藏文件、`._*`、`.tmp`、`.part`、`.crdownload` 等临时文件。
- 不改名、不转码；默认不删除本地文件，只有主动开启“上传成功后删除本地文件”或手动删除时才清理。
- 只接受 HTTPS；账号密码只保存在本机，不写入日志。密码首次输入后会保存，下次打开自动使用，无需重复输入。
- 所有文件（不仅是音频）都会按上述规则上传；可用文件夹范围来控制。

## 与旧版守护进程共存

- 如果设备里仍安装着 `com.liseng.audiowatch` 的旧版 deb，root 守护进程会继续占用本地 API 端口，App 内的服务会保持空闲并继续使用旧守护进程。App 首页会明确提示，卸载旧 deb 后重新打开 App 即可切换到 App 内服务。
- 如果设备里仍安装着 `com.iseng.webdavmp3sync`，它的守护进程也会处理录音文件夹，可能造成重复上传或文件被旧插件删除。建议先卸载旧插件，或至少停用其守护进程。
- 新 App 使用相同的配置目录和队列格式，便于从旧版平滑迁移；旧 deb 卸载后，App 会在下次启动时接管。

## 发布到 GitHub

iOS 端位于声册仓库的 `ios/` 目录：

- 仓库：<https://github.com/Ay-cc-coder/shengce>
- Release：<https://github.com/Ay-cc-coder/shengce/releases>

后续发版（在仓库根目录执行）：

```bash
git add ios/
git commit -m "release: 录音监控 1.0.26 (IPA)"
git push origin main
git tag ios-v1.0.26
git push origin ios-v1.0.26
```

推送 `ios-v*` 标签后，根目录的 [`.github/workflows/ios-release.yml`](../.github/workflows/ios-release.yml) 会自动创建 Release 并附上 `ios/packages/*.ipa`。更完整的说明见 [docs/PUBLISH.md](docs/PUBLISH.md)。

## 构建

```bash
cd ios
make clean
make -j1 FINALPACKAGE=1
make package FINALPACKAGE=1
```

- 需要 Theos 与 iPhoneOS SDK；不再需要 RootHide Theos 或越狱环境。`THEOS` 默认 `~/theos`，可用 `make THEOS=/path/to/theos` 覆盖。
- App 图标已使用标准 asset catalog：源目录是 [`AppIcon.xcassets`](AppIcon.xcassets)，编译产物是 `Resources/Assets.car`。修改图标后，在 macOS 上运行 `tools/compile_assets.sh` 重新生成 `Assets.car`；普通构建会直接使用已提交的 `Assets.car`。
- 刻意使用 `-j1`：Theos 的递归 make 在并行模式下可能死锁。
- 架构为 `arm64`；`PACKAGE_FORMAT := ipa` 写在 Makefile 中，`make package` 产物是 `ios/packages/com.liseng.audiowatch_<version>.ipa`。
- 本地 Theos 构建会按 `entitlements.plist` 做伪签名（`AudioWatch_CODESIGN_FLAGS`），安装前不要用普通证书重签；GitHub Actions 同时生成带 entitlements 的签名包和 `-unsigned.ipa`，未签名包在安装前需要自行签名并保留这些权限。
- 设计说明见 [DESIGN.md](DESIGN.md)，产品说明见 [PRODUCT.md](PRODUCT.md)，技术细节见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。
- 图标源文件在 `artwork/音频.svg`；重新生成 PNG 需要 Node.js 与 `sharp`：

```bash
npm install sharp
NODE_PATH=./node_modules node tools/make_icons.js
```

## 界面

| | |
| --- | --- |
| ![静默监控](docs/screenshots/02-monitoring.png) | ![深色模式](docs/screenshots/03-dark.png) |
| ![等待网络](docs/screenshots/04-waiting-network.png) | ![最近动态](docs/screenshots/05-activity.png) |
| ![选择文件夹](docs/screenshots/06-folder-browser.png) | ![图标](docs/screenshots/07-icon.png) |

## 许可证

MIT，见 [LICENSE](LICENSE)。如果你希望使用 GPL 或其他许可证，请在首次发布前替换。

## 故障排查

| 现象 | 处理 |
| --- | --- |
| 首页提示“后台服务未连接” | 重新打开 App；确认没有旧 deb 的守护进程异常占用端口 |
| 首页提示“旧版 root 守护进程运行中” | 在 Sileo / Zebra 里卸载旧版「录音监控」deb，再重新打开 App |
| TrollStore 安装报 181 / Failed to add app to icon cache | 先确认旧版「录音监控」deb 已完全卸载并重启 SpringBoard；使用 1.0.16 或更新版本。若仍失败，请提供 lsd 系统日志 |
| 后台运行一段时间后停止 | 确认没有从多任务界面强制结束 App；iOS 可能回收后台进程，重新打开后自动恢复 |
| 资料库连接失败但 WebDAV 可用 | 在系统设置中允许本 App 使用本地网络；确认「设置 → 声册资料库」里填写的是声册首页地址而不是 `/dav/` 路径，并且和 WebDAV 地址分开填写 |
| 选择文件夹提示没有查看“Media”的权限 | 当前安装的是未签名 IPA：iOS 沙盒无法读取 `/var/mobile`。改用带 entitlements 的签名包，自行签名时保留 [`entitlements.plist`](entitlements.plist) |
| 资料库登录页“粘贴”不生效 | 升级到 1.0.26，并确认系统设置 → 录音监控 → 从其他 App 粘贴 为“允许”。如果系统提示无法读取剪贴板，请确认复制的是普通文本；可先从备忘录复制一段文字测试 |
| 测试提示“HTTPS 证书验证失败” | 使用受信任证书；不支持自签名证书绕过 |
| 测试提示“账号没有写入权限” | 检查 WebDAV 目录权限、反向代理规则 |
| 一直等待网络 | 检查 iOS 网络、WebDAV 主机与反向代理；查看系统日志中的 AudioWatch |
| 旧插件冲突 | 卸载 `com.iseng.webdavmp3sync` 或停用其 daemon |
| 想清空队列/配置 | 停止监控后删除 `/var/mobile/Library/Preferences/com.liseng.audiowatch/`，重新打开 App |

## 验证记录

以下记录来自 1.0.13 及更早的 root 守护进程 deb 版本：

- 安装后桌面注册与启动：通过。
- 已有文件初始上传：通过（4 个）。
- 新文件静默上传：通过。
- 中文、括号、emoji 文件名原样保留：通过。
- 子目录与空格文件名：通过。
- 断网（不可达主机）显示“等待网络”：通过。
- 恢复网络/配置后自动上传：通过。
- 关闭 App 后守护进程继续：通过。
- 浅色、深色、文件夹浏览器、上传动态：截图见 `docs/screenshots/`；1.0.21 起的底部标签与卡片界面待真机截图后更新。

1.0.14 IPA 首次安装时在 TrollStore 报 181（Failed to add app to icon cache）。1.0.15 移除了没有 `Assets.car` 却声明的 `CFBundleIconName`；1.0.16 补全了主图标列表，并移除了 `no-container` 权限，改用标准 App 容器注册；1.0.17 换用新的 Bundle ID `com.liseng.audiowatch.standalone`；1.0.18 补上了真正的 `Assets.car`（由 `AppIcon.xcassets` 编译）。上传、后台保活和资料库逻辑不变。1.0.18 的编译、打包、arm64 架构、Info.plist、Assets.car、entitlements 已在构建环境检查；**真机上的 TrollStore 安装、后台保活、联网与文件夹权限仍待实机验证**。

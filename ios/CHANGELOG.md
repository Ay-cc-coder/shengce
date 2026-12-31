# Changelog

## 1.0.20

- 资料库不再单独填写地址：自动复用首页的 WebDAV 服务器地址，并去掉末尾的 `/dav` 路径。
- 密码输入框增加“粘贴”按钮，同时允许系统粘贴菜单把剪贴板内容填入密码框。
- 移除旧版“资料库地址（可选）”字段及其本地覆盖配置。

## 1.0.19

- IPA 构建迁移到 XcodeGen + Xcode，继续用 codesign 写入 TrollStore 运行所需的 entitlements。
- 功能与 1.0.18 相同。

## 1.0.18

- 按标准 Xcode IPA 结构补充 App 图标资源目录 `AppIcon.xcassets`，编译生成 `Resources/Assets.car`，并在 Info.plist 中使用 `CFBundleIconName=AppIcon`；保留散装 PNG 作为后备。
- 继续使用 Bundle ID `com.liseng.audiowatch.standalone`、标准容器注册和 1.0.16 的权限配置。
- 上传、后台保活和资料库逻辑不变。

## 1.0.17

- 修复 TrollStore 安装报 181（Failed to add app to icon cache）：Bundle ID 从 `com.liseng.audiowatch` 改为 `com.liseng.audiowatch.standalone`，避开旧 deb、失败安装留下的 LaunchServices 注册记录。
- 共享配置目录仍是 `/var/mobile/Library/Preferences/com.liseng.audiowatch/`，已有 WebDAV 配置和队列继续使用。
- 图标、容器化注册和后台逻辑沿用 1.0.16。

## 1.0.16

- 继续修复 TrollStore 安装报 181（Failed to add app to icon cache）：补全 `CFBundleIcons` 主图标列表，移除顶层旧图标键，补充 `UIPrerenderedIcon` 和 `CFBundleSignature`。
- 移除 App 的 `no-container` 权限，改用标准 App 容器注册；`no-sandbox`、文件绝对路径读写和网络权限保留。
- 上传、后台保活和资料库逻辑与 1.0.15 相同。

## 1.0.15

- 修复 TrollStore 安装报 181（Failed to add app to icon cache）：移除没有 `Assets.car` 却声明的 `CFBundleIconName`，改用散装 PNG 图标，并补充 iPad 图标。
- 上传、后台保活和资料库逻辑与 1.0.14 相同。

## 1.0.14

- 安装包从 RootHide `.deb` 改为独立 TrollStore `.ipa`，不再安装 root 守护进程。
- 上传、WebDAV、队列和资料库代理全部移入 App 进程内，保留原有本地 API 与配置队列格式。
- 通过静音音频会话保持 App 退到后台后的监听与上传；强制结束 App 后监听停止，重新打开自动恢复。
- 首页和横幅提示旧版 deb 守护进程；旧守护进程占用端口时不再启动第二个 watcher。
- 新增 arm64 IPA 打包、Info.plist 平台声明、后台模式与网络服务端权限。
- 更新安装说明、发布流程和故障排查。

## 1.0.13

- 播放改为详情页内展开的进度条，不再跳转新页面。
- 使用 AVAudioPlayer 和播放音频会话，修复听不到声音的问题。
- 进度条支持拖动跳转，并显示当前时间/总时长。

## 1.0.12

- 修复资料库列表在后台线程刷新 UITableView 导致的崩溃；所有资料库回调回到主线程。
- 原生资料库列表、详情、播放与待办界面稳定性修复。

## 1.0.11

- 新增 App 内原生“服务器资料库”：录音列表、录音详情、转写、摘要、待办和播放。
- 通过 root 守护进程代理声册 API 与音频；App 本身不需要外网权限。
- 声册管理员密码单独保存在本机，首次登录后自动复用。

## 1.0.10

- 新增“资料库地址（可选）”，可单独填写声册 WebUI 地址，修复 WebDAV 根返回 `is a collection` 时无法查看资料库的问题。
- 资料库地址支持 HTTP/HTTPS 局域网地址，仅用于打开 WebUI，不影响 WebDAV 上传。

## 1.0.9

- 本地删除只接受监控文件夹内的普通文件，拒绝符号链接、目录和路径越界。
- 上传后自动删除与手动删除共用同一安全检查。

## 1.0.8

- 旧的上传记录即使上传账本已清理，也可以手动删除本地文件（仍要求记录状态为已上传）。
- 修复“只能删除最近 30 天上传文件”的限制。

## 1.0.7

- “全部记录”支持重试、移出上传队列；缺失文件重试会按原路径和文件名重新定位。
- 已上传记录支持手动删除本地文件，服务器副本保留。
- 新增“上传成功后删除本地文件”开关，默认关闭；仅服务器确认成功后删除。
- 首页新增“服务器资料库”，在 App 内打开声册移动 WebUI，可试听、查看转写与待办。
- 删除设置、队列操作均通过守护进程 API 执行，不直接改动 Files 中的其他文件。

## 1.0.6

- 文件夹浏览器同时列出文件夹和所有格式的普通文件；文件行显示格式、大小，可查看路径与修改时间。
- 无子文件夹时不再显示空状态，而是展示当前目录文件。
- 文件夹选择后会提示先测试连接；测试成功后自动滚动到“开始监控”。
- 密码首次输入后保存到本机，下次打开自动带入/使用。
- 保留用户草稿服务器、账号、文件夹；自动清理测试遗留的 `trycloudflare` / `awtest` / `AudioWatchTest`。
- 从后台划掉 App 不会停止守护进程；只有“停止监控”或卸载才会停止。
- 旧文件夹被删除时，选择器回退到 `/var/mobile/Media`。

## 1.0.5

- 明确“已选文件夹但尚未测试/开始”时的状态提示。
- 选择文件夹后自动滚动到测试或开始按钮。

## 1.0.4

- 文件列表、所有格式显示、文件信息弹窗。

## 1.0.3

- 密码本地持久化与自动填入。
- Keychain 不可用时回退本机偏好设置。

## 1.0.2

- 保留用户草稿配置；只迁移测试遗留数据。
- 修复文件夹不存在时的回退。

## 1.0.1

- 修复首次全局清理导致用户配置丢失的问题。

## 1.0.0

- 首个可用版本：RootHide App + launchd daemon。
- HTTPS WebDAV 测试（PROPFIND + 写入探针）、原有文件上传、新文件监听、原文件名保留、断网队列、自动重试。

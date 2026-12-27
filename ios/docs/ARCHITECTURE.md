# 架构

## 运行形态

`AudioWatch.app` 在 App 进程内启动 `AWDaemon`，由它完成文件夹监听、WebDAV 上传、队列持久化、连接测试和资料库代理。UI 仍通过原来的 loopback HTTP API（`127.0.0.1:47821`）和 `AWDaemonClient` / `AWLibraryClient` 与它通信。

这样做的原因：

- 1.0.14 起 iPhone 安装包改为独立 TrollStore IPA，不再安装 `/Applications/AudioWatch.app` 或 root launchd job；
- 上传、WebDAV 和资料库逻辑仍然集中在一处，UI 代码基本不变；
- 旧的 root 守护进程和旧 App 使用同一个本地 API。迁移期间如果旧守护进程还在运行，它会先占用 `47821`，App 内的服务会保持空闲，UI 继续连接旧守护进程，避免两个 watcher 同时处理同一文件夹。首页会提示卸载旧 deb；卸载后重新打开 App，App 内服务接管。

## 进程

```text
AudioWatch.app (mobile，TrollStore 伪签名)
  ├─ AWRootViewController / AWActivityViewController / AWLibraryViewController ...
  │     │ X-AudioWatch-Token
  │     ▼
  ├─ loopback HTTP API 127.0.0.1:47821
  │     │
  └─ AWDaemon（App 进程内）
        │ HTTPS WebDAV / HTTPS 或局域网 HTTP 声册 API
        ▼
     反向代理后的 WebDAV 目录 / 声册服务器
```

不再有 `AudioWatchDaemon` 可执行文件、`/Library/LaunchDaemons/com.liseng.audiowatch.daemon.plist` 或 root 权限。

## 后台服务

- `AWDirectoryWatcher`：递归枚举目录，为每个子目录建立 `DISPATCH_SOURCE_TYPE_VNODE`；事件到来后 0.45s 合并，再扫描。空闲时不产生扫描/轮询。
- `AWDaemon`：配置加载、初始扫描、稳定性检查（1.8s，变化则重排）、串行上传、队列持久化、状态发布、本地 API。
- `AWUploader`：WebDAV PUT；必要时逐级 MKCOL；Basic/Digest；HTTPS；从文件流式上传；错误分类。
- `AWWebDAVClient`：连接测试。`PROPFIND Depth: 0` → 账号验证 → PUT 探针 → DELETE 探针。
- `SystemConfiguration`：对 WebDAV 主机做被动可达性监测；离线时不安排重试定时器，恢复时继续。
- 队列/账本：`/var/mobile/Library/Preferences/com.liseng.audiowatch/state/queue.json`，记录待传、已传指纹、历史和最后上传。
- 配置/密码：同一前缀下 `config/config.json` 与 `config/secret`，`0600`；密码不写日志。
- App 侧密码优先写入 Keychain；没有可用 keychain access group 时回退到本机 NSUserDefaults，以便下次打开自动使用。
- `AWDaemon` 的 API 服务器先绑定端口再加载配置；如果端口已被旧版 root 守护进程占用，它不会启动 watcher，也不会重复上传。

## 后台保活

- `AWBackgroundKeeper` 在开始监控时创建并循环播放 1 秒的全零 WAV，`AVAudioSession` 使用 `Playback + MixWithOthers`；`Info.plist` 声明 `UIBackgroundModes = audio`。这样 App 退到后台后仍保持运行。
- 资料库播放会修改共享音频会话并在结束时停用；`AWLibraryDetailViewController` 在暂停、播放结束和释放时调用 `AWReassertBackgroundMonitoring()`，让静音会话在需要时恢复。
- 强制结束 App、iOS 回收进程或音频会话被系统中断后，监听会停止；下次打开 App 会重新读取已启用的配置并自动恢复。
- 这项保活不属于 root 守护进程替代品；如果需要 App 被强制结束后仍持续工作，只能保留旧版越狱守护进程或等待系统层面的新方案。

## 本地 API

所有请求要求 `X-AudioWatch-Token: aw-7f3c9a1d2e5b4c60`。

| 方法 | 路径 | 作用 |
| --- | --- | --- |
| GET | `/v1/status` | 返回 `status` 与脱敏的 `config` |
| GET | `/v1/health` | 进程存活 |
| POST | `/v1/test` | 用服务进程的网络执行 WebDAV 验证；密码可省略以使用已存密码 |
| POST | `/v1/config` | 保存并启动/停止完整配置；支持 `useStoredPassword` |
| POST | `/v1/enable` | 用现有已验证配置开始 |
| POST | `/v1/disable` | 停止监控，保留队列 |
| POST | `/v1/scan` | 请求立即扫描 |
| POST | `/v1/queue/retry` | 重试队列条目 |
| POST | `/v1/queue/remove` | 移出队列条目 |
| POST | `/v1/local/delete` | 删除已上传记录对应的本地文件 |

`/v1/config` 会校验 test fingerprint；服务只接受测试通过的配置。App 在测试成功后计算 fingerprint；使用已存密码时由服务保留原 fingerprint。

## 上传与队列

- 初始扫描发现的文件按发现时间排序，先于后续新文件上传。
- 文件写入稳定（大小/mtime/纳秒 mtime 连续不变）才入队。
- 上传成功：写入账本（path + size + mtime），重启后不会重复上传未变化的文件。
- 上传期间文件变化：成功也不记账，重新做稳定性检查并重传。
- 网络错误：条目标记 `waiting_network`，状态进入等待；可达性恢复后清零退避并继续。
- 404/409/5xx：404 视为反代暂时不可达，退避重试；409 视为目录问题；507 空间不足；401/403 需要处理账号。
- 永久失败不会无限重试；用户重新测试并开始时，服务会把 failed 条目重置为等待。
- 本地文件不会被删除。

## 路径与权限

- 数据目录仍是 `/var/mobile/Library/Preferences/com.liseng.audiowatch/`，与旧版 deb 共用；卸载旧 deb 后配置和队列可以继续使用。
- App 通过 `entitlements.plist` 声明 `no-sandbox`、`skip-library-validation`、网络客户端/服务端以及文件绝对路径读写权限；它使用标准 App 容器注册，不再声明 `no-container`。TrollStore 安装会保留这些权限；普通证书重签会丢失它们。
- 旧版 RootHide 环境里 App 直连网络曾返回 `EHOSTUNREACH`，当时由 root 守护进程代理网络。独立 IPA 面向普通 App 安装环境，网络由 App 自己发起，因此首次访问局域网时会出现系统“本地网络”权限提示。
- 旧 root 守护进程与 App 内服务共用 `47821` 端口。两者同时存在时只有一个能监听，另一个保持空闲；不要期望它们同时工作。

## 构建

```bash
cd ios
make clean
make -j1 FINALPACKAGE=1
make package FINALPACKAGE=1
```

- 需要 Theos（不再要求 RootHide 分支）与 iPhoneOS SDK。
- `-j1` 是刻意选择：Theos 的递归 make 在并行模式下可能死锁。
- `Makefile` 中 `PACKAGE_FORMAT := ipa`，产物在 `ios/packages/`，文件名由 `ios/control` 的 Package 和 Version 决定。
- 架构为 `arm64`；App 以 `entitlements.plist` 做伪签名。
- `Info.plist` 必须保留 `UIBackgroundModes: audio`、`CFBundleSupportedPlatforms`、`MinimumOSVersion` 等 IPA 安装所需字段。
- App 图标源目录为 `ios/AppIcon.xcassets`，由 Xcode 的 `actool` 编译成 `ios/Resources/Assets.car`；Info.plist 通过 `CFBundleIconName=AppIcon` 引用它，同时保留散装 PNG 后备。

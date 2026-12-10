# 洛雪 Pad（LxMusicPad）

iOS / iPadOS 端的洛雪音源播放器，SwiftUI + JavaScriptCore，无第三方依赖、无 CocoaPods。
面向 iPad 横屏，左侧栏 + 右侧内容双栏布局。

## 当前能力

- 音源脚本导入：在线链接（http/https）或直接粘贴源码，存本地并自动启用
- 解析脚本 `inited` 事件，列出脚本支持的平台（kw / kg / tx / wy / mg 等）
- 搜索：调用脚本 `request` 动作的 `search`
- 播放：`musicUrl` 取地址后走 AVPlayer，支持后台音频（`UIBackgroundModes: audio`）
- 歌词：`lyric` 取 LRC 并解析，播放页按时间轴滚动高亮
- 收藏：本地 JSON 持久化
- iPad 强制横屏 + 全屏（`UIRequiresFullScreen`），iPhone 竖屏可用

## 目录

```
project.yml                 XcodeGen 工程描述（Info.plist 也从这里生成）
Resources/preload.js        音源脚本的宿主环境（lx.on / lx.send / lx.request / buffer）
Sources/App/                App 入口 + 双栏根视图
Sources/Core/               脚本引擎、播放器、数据模型、收藏
Sources/Views/              搜索、收藏、音源管理、播放条、歌词页
.github/workflows/          GitHub Actions 出包流水线
```

## 出未签名 IPA（不需要 Mac）

1. 新建一个 public 仓库，把本目录全部内容推上去（`.github/workflows` 要一起推）
2. 打开 Actions → `build-ipa` → Run workflow
3. 约 8 分钟后，在该次运行的 Artifacts 里下载 `LxMusicPad-unsigned-ipa`
4. 解压得到 `LxMusicPad-unsigned.ipa`，用 ESign / Sideloadly / 爱思 自签安装

public 仓库跑 macOS runner 不消耗额度，也不需要 Apple 开发者账号。

## 本机编译（有 Mac 时）

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project LxMusicPad.xcodeproj -scheme LxMusicPad \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/LxMusicPad.app Payload/
zip -qry LxMusicPad-unsigned.ipa Payload
```

## 已知限制（v0.1）

- `lx.utils.crypto` 只给了空对象。部分音源（尤其需要 AES/RSA 算签名的平台）会在这里报错，需要补纯 JS 实现或原生桥
- 只兼容洛雪 userApi v2 协议的脚本，v1 老脚本不行
- 音源返回的音频地址如果带自定义 Referer / UA 校验，AVPlayer 可能 403，需要在播放前用 `AVURLAsset` 带 header 请求
- 没有下载、歌单导入、排行榜、桌面歌词、同步

## 下一步

1. 补齐 crypto（MD5/SHA1/AES-CBC）与 buffer 的二进制处理
2. 播放请求带上音源给的 header
3. 排行榜与歌单（`leaderboard`、`songList`、`playlistDetail` 动作）
4. 下载到本地 + 离线播放
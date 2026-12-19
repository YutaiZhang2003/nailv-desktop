# 明前奶绿桌宠 × 花店弹幕机

奶绿在桌面陪你工作。花店弹幕机把本机的 Codex 和 Claude Cowork 任务放在一起，完成后变成可点击的置顶 Super Chat。任务显示无需窗口授权。

**[下载 Mac 版 v1.4.0 · DMG](https://github.com/YutaiZhang2003/nailv-desktop/releases/download/v1.4.0/nailv-desktop-v1.4.0-macOS-arm64.dmg)**　·　[备用 ZIP](https://github.com/YutaiZhang2003/nailv-desktop/releases/download/v1.4.0/nailv-desktop-v1.4.0-macOS-arm64.zip)　·　[版本与校验文件](https://github.com/YutaiZhang2003/nailv-desktop/releases/tag/v1.4.0)　·　[离线说明](Mac/使用说明.txt)

![明前奶绿挥手，旁边是 Codex 完成卡片和 Claude 任务气泡。画面使用示例任务。](docs/cover.jpg)

## 开始使用

需要 **Apple 芯片 Mac（M 系列）和 macOS 13 或以上**。桌宠和本地提醒可离线运行，无需另装 Live2D、Xcode、Node.js 或 Python，也无需为本应用配置 API Key。暂不提供 Intel、Windows 或手机端程序。

1. 双击打开 DMG，将左侧的 **花店桌宠与弹幕机** 拖到右侧的 **Applications（应用程序）**。复制完成后推出磁盘映像。备用 ZIP 解压后也带有应用程序快捷方式。
2. 从「应用程序」启动。菜单栏会出现叶子和双气泡两个图标。启动后弹幕机会自动查找本机任务记录，无需设置窗口权限。
3. 拖动奶绿摆好位置，单击看她摇头，按住 Option 单击眨眼，双击鼓脸。右键可选「原地小跳」「日常动作」「安静待机」等。弹幕机右上角的「…」可以打开所有配置。

> **首次打开**　此版为本地临时签名，未经 Apple 公证。若提示无法验证开发者，请先核对来源和下方校验值。确认可信后，可按 [Apple 的官方说明](https://support.apple.com/zh-cn/102445) 在「系统设置 → 隐私与安全性」里为此应用选择「仍要打开」。如提示已损坏或包含恶意软件，请停止运行。

## 按需配置

| 想用的功能 | 需要做什么 |
| --- | --- |
| 只想和奶绿互动 | 打开后即可用。可在双气泡菜单选择「退出花店弹幕机」，重开时右键奶绿，选择「打开花店弹幕机」。 |
| 看 Codex 任务 | 在这台 Mac 上用 Codex 发起一次任务，弹幕机会读取本机状态记录。 |
| 看 Cowork 任务 | 仅支持写入本机的 Claude Cowork 任务。只保存在云端的会话不会显示。 |
| 选择任务来源 | 「… → 任务来源」可选「Codex 和 Cowork」「仅 Codex」或「仅 Cowork」。 |
| 让奶绿定时提醒 | 打开「… → 日程表」，选一项，修改时间并勾选「启用提醒」。五项预设默认全关。 |
| 在微信上接收提醒 | 本人微信需支持 ClawBot。先启用具体日程，再按下方步骤绑定并打开推送。 |

### 任务弹幕

<img align="right" width="284" src="docs/overlay.png" alt="示例中的 Cowork 和 Codex 完成卡与运行气泡">

- **Codex** 使用米白色气泡和红色完成卡。**Claude Cowork** 使用浅绿色气泡和黄色完成卡。
- 成功完成的任务默认置顶 **5 分钟**。可在「完成后保留」中改为 1、5、15、30 分钟或立即移除。点击卡片会请求客户端打开对应会话。系统接受跳转后卡片变灰淡出，下面的任务向上补位。
- 拖动标题栏可移动窗口，滚动任务区可翻页。分享屏幕前可勾选「隐藏会话标题」。
- **找不到任务时**，在「…」中查看对应来源的状态。确认本机有新任务后可点「立即刷新」。「本地暂无任务」只表示没有可显示的本机记录。

[新版 Cowork 通常在云端运行](https://support.claude.com/en/articles/13345190-get-started-with-claude-cowork)。即使从桌面端启动，只有云端记录的任务也不会出现在弹幕机中。此版本不检测普通 ChatGPT、Claude 聊天、Claude Code 或浏览器窗口。

<br clear="both">

### 日程表

按 **Mac 本地时区** 计算，随系统时区调整。周一至周五的提醒不跳过节假日。修改时间和启用提醒是两个独立操作。

| 每天 | 周一至周五 |
| --- | --- |
| 07:30 起床 · 22:00 放松 · 23:00 睡觉 | 08:30 开工 · 18:00 收工 |

先试试「预览提醒」，卡片约 12 秒后自动收起，预览不会发微信。正式提醒可点「知道啦」或延后 5、10 分钟。需要让 **Mac 保持唤醒、弹幕机保持运行**。应用不会自动唤醒电脑，也不会自动加入登录项。

### 微信小管家

1. 在 Mac 上选「… → 微信小管家 → 扫码连接我的微信…」，用本人微信扫码确认。不要分享二维码、验证码或钥匙串内容。
2. 在 ClawBot 私聊中发 **「报到」**。日程靠固定指令查询，试试「日程」「今天」「下一项」「几点下班」。
3. **微信推送默认关闭**。在 Mac 先启用日程，随后发送「开启微信提醒」，或勾选「微信日程提醒」。发「关闭微信提醒」只关闭手机推送。
4. 运行时还需 Mac 联网。微信可能限制主动推送，长时间未互动可再发「报到」。若要解绑，选「断开本机连接…」，也可在手机的 ClawBot 设置里解除绑定。

## 本地数据与隐私

桌宠不读取聊天。弹幕机约每 1.6 秒刷新所选来源的本地任务记录。无需辅助功能、系统与 App 保护覆盖、屏幕录制或完全磁盘访问。只在使用微信小管家时才需要微信连接和本机钥匙串。界面示例均为虚构任务。

<details>
<summary>查看本地路径和兼容性</summary>

- Codex 只读打开 `~/.codex/state_5.sqlite` 和 `~/.codex/thread_history_1.sqlite`。若弹幕机进程收到绝对路径的 `CODEX_HOME`，则使用该目录。
- Cowork 只读取 `~/Library/Application Support/Claude/local-agent-mode-sessions/` 下的 `local_<UUID>.json` 及同名目录的 `audit.jsonl`。不读取 Claude Code 项目目录或浏览器数据。
- 客户端日志可能包含对话。弹幕机使用事件类型、时间、工具名和状态标记判断进度，不存档会话正文。任务筛选、窗口位置和已查看卡片的短期摘要存放在本机。
- 微信采用腾讯 iLink 接口，只有发起扫码或恢复绑定时才连接微信服务。凭证和接收进度保存在本机钥匙串。小管家只处理绑定账号的私聊指令，不把任务标题、聊天记录或项目文件发到微信。

</details>

## 校验与更新

下载 [DMG 校验文件](https://github.com/YutaiZhang2003/nailv-desktop/releases/download/v1.4.0/nailv-desktop-v1.4.0-macOS-arm64.dmg.sha256) 和 [磁盘映像](https://github.com/YutaiZhang2003/nailv-desktop/releases/download/v1.4.0/nailv-desktop-v1.4.0-macOS-arm64.dmg) 到同一目录，在该目录中运行以下命令。使用备用 ZIP 时下载 [ZIP 校验文件](https://github.com/YutaiZhang2003/nailv-desktop/releases/download/v1.4.0/nailv-desktop-v1.4.0-macOS-arm64.zip.sha256)，将命令里的 `.dmg` 换成 `.zip`。

```sh
shasum -a 256 -c nailv-desktop-v1.4.0-macOS-arm64.dmg.sha256
```

更新前请从叶子和双气泡菜单分别退出，再替换应用。卸载前如有绑定请先断开微信。窗口丢失时，重新打开组合应用，或者使用「回到屏幕右下角」和「移到奶绿旁边」。

## 开发与测试

| 目录 | 内容 |
| --- | --- |
| [Mac](Mac) | 可直接运行的应用与中文使用说明 |
| [src/pet](src/pet) | 桌宠 2.2.4，Objective-C++、Metal、动作与交互测试 |
| [src/overlay](src/overlay) | 弹幕机 1.9.0，Swift、AppKit、SQLite、日程和微信接口 |
| [src/launcher](src/launcher) | 组合启动器 1.4.0，依次打开两个组件并避免重复启动 |

仅重新编译才需要安装带 Swift 编译器和 macOS SDK 的 Xcode 命令行工具。在 Apple 芯片 Mac 上保留完整仓库，从根目录运行以下命令。

```sh
bash build.sh
bash build.sh test
```

每次构建都在独立的 `build/run.*/` 目录中进行，应用在对应的 `dist/` 里。测试需要 Mac 图形会话，使用临时数据库、模拟会话和离线微信接口。构建直接复用 `Mac/` 中的运行模型、头像和图标。这里提供的是应用运行源码和绑定后的模型，不含原始立绘工程、Cubism Editor 工程或官方直播模型。

需要重新打包时，在独立的 Python 3 环境中安装 `dmgbuild==1.6.7`，运行 `bash packaging/package.sh`。脚本从 `Mac/` 读取已签名的公开版应用，生成 DMG、ZIP 和 SHA-256 校验文件。直接下载应用无需安装这些工具。

## 关于作品

明前奶绿的非官方同人项目。角色及原有美术设计归各自权利人所有。桌宠采用单幅立绘拆分绑定和专用网格渲染器，动作造型参考 [Laplace Live](https://laplace.live/fanarts) 与 [明前奶绿立绘合集](https://www.bilibili.com/opus/1022162380631572503)。项目与相关角色、软件和平台的官方团队无隶属关系。

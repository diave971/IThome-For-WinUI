<p align="center">
  <img src="assets/logo.svg" width="88" alt="IT之家 WinUI 客户端" />
</p>

<div align="center">

# IT之家 WinUI 客户端

基于 WinUI 3 开发的第三方 IT之家 Windows 桌面客户端。

<p align="center">
    <a title="下载最新版本" href="https://github.com/diave971/IThome-For-WinUI/releases/latest">下载应用</a>
    ·
    <a title="全部版本" href="https://github.com/diave971/IThome-For-WinUI/releases">全部版本</a>
    ·
    <a title="反馈问题" href="https://github.com/diave971/IThome-For-WinUI/issues/new/choose">反馈问题</a>
</p>

</div>

---

## 为什么做这个项目

官方的 Windows UWP 客户端长久未维护，在较新的系统下存在多处 Bug 与异常，使用体验不佳。

因为自己平时每天都有在电脑上看资讯刷评论的习惯，所以用 WinUI 3 重新开发了这个客户端。界面采用贴合 Windows 11 的现代流畅设计风格，支持大屏自适应三栏布局，并针对桌面端优化了图文排版与交互细节，带来更轻快、舒适的阅读体验。

---

## 🙏 赞助

<table>
<tr>
<td width="25%" align="center" valign="middle">
  <a href="https://beichenapi.com/register?aff=UP6NAVHTTQX4">
    <img src="assets/sponsor-beichen-logo.png" alt="北辰 API — 稳定、开放、高性价比的大模型 API 中转服务" width="100">
    <br><br>
    <strong>北辰 API</strong>
  </a>
</td>
<td width="75%" valign="middle">

感谢 [**北辰 API**](https://beichenapi.com/register?aff=UP6NAVHTTQX4) 友情赞助！北辰 API 是面向开发者与团队提供稳定、开放、高性价比的多模型 API 聚合服务，支持 Claude、ChatGPT、Grok、Gemini、智谱 GLM、Kimi、DeepSeek 等主流模型，适合在 Codex、Gemini CLI、Claude Code 及其他开发工具中统一配置使用。

🎁 **通过[专属邀请链接](https://beichenapi.com/register?aff=UP6NAVHTTQX4)注册，邀请好友可享 10% 返现，同时支持本项目免费持续维护。**

</td>
</tr>
</table>

---

## 资讯阅读

首页聚合官方各频道资讯，支持切换频道、一键快速刷新与无限滚动加载。文章正文使用本地 WebView2 渲染，深色模式单独调过样式，代码块和图文排版尽量贴近原网页。

![资讯流与文章阅读](assets/news-article.png)

正文里的图片可点击放大，支持滚轮缩放、双击切换与保存到本地，长文滚动时缩略图按视口懒加载。

## 评论区

文章与圈子帖子均支持热门 / 最新排序、楼中楼展开，以及点赞与回复。

![评论](assets/comments.png)

## 圈子

帖子流支持「最新回复 / 最新主帖 / 最新评价」三个维度切换，右侧为帖子详情与评论。支持热门话题、话题详情、用户主页。

![圈子](assets/quan.png)

## 好物

商品流与热卖榜，支持分类筛选与爆料入口，商品详情保留原始促销信息与到手价说明。

![好物](assets/lapin.png)

## 登录与账号

使用 IT之家账号登录，会话与评论、圈子打通。账号中心汇总评论、帖子、收藏与足迹。

![登录](assets/login.png)

![账号中心](assets/account.png)

> [!NOTE]
> 登录凭据以 Windows 凭据库（PasswordVault）保存，不上传第三方服务器。足迹、收藏与设置以 JSON 存放在 `%LocalAppData%\ITHomeWinUI\`，应用未使用数据库。

## 外观与设置

支持浅色 / 深色主题，窗口背景支持 Mica 与 Acrylic 材质。设置页可自由调整字号、字体、图片显示开关与阅读偏好。

![设置](assets/settings.png)

## 三态自适应布局

窗口拉大拉小会自动调整布局，适配不同的屏幕尺寸与使用习惯：

**Wide（宽屏，三栏）**：左侧频道导航、中间资讯瀑布流、右侧常驻正文与评论，适合大屏沉浸阅读。

![Wide 布局](assets/layout-wide.png)

| Medium（中屏，两栏） | Narrow（窄屏，单栏） |
| :---: | :---: |
| 频道流 + 独立详情页，适合笔记本与常规视窗 | 单栏精简视图，适合分屏、竖屏或小窗口随航 |
| ![Medium 布局](assets/layout-medium.png) | ![Narrow 布局](assets/layout-narrow.png) |

## 下载与安装

> [!IMPORTANT]
> 应用**未做商业代码签名**，首次运行可能出现 SmartScreen 提示，选择「更多信息」→「仍要运行」即可。

每个 Release 同时提供 `SHA256SUMS.txt` 用于校验完整性。

| 安装方式 | 文件 | 说明 |
| --- | --- | --- |
| 单文件安装版（推荐） | `*-setup.exe` | 双击直接安装（无需导入证书、无需管理员权限），自动创建开始菜单/桌面快捷方式与系统卸载项，**支持应用内一键自更新** |
| 绿色便携版（推荐） | `*-portable.zip` | 解压到任意可写目录后直接运行 `ITHomeWinUI.exe`，**无需安装任何依赖**，同样支持应用内一键自更新与异常回滚 |
| MSIX 安装版 | `*.msix` | 首次安装需先信任随附证书，再双击安装；支持 Windows 11 桌面小组件与应用内一键更新 |

### 单文件安装版（Setup）

1. 下载 `ITHomeWinUI-<版本>-windows-<架构>-setup.exe`
2. 双击运行安装向导，按提示完成安装（默认安装在当前用户应用目录下，无需管理员权限）
3. 从开始菜单或桌面快捷方式启动「IT之家」

### 绿色便携版（Portable）

1. 下载 `ITHomeWinUI-<版本>-windows-<架构>-portable.zip`
2. 解压到任意可写目录（**请勿在压缩包内直接运行**）
3. 双击 `ITHomeWinUI.exe`

产物为自包含发布，已内置 .NET 与 Windows App SDK 运行时，卸载即删除目录。

### MSIX 安装版

1. 下载对应架构的 `.msix` 与 `ITHomeWinUI-signing.cer`
2. 双击 `.cer` → 点击「安装证书」→ 存储位置选 **本地计算机** → 点击下一步
3. 选中 **「将所有证书都放入下列存储」** → 点击「浏览」→ 选择 **「受信任的根证书颁发机构」** → 完成导入
4. 双击 `.msix` 完成安装
5. **（可选）启用 Windows 11 桌面小组件**：由于自签名侧载包非 Microsoft Store 分发，需在 Windows 11 打开 **设置 → 系统 → 开发者选项**（或 **隐私和安全性 → 开发者选项**）开启 **开发人员模式**，随后按 `Win + W` 点击右上角 **`+`** 即可添加「IT之家」「IT之家热榜」「IT之家事件日历」小组件

> [!WARNING]
> 必须手动将证书指定放入「受信任的根证书颁发机构」，若保留向导默认设置将导致安装因证书链错误（0x800B0109）而失败。若不便修改系统信任设置，推荐直接使用**单文件安装版（`*-setup.exe`）**或**绿色便携版（`*-portable.zip`）**。

## 环境要求

| 项 | 要求 |
| --- | --- |
| 操作系统 | Windows 10 版本 1809（内部版本 17763）或更高（桌面小组件需 Windows 11 且开启「开发人员模式」） |
| 架构 | x64 / ARM64 |
| 运行时 | 无需额外安装（自包含发布） |
| WebView2 | Windows 10/11 通常已内置；若文章页空白请[安装 WebView2 运行时](https://developer.microsoft.com/microsoft-edge/webview2/) |

## 常见问题

<details>
<summary>安装了 MSIX 版本，但在 Windows 11 小组件面板找不到 IT之家</summary>

1. **开启开发人员模式（最常见）**：本应用 MSIX 为自签名侧载包而非 Microsoft Store 分发，Windows 11 默认不会向未开启开发人员模式的设备展示侧载小组件。请前往 **设置 → 系统 → 开发者选项**（部分版本在 **设置 → 隐私和安全性 → 开发者选项**）开启 **开发人员模式**。
2. **刷新小组件缓存**：从旧版 MSIX 覆盖升级后，系统小组件后台可能未立即重扫新扩展。可在任务管理器中结束「小组件（Widgets）」相关进程，或注销重新登录 / 重启电脑后再按 `Win + W` 点击右上角 `+` 查看。
3. **更新系统小组件组件**：在 **Microsoft Store → 库 → 获取更新** 中确保「Windows Web 体验包（Windows Web Experience Pack）」已更新到最新版本，并在 **设置 → 个性化 → 任务栏** 中确认已开启「小组件」。
</details>

<details>
<summary>文章打开后内容空白，或图片不显示</summary>

文章正文依赖 WebView2 运行时。Windows 11 与较新的 Windows 10 已内置；精简版系统请安装 [WebView2 运行时](https://developer.microsoft.com/microsoft-edge/webview2/) 后重启应用。
</details>

<details>
<summary>怎么彻底卸载、我的数据在哪</summary>

绿色版直接删除解压目录；MSIX 在「设置 → 应用」中卸载。
本地数据（足迹、收藏、设置与缓存）位于 `%LocalAppData%\ITHomeWinUI\`，如需彻底清理请手动删除该目录；若曾登录账号，凭据保存在系统的 Windows 凭据管理器中，可在应用内点击注销或在系统凭据管理器中清除。
</details>

<details>
<summary>为什么应用没有代码签名</summary>

本项目为个人维护的第三方客户端，未购买商业代码签名证书。安装包由 CI 使用自签证书签名，可自行核对 Release 中的 `SHA256SUMS.txt` 确认文件未被篡改。
</details>

## 关于源码

本项目为非官方第三方客户端，暂未获得 IT之家的正式授权。为防范合规风险并避免相关通信接口被恶意滥用，项目源代码暂不公开发布，本仓库仅用于分发构建产物与跟踪用户 Issue 反馈。感谢理解与支持。

## 反馈

- **程序缺陷、崩溃、显示异常**：[Bug 报告](https://github.com/diave971/IThome-For-WinUI/issues/new/choose)
- **功能想法与改进建议**：[功能建议](https://github.com/diave971/IThome-For-WinUI/issues/new/choose)
- **安全漏洞**：请走 [私密报告通道](https://github.com/diave971/IThome-For-WinUI/security/advisories/new)，勿公开提交（见 [SECURITY.md](SECURITY.md)）

提交前请先搜索既有 issue，避免重复；附上版本号与复现步骤会显著加快定位。

## 声明与致谢

1. **主体与版权**：本项目为非官方第三方客户端，与 IT之家（青岛软媒网络科技有限公司）无任何关联。「IT之家」商标、徽标及全部资讯内容的知识产权均归青岛软媒或原作者所有。
2. **权利人通道**：若相关权利人认为本项目涉及侵权，请通过反馈渠道联系，维护者核实后将第一时间积极配合修改或下线相应功能。
3. **开源致谢**：本项目基于 Windows App SDK、CommunityToolkit、FluentIcons、HtmlAgilityPack 等开源项目构建，感谢开源社区的无私贡献。
4. **灵感致谢**：[Richasy](https://github.com/Richasy) 的 Windows 应用作品 （[哔哩助理](https://github.com/Richasy/Bili.Copilot)、[小幻影视](https://github.com/Richasy/Rodel.Player.Public)）在界面组织、文档结构与工程实践上为本项目提供了大量灵感与参考，特此致谢。
5. **与我联系**：diave971@outlook.com

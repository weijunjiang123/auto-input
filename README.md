<p align="center">
  <img src="assets/logo.png" alt="AutoInput 图标" width="96">
</p>

<h1 align="center">AutoInput</h1>

<p align="center"><strong>按应用自动切换输入法</strong></p>

<p align="center">给终端设 ABC，给聊天设拼音。切换应用时，AutoInput 会按你的规则选好输入法。</p>

<p align="center">
  <a href="https://github.com/weijunjiang123/auto-input/releases/latest"><strong>下载 macOS 版</strong></a>
  · <a href="#快速开始">快速开始</a>
  · <a href="#源码构建">源码构建</a>
</p>

<p align="center"><sub>适用于 Apple 芯片 Mac · macOS 13 或更新版本</sub></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/preview-dark.png">
    <img src="assets/preview-light.png" alt="AutoInput 应用规则页，终端和代码编辑器使用 ABC，备忘录和信息使用简体拼音" width="820">
  </picture>
</p>

## 快速开始

1. **安装。** 从上方下载 `.dmg`，打开后将 AutoInput 拖入「应用程序」，再打开 AutoInput。
2. **添加规则。** 点击菜单栏的 AutoInput 图标，进入「规则管理」→「添加应用」。可以选择正在运行的应用，也可以浏览应用文件。
3. **选好输入法。** 在对应应用的「输入法」一栏选择目标输入法，然后切换到那个应用试一下。

如果列表里找不到需要的输入法，先在 macOS「系统设置」→「键盘」中添加，再从 AutoInput 菜单栏选择「刷新输入法」。

首次打开时如遇到开发者验证提示，请确认安装包来自本项目的 GitHub Release，再参照 [Apple 的打开说明](https://support.apple.com/zh-cn/102445)。

## 日常使用

- **默认输入法。** 应用专属规则优先生效。其他应用使用「设置」→「输入法」中的默认输入法。为应用选择「保持当前输入法」时，AutoInput 会跳过默认规则，也不会修改标点。
- **记住上次使用。** 应用规则可选择「记住上次使用」。首次进入时按默认输入法处理，此后恢复该应用上次使用的输入法。记忆在 AutoInput 退出时清除。
- **从菜单栏操作。** 用顶部开关暂停或恢复自动切换，或点「添加当前应用」快速建一条规则。应用内也可以检查更新。
- **外观与启动。** 可跟随系统外观，也可固定浅色或深色。强调色、界面密度和开机自启动都可以在设置里调整。
- **按需使用英文标点。** 可以为单条规则开启「英文标点」，实际效果取决于输入法。

规则保存在本机的 `~/Library/Application Support/AutoInput/config.json`。

## 迁移应用规则

在「设置」→「输入法」→「迁移应用规则」导出 JSON。文件仅包含应用规则和默认输入法，包括输入法模式及英文标点偏好。外观、开机启动、Chrome 网站规则和会话中的输入法记忆不在导出范围内。

在另一台 Mac 选择「导入…」，核对新增规则、冲突和缺少的输入法。冲突默认保留本机规则，也可以逐项选择覆盖。缺少的输入法可换成本机已安装的输入法，或跳过这条规则。取消预览不会更改配置。

## Chrome 网站规则

1. 在 AutoInput「设置」→「Chrome 网站规则」点「连接扩展…」，按提示准备本机连接。
2. 在 Google Chrome 打开 `chrome://extensions`，打开开发者模式，选择「加载已解压的扩展程序」，载入 Finder 中显示的 Chrome 文件夹。
3. 回到 AutoInput，添加域名并选择输入法，再开启「按域名切换」。域名按精确匹配，`github.com` 与 `www.github.com` 可分别设规则。

匹配的网站规则优先于 Chrome 应用规则。无匹配项、扩展未连接或目标输入法不可用时，沿用原有应用规则和全局默认值。仅支持 Google Chrome 的普通窗口。扩展使用 Chrome 的标签页权限读取当前页面地址，在扩展内提取域名后通过本机消息发给 AutoInput。AutoInput 不接收完整网址，也不保存访问记录。可随时关闭此开关或从 Chrome 移除扩展。移动 AutoInput.app 后，重新点击「连接扩展…」更新本机路径。

## 源码构建

从源码构建需要 Swift 6 和 Xcode Command Line Tools。

```bash
git clone https://github.com/weijunjiang123/auto-input.git
cd auto-input

export SWIFTPM_CACHE_PATH="$PWD/.build/swiftpm-cache"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
swift run AutoInputCoreTests
Scripts/build_app.sh
codesign --force --deep --sign - dist/AutoInput.app
open dist/AutoInput.app
```

<details>
<summary>打包、签名与发布</summary>

### 本地打包

运行 `swift build --product AutoInput` 可单独构建调试目标。`Scripts/build_app.sh` 会把应用图标和 Sparkle 框架放进 `dist/AutoInput.app`。对应用完成本地签名后，可以校验并生成 DMG。

```bash
codesign --verify --deep --strict dist/AutoInput.app
plutil -lint dist/AutoInput.app/Contents/Info.plist
zsh Scripts/build_dmg.sh
```

DMG 输出到 `dist/AutoInput-<version>-macOS.dmg`。[构建工作流](.github/workflows/build.yml)会运行核心测试、编译、打包和签名校验，并上传 ZIP 与 DMG。

### Sparkle 更新

本地包默认关闭更新检查。自建更新源时，先运行 `.build/artifacts/sparkle/Sparkle/bin/generate_keys` 生成密钥，再将对应的公钥和更新源地址传给打包脚本。

```bash
SPARKLE_PUBLIC_ED_KEY="<public key>" \
SPARKLE_FEED_URL="https://example.com/appcast.xml" \
Scripts/build_app.sh
```

发布更新源时，将签名私钥通过 `SPARKLE_PRIVATE_KEY` 或 `PRIVATE_KEY_FILE` 提供给脚本，再使用构建好的 DMG 生成 `dist/appcast.xml`。私钥保存在本地或 GitHub Actions Secrets 中。

```bash
DMG_PATH="dist/AutoInput-$(cat VERSION)-macOS.dmg" \
DOWNLOAD_URL_PREFIX="https://example.com/downloads/" \
zsh Scripts/generate_appcast.sh
```

### GitHub 发布

1. 更新 `VERSION`，并递增 `Scripts/build_app.sh` 中默认的 `APP_BUILD`，供 Sparkle 判断升级顺序。
2. 在 `main` 的目标提交上创建并推送 `v<version>` 标签。
3. [发布工作流](.github/workflows/release.yml)会生成 GitHub Release，上传 DMG、ZIP、SHA-256 校验文件和 Sparkle appcast。

发布工作流需要 `SPARKLE_PUBLIC_ED_KEY` 和 `SPARKLE_PRIVATE_KEY` 两个 Actions Secrets。发布产物使用 ad-hoc 签名。

</details>

## 反馈

遇到问题时，可以附上 macOS 版本、AutoInput 版本和复现步骤。[提交 Issue](https://github.com/weijunjiang123/auto-input/issues)

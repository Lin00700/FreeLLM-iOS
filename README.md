# FreeLLM-iOS

把散落在各个平台的**免费大模型入口**收进一个原生 iOS App：水墨双主题、全中文、可离线。

数据来自 [hackllm.biz/freellm](https://www.hackllm.biz/freellm) 的公开目录：**18 个平台、153 条免费模型 / API 入口**，抓到本地后内置进安装包，同时支持联网同步最新目录。

## 功能

- **目录浏览**：按平台分组，显示中文额度说明、模态、访问门槛、上下文。
- **多维筛选 + 实时搜索**：模态（文本 / 代码 / 图像 / 音频 / 视频 / 嵌入）、门槛（免注册 / 免绑卡 / 免费额度 / 注册赠金 / 开源 / 需要绑卡）、平台，以及关键词搜索。
- **详情页**：免费额度（中文 + 英文原文）、数据是否可能用于训练、真实 Base URL / 对话端点 / 模型 ID、官网与文档链接（内置 `SFSafariViewController` 打开、一键复制）。
- **免注册试聊**：Pollinations 匿名文本（`text.pollinations.ai`）与匿名生图（`image.pollinations.ai`），OpenCode Zen 公共令牌通道；Duck.ai、Arena、Z.ai、B.AI、Free.ai 可一键用内置浏览器打开。
- **Key 测试台**：OpenRouter、Groq、Cerebras、Google AI Studio、Hugging Face、智谱 Z.ai、B.AI、Free.ai、OpenCode Zen、ZenMux、OrcaRouter、KiosAPI、v0 等平台的真实 Base URL；Key 存本机 Keychain，可测 `GET /models` 连通性与延迟，并直接在 App 内流式对话。
- **水墨双主题**：宣纸浅色 / 墨夜深色，跟随系统或手动切换。

## 数据

- 内置：`FreeLLM/Resources/freellm_directory.json`（2026-11-28 抓取，153 条 / 18 平台）。
- 同步：拉取 `https://www.hackllm.biz/catalog.js` 与 `copy.js`，解析条目与中文额度说明后写入 Application Support 缓存；失败保留上一份。
- 抓取与生成脚本：`Tools/`（`jsparse.py`、`build_data.py` 见仓库外的工作目录，重新抓取时用 `curl` 取 `catalog.js` / `copy.js`）。

## 构建

需要 Xcode 16 与 [XcodeGen](https://github.com/yonaskolb/XcodeGen)：

```bash
xcodegen generate
xcodebuild -project FreeLLM.xcodeproj -scheme FreeLLM -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
```

未签名 IPA 由 `.github/workflows/build-ipa.yml`（macOS runner）产出，自签工具重签安装。

- Bundle ID：`com.lin.freellm`
- 版本：`1.0.0 (1)`，iOS 16.0+，arm64

## 说明

目录只做索引，免费额度、模型与条款由各服务商随时调整，以平台页面为准。带「数据可能用于训练」标记的入口不要输入隐私内容。

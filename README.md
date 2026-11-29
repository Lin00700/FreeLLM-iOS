# FreeLLM-iOS

把散落在各个平台的**免费大模型入口**收进一个原生 iOS App：水墨双主题、全中文、可离线。

数据来自 [hackllm.biz/freellm](https://www.hackllm.biz/freellm) 的公开目录，并补充了核实过的国内外免费平台：**31 个平台、210 条免费模型 / API 入口**（原目录 18 / 153，扩充 13 / 57）。全部内置进安装包，同时支持联网同步原目录。

## 功能

- **目录浏览**：按平台分组，显示中文额度说明、模态、访问门槛、上下文。
- **多维筛选 + 实时搜索**：模态（文本 / 代码 / 图像 / 音频 / 视频 / 嵌入）、门槛（免注册 / 免绑卡 / 免费额度 / 注册赠金 / 开源 / 需要绑卡）、平台，以及关键词搜索。
- **详情页**：免费额度（中文 + 英文原文）、数据是否可能用于训练、真实 Base URL / 对话端点 / 模型 ID、官网与文档链接（内置 `SFSafariViewController` 打开、一键复制）。
- **免注册试聊**：Pollinations 匿名文本（`text.pollinations.ai`）与匿名生图（`image.pollinations.ai`），OpenCode Zen 公共令牌通道；Duck.ai、Arena、Z.ai、B.AI、Free.ai 可一键用内置浏览器打开。
- **Key 测试台**：各平台的真实 Base URL；Key 存本机 Keychain，可测 `GET /models` 连通性与延迟，并直接在 App 内流式对话。顶部「一键全测」并发测所有已保存 Key 的平台，按可用与延迟排序。
- **自定义 AI**：目录页和设置页都能「添加自定义 AI」（平台、模型、Base URL、模型 ID、额度、是否免密钥网页入口），也支持粘贴 JSON 批量导入 / 导出；自定义条目存在 Application Support，联网同步不会冲掉。
- **收藏与提示词**：星标模型会在目录置顶筛选、并排在试聊通道最上面；系统提示词有默认助手、中英互译、代码专家、精简总结与自定义。
- **试聊增强**：流式停止生成、每条回复一键复制、对话导出 Markdown、报错时一键切换可用通道；网络错误给出可照着做的中文提示（25 秒超时，不再无限转圈）。
- **水墨双主题**：宣纸浅色 / 墨夜深色，跟随系统或手动切换。

## 数据

- 内置：`FreeLLM/Resources/freellm_directory.json`（2026-11-29，210 条 / 31 平台）。原目录条目 `origin` 为空，扩充条目 `origin = "extended"`。
- 扩充数据来源：`Tools/build_extended.py`（含每个平台的官方依据注释，可重复执行，幂等）。
- 同步：拉取 `https://www.hackllm.biz/catalog.js` 与 `copy.js`，只替换原目录条目，保留扩充条目与用户自定义条目；失败保留上一份。
- 自定义：`freellm_custom.json` 存 Application Support，可导出为同格式 JSON 再导入。

## 扩充的平台

国内：硅基流动、智谱 BigModel、魔搭 ModelScope、模力方舟（Gitee AI）、腾讯 TokenHub、讯飞星火、百度千帆、阿里云百炼、火山方舟。

海外：NVIDIA NIM、SambaNova Cloud、Cohere、Cloudflare Workers AI。

GitHub Models 已于 2026-07-30 停服、Mistral 免费模式已不含 API、Together / Fireworks 已无免费推理额度，均未收录。

## 构建

需要 Xcode 16 与 [XcodeGen](https://github.com/yonaskolb/XcodeGen)：

```bash
xcodegen generate
xcodebuild -project FreeLLM.xcodeproj -scheme FreeLLM -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
```

未签名 IPA 由 `.github/workflows/build.yml`（macOS runner）产出并发布 Release，自签工具重签安装。

- Bundle ID：`com.lin.freellm`
- 版本：`1.0.0 (1)`，iOS 16.0+，arm64

## 说明

目录只做索引，免费额度、模型与条款由各服务商随时调整，以平台页面为准。带「数据可能用于训练」标记的入口不要输入隐私内容。

**中文** · [English](README_EN.md)

# SkeuoReader（书韵经典）

面向越狱 **iOS 6（ARMv7 / A5，512MB RAM）** 的原生拟物风 Universal 多格式阅读器，同时适配 **iPhone 3.5"/4" `@2x`** 与 **iPad `@1x/@2x`** 自动排版。

> 采用 **Obj-C UIKit 原生拟物前台 + 纯 Rust 核心（零 C 依赖）**，所有文档解析、编码检测、二维码生成与局域网 Wi-Fi 传书均在本机完成。已在 **iPad mini 1（A1432，`iPad2,5`，iOS `6.1.3`）** 真机实测通过。

---

## 核心特性

- **六大格式全覆盖（纯 Rust 轻量化解析，512MB RAM 友好）**
  - **PDF (`.pdf`)**：原排版调用 iOS 6 原生 `CGPDFDocument` 矢量渲染（双指缩放、双击放大、智能切白边）；重排模式采用纯 Rust `lopdf` 提取文字与页目录（扫描版自动提示回退原排版）。
  - **Word (`.docx`)**：纯 Rust 解析 OOXML（标题 H1–H6、加粗/斜体/下划线/删除线/彩色文字、多级列表、表格与内嵌图片提取）。
  - **Excel (`.xlsx` / `.csv` / `.tsv`)**：支持多工作表、共享字符串、数字/小数/负数/布尔/公式缓存值与列宽；原排版提供 **2D 冻结表头电子表格网格**，小说模式自动转为易读卡片。
  - **PowerPoint (`.pptx`)**：按幻灯片顺序解析背景色、文本框坐标/字号/对齐、内置表格、内嵌图片与演讲者备注；原排版按归一化 EMU 比例还原画布，支持左右滑屏翻页。
  - **TXT (`.txt`)**：基于 `encoding_rs` 自动识别 UTF-8 / UTF-16 / **GB18030 / GBK / Big5**，智能分卷分章。
  - **Markdown (`.md` / `.markdown`)**：基于 `pulldown-cmark` 支持 GFM H1–H6、引用、任务清单、多语言代码块横向滚动、表格与分割线。
- **三种自动排版模式**
  1. **小说风格**：首行缩进 `2em`、宽行距、章节居中装饰线、表格转卡片。
  2. **文档风格**：保留标题层级、引用竖条、代码块、横向滚动表格与目录跳转。
  3. **尽量保持原排版**：PDF 矢量分页、Excel 2D 网格、PPT 比例画布、TXT 等宽原文。
- **1:1 跟手交互式翻页动画（小说模式）**
  - 内置独立可视化「小说翻页动画」选择页（含可拖动实时预览书页 + 矢量示意图 + 「播放演示」）。
  - 支持 **5 种模式**：**覆盖重叠**（带柔和渐变书脊阴影）、**平移滑动**、**仿真翻页（3D 透视）**、**淡入淡出**、**无特效（瞬切）**。
  - 手指停在屏幕中间时动画严格停在半途，松手根据位移与速度自然完成或回弹；前后章静默预加载，精确截取滚动视口（不跳回章首），并配有防连点序列锁。
- **拟物美学与现代阅读体验**
  - 深孔雀蓝皮革 + 象牙棉纸 + 古铜 + **V 口绯红丝带书签**；6 种格式独立深色书皮色调，封面自带 `•••` 快捷操作按钮。
  - 4 套护眼纸张（象牙 / 羊皮 / 淡青 / 墨夜）、`A-/A+` 实时字号与读数、行距三档、黑体 / 衬线 / 等宽字体、屏幕亮度滑块。
  - 沉浸阅读自动收起顶底栏（无隐形挡点击）并显示底部 Mini-HUD；目录抽屉支持点击遮罩关闭、当前章高亮与书签左滑删除；支持全文搜索与旋转按百分比保留进度。
  - **无离屏阴影**：禁用 `shouldRasterize + shadowOpacity`，确保 A5 GPU 流畅。
- **传书、系统书库联动与低内存生命周期**
  - **Wi-Fi 浏览器传书**：内置轻量 HTTP 上传页 + 扫码直达（切后台自动调用 `/api/memory/trim` 关闭端口省电）。
  - **系统书库 / 报刊杂志联动**：扫描 `/var/mobile/Media/Books` 与 `/var/mobile/Library/Newsstand`（若存在），支持导入、导出与删除原文件；同时支持 `Open In…`。
  - Rust 核心采用 `--watch-parent` 按需启停，切后台不断线、彻底退出 2 秒内自动结束。

---

## 安装方式（越狱 iOS 6）

1. 从 [Releases](https://github.com/reimurin/SkeuoReader/releases) 下载 `com.skeuoreader.app_0.1.0_iphoneos-arm.deb`。
2. 通过 SSH 或 Filza / iFile 安装：
   ```sh
   dpkg -i com.skeuoreader.app_0.1.0_iphoneos-arm.deb
   su mobile -c uicache
   ```
3. 桌面出现「书韵经典」图标后即可打开使用（书架数据持久化于 `/var/mobile/Library/Preferences/SkeuoReader/`）。

---

## 从源码构建（Ubuntu 22.04 + Theos + `iPhoneOS9.3.sdk`）

- **Rust 核心**：`core/targets/armv7-apple-ios6.json` + `core/shim/ios6_compat.c`（补齐 `clock_gettime` / `getentropy` / `CCRandomGenerateBytes` / `fstatat`，并在链接包装脚本中将 `ios6_compat.o` 置于参数首位覆盖 `libc.tbd` stub）；链接后将 Mach-O `cpusubtype` 改回 `9` (`armv7`) 并 `ldid -S` 签名。
- **Obj-C UIKit**：`cd app && make`，使用 `nm -u` 审计禁用 `CGContextResetClip`、`NSMutableURLRequest`、`NSURLSession`、`NSLayoutConstraint` 等 iOS 7+ 符号。
- **打包**：`dpkg-deb -b -Zgzip stage out.deb`。

---

## 许可证

本项目采用 **MIT + NO CLAUDE License (`MITNC-1.0`)**，全文见 [LICENSE](LICENSE)。

- `SPDX-License-Identifier: LicenseRef-MITNC-1.0`
- 本协议为 **Source-Available**（非 OSI 定义的严格开源）：除第 2 条明确排除的 Anthropic/Claude 相关主体与用途外，其余个人与组织可按 MIT 条款自由使用、修改与分发。

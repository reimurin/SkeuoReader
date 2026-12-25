#!/usr/bin/env python3
"""Generate RICH sample test files for all 6+ formats:
- Long multi-volume/multi-chapter Novel TXT (UTF-8)
- GB18030/GBK Chinese TXT (tests auto encoding detection!)
- Feature-rich Markdown (H1-H6, bold/italic/strike, multi-lang code blocks, GFM table, quotes, task list, rules)
- Rich Word DOCX (H1/H2/H3, colored/bold/italic/underline runs, bullet list, table, embedded PNG image!)
- Rich Excel XLSX (3 sheets: financial numbers/decimals/negatives, matrix, wide 12-col × 45-row scroll test + merged cells + col widths!)
- Chinese CSV
- Rich PowerPoint PPTX (5 slides: cover, bullet list, embedded PNG image, table, summary + speaker notes!)
- Multi-page styled Vector PDF (3 pages with shapes, borders, multi-paragraph text)
"""
import os, struct, sys, zipfile, zlib

OUT = sys.argv[1] if len(sys.argv) > 1 else "/tmp/sr_samples"
os.makedirs(OUT, exist_ok=True)

def make_png(w, h, color_rgb=(20, 64, 92), stripe_rgb=(222, 184, 97)):
    def chunk(ctype, data):
        c = ctype + data
        return struct.pack(">I", len(data)) + c + struct.pack(">I", zlib.crc32(c) & 0xFFFFFFFF)
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            in_border = (x < 4 or x >= w - 4 or y < 4 or y >= h - 4)
            in_bar = (h * 0.42 <= y <= h * 0.58 and w * 0.15 <= x <= w * 0.85)
            in_diag = abs((x / max(1, w)) - (y / max(1, h))) < 0.06
            if in_border or in_bar or in_diag:
                raw.extend(stripe_rgb)
            else:
                raw.extend(color_rgb)
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw))) + chunk(b"IEND", b"")

PNG_IMG = make_png(240, 140)
PNG_IMG2 = make_png(260, 150, color_rgb=(158, 31, 36), stripe_rgb=(247, 240, 224))

# 1. Long Multi-Volume Novel TXT (UTF-8)
novel = """序言 纸页与微光

在信息如潮水般涌来的年代，人们往往急于滑过屏幕上的每一行字，却很少停下来感受排版与呼吸的节奏。

本书是一个专门用来检验长篇小说阅读体验的丰富示例，包含分卷、分章、对话、心理描写与长段落，方便测试自动分章、字体缩放、首行缩进、纸张主题切换、目录跳转、书签夹与全文检索。

第一卷 蓝皮书屋

第一章 深孔雀蓝的封面

深秋的黄昏来得很早，老街转角那间旧书屋里亮起了一盏暖黄色的台灯。木架最顶层静静躺着一本深孔雀蓝色皮革封面的厚书，四周嵌着一圈细密的马鞍缝线，边角因多年摩挲而泛出温润的光泽。

“你终于还是把它翻开了。”柜台后的掌柜放下手中的茶杯，笑着说道，“这本书可不挑人，它只认得愿意慢下来读书的人。”

林舟轻抚着书页边缘，象牙色的棉纸散发着淡淡的植物纤维气息。最神奇的是，页脚露出的那枚绯红色丝带书签，仿佛总能恰到好处地停留在上一次思绪落下的地方。

* * *

窗外的细雨敲打着玻璃，屋里的时钟滴答作响。林舟泡了一杯清茶，在靠窗的木椅上坐下，决定一口气读完第一卷。

“好书就像老朋友，”掌柜又补了一句，“不管隔了多久再见面，只要翻开第一页，声音还是熟悉的温度。”

第二章 活字与行距的呼吸

在古老的印刷作坊里，老师傅们常常为了半毫米的行距反复调整铅字。太紧，眼睛像被锁在拥挤的巷弄里喘不过气；太松，视线又会在段落之间失去方向。

现代电子屏幕虽然没有了油墨的重量，却同样离不开「比例」与「克制」。首行缩进两格，段间留出舒缓的空白，标题居中并辅以一道细细的古铜色横线——这些看似微小的细节，合在一起便构成了让人沉浸其中的阅读秩序。

林舟翻到下一页，默默记下了一个书签。他发现，无论是清晨的淡青色调，还是深夜里沉静的墨蓝底色，文字始终清晰而柔和。

第三章 旧港口的来信

夜色渐深，邮差在门缝下塞进一封沾着雨水气息的信件。信封上盖着模糊的蓝色邮戳，寄件地址是遥远的南岸旧港。

拆开火漆，信纸上写着：“旧灯塔已经修好了，下月初我们会把整理好的航海日志、海图表格与演讲文稿一起寄到云端驿站。如果你手头只有那台旧平板，也请放心打开它们。”

林舟把信折好夹进书里，抬头望向窗外闪烁的霓虹。原来再老的设备，只要被认真对待，依然能够承载全新的故事与远方。

第二卷 云端驿站

第四章 跨过海峡的电报

第二天一早，雨停了。林舟沿着石板路走到山顶的信号塔，那里连接着名为「云端书库」的私人书库。

每一次新设备首次连接，都需要通过另一台已信任的终端核对短码并亲手批准——没有繁琐的密码泄露风险，也不会在公共网络里裸奔。获得令牌后，一整年的阅读之旅便悄然开启。

“把本地的稿子也上传回去吧。”他心想，“这样无论是电脑、手机，还是床头那台轻巧的小平板，看到的永远是同一座书架。”

第五章 表格、幻灯片与长卷

驿站里并不只有小说。角落的木柜里塞满了工程师们留下的 Markdown 技术手册、密密麻麻的季度 Excel 报表、图文并茂的 Word 阶段报告，以及几份沉甸甸的矢量 PDF 图纸和演示 PPT。

“这可真像一个随身图书馆。”林舟感叹道，“在宽屏上我想看原汁原味的 2D 表格和幻灯片画布；挤地铁的时候，我又希望它一键变成清爽的卡片和小说流。”

阅读器轻轻一划，页码如丝绸般翻过。

第六章 尾声：长明灯

黎明前的天际泛起一层极淡的青灰色，台灯依然亮着。

林舟合上厚重的蓝皮书，绯红色丝带安静地垂在书脊右下方。他知道，明天还会有新的章节、新的手稿和新的旅途。而在这座掌心里的旧书屋里，文字永远都会以最舒服的姿态，等待下一个愿意停下来的人。
"""
with open(os.path.join(OUT, "长篇小说_蓝皮书屋(多卷多章).txt"), "w", encoding="utf-8") as f:
    f.write(novel)

# 1b. GB18030/GBK encoded TXT test
gbk_txt = """第一章 编码自动识别测试

这是一份采用 GB18030 / GBK 编码保存的中文小说文件，专门用于测试 SkeuoReader 在老式 TXT 文件没有 UTF-8 BOM 头的情况下，能否准确识别中文并正常显示，不出现乱码。

第二章 诗词摘录

落霞与孤鹜齐飞，秋水共长天一色。
渔舟唱晚，响穷彭蠡之滨；雁阵惊寒，声断衡阳之浦。
"""
with open(os.path.join(OUT, "编码测试_GBK中文小说.txt"), "w", encoding="gb18030") as f:
    f.write(gbk_txt)

# 2. Rich Markdown (H1-H6, styles, quotes, multi-lang code blocks, task list, table, rules)
md = """# 书韵经典 · Markdown 全特性压力测试

> 这是一段引用文本：专为 **iOS 6.1.3** 与 *512MB RAM* 老设备打造的现代拟物风阅读器。
> 支持 ~~删除线~~、`行内代码` 与多种特殊格式排版。

## 二级标题：六大格式能力矩阵

| 格式 | 解析方式 | 小说模式 | 文档模式 | 原版模式 |
| --- | --- | --- | --- | --- |
| PDF | `CGPDFDocument` + `lopdf` | 提取文字重排 | 段落重排 | **矢量分页 + 切白边** |
| DOCX | Pure-Rust OOXML | 缩进正文 + 卡片 | 标题/列表/表/图 | 原样流式 |
| XLSX | Pure-Rust OOXML | 记录卡片 | 横向滚动表 | **2D 冻结网格** |
| PPTX | Pure-Rust OOXML | 大纲 + 备注 | 结构化卡片 | **EMU 比例画布** |
| TXT | `encoding_rs` | 首行缩进 + 分章 | 段落流 | 等宽原文 |
| MD | `pulldown-cmark` | 清爽正文 | GFM 全元素 | 等宽源码 |

### 三级标题：多语言代码块横向滚动测试

#### Rust 纯 TLS 核心片段
```rust
fn main() {
    let message = "Hello from pure-Rust TLS 1.2/1.3 running natively on iPad mini 1 (iOS 6.1.3, ARMv7 Cortex-A9)!";
    println!("{}", message);
}
```

#### Objective-C 手势翻页片段
```objc
UISwipeGestureRecognizer *swipeLeft = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(nextChunk)];
swipeLeft.direction = UISwipeGestureRecognizerDirectionLeft;
[targetView addGestureRecognizer:swipeLeft];
```

#### Shell 真机部署示例
```bash
scp -O -P 2222 -o KexAlgorithms=+diffie-hellman-group1-sha1 app.deb root@127.0.0.1:/tmp/app.deb
```

##### 五级标题：任务清单与列表
- [x] 修复设置界面 Grouped Cell 右侧掉色问题
- [x] 移除底部 emoji，改为 CoreGraphics 矢量箭头
- [x] 增加 PPT / PDF / 正文 左右滑动手动翻页
- [x] 修复 `302` 重定向丢失 `Set-Cookie` 导致审批后仍未登录
- [ ] 待真机复测完整上传下载闭环

###### 六级标题：有序列表
1. 点击「云端书库」发起跨设备批准
2. 在已授权手机/电脑浏览器确认
3. 浏览目录、在线下载阅读或上传本地书籍

---

感谢使用 **SkeuoReader**！
"""
with open(os.path.join(OUT, "全特性测试_Markdown手册.md"), "w", encoding="utf-8") as f:
    f.write(md)

# 3. Rich DOCX (headings, bold/italic/underline/color, bullet list, table, embedded PNG!)
docx_path = os.path.join(OUT, "图文报告_Word全格式.docx")
with zipfile.ZipFile(docx_path, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("[Content_Types].xml", '<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Default Extension="png" ContentType="image/png"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>')
    z.writestr("_rels/.rels", '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>')
    z.writestr("word/_rels/document.xml.rels", '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rIdImg1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/chart1.png"/></Relationships>')
    z.writestr("word/media/chart1.png", PNG_IMG)
    z.writestr("word/document.xml", '''<?xml version="1.0" encoding="UTF-8"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
<w:body>
  <w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>2026 年度老设备阅读器研发报告</w:t></w:r></w:p>
  <w:p><w:r><w:t>本报告用于检验 Word (.docx) 的 </w:t></w:r><w:r><w:rPr><w:b/></w:rPr><w:t>加粗文字</w:t></w:r><w:r><w:t>、</w:t></w:r><w:r><w:rPr><w:i/></w:rPr><w:t>斜体文字</w:t></w:r><w:r><w:t>、</w:t></w:r><w:r><w:rPr><w:u w:val="single"/></w:rPr><w:t>下划线</w:t></w:r><w:r><w:t> 与 </w:t></w:r><w:r><w:rPr><w:color w:val="A31C21"/></w:rPr><w:t>绯红色重点标注</w:t></w:r><w:r><w:t>。</w:t></w:r></w:p>
  <w:p><w:pPr><w:pStyle w:val="Heading2"/></w:pPr><w:r><w:t>一、核心架构设计</w:t></w:r></w:p>
  <w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr></w:pPr><w:r><w:t>纯 Rust 核心负责全部 6 类文件解析与 TLS 1.2/1.3 加密传输</w:t></w:r></w:p>
  <w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr></w:pPr><w:r><w:t>原生 UIKit 前台无离屏阴影，保障 A5 双核芯片 60fps 顺滑体验</w:t></w:r></w:p>
  <w:p><w:pPr><w:numPr><w:ilvl w:val="1"/><w:numId w:val="1"/></w:numPr></w:pPr><w:r><w:t>二级缩进列表项：自动适配 iPhone 3.5"/4" 与 iPad 竖横屏</w:t></w:r></w:p>
  <w:p><w:pPr><w:pStyle w:val="Heading2"/></w:pPr><w:r><w:t>二、内嵌插图验证</w:t></w:r></w:p>
  <w:p><w:r><w:drawing><a:blip r:embed="rIdImg1"/></w:drawing></w:r></w:p>
  <w:p><w:pPr><w:pStyle w:val="Heading2"/></w:pPr><w:r><w:t>三、性能与体积对照表</w:t></w:r></w:p>
  <w:tbl>
    <w:tr><w:tc><w:p><w:r><w:t>版本</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>安装包体积</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>依赖项</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>隐私状态</w:t></w:r></w:p></w:tc></w:tr>
    <w:tr><w:tc><w:p><w:r><w:t>公有版</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>~795 KB</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>零 C 依赖</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>CLEAN</w:t></w:r></w:p></w:tc></w:tr>
    <w:tr><w:tc><w:p><w:r><w:t>私有版</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>~1.2 MB</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>纯 Rust TLS</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>含云端授权</w:t></w:r></w:p></w:tc></w:tr>
    <w:tr><w:tc><w:p><w:r><w:t>iOS 兼容</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>iOS 6.0+</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>armv7 A5</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>已真机验证</w:t></w:r></w:p></w:tc></w:tr>
  </w:tbl>
  <w:p><w:pPr><w:pStyle w:val="Heading3"/></w:pPr><w:r><w:t>结论</w:t></w:r></w:p>
  <w:p><w:r><w:t>在「小说」「文档」「原版」三种模式下，本报告均可自适应屏幕大小完成排版与表格展示。</w:t></w:r></w:p>
</w:body></w:document>''')

# 4. Rich XLSX (3 sheets incl. wide 10-col × 40-row scroll test)
xlsx_path = os.path.join(OUT, "多表测试_Excel工作簿.xlsx")
strings = [
    "项目名称", "Q1预算", "Q2预算", "Q3预算", "Q4预算", "年度合计", "同比增幅", "负责人", "状态", "备注",
    "书韵经典", "代理工具", "视频客户端", "文档引擎", "云端同步", "进行中", "已发布", "已完成",
    "林舟", "林羽", "兼容测试", "设备型号", "芯片", "内存", "分辨率", "系统", "iPad mini 1", "iPhone 4S",
    "A5 armv7", "512MB", "768x1024 @1x", "640x960 @2x", "iOS 6.1.3"
]
def si_xml():
    return "".join(f"<si><t>{s}</t></si>" for s in strings)
def sidx(val):
    return strings.index(val)
def col_let(i):
    return chr(ord("A") + i)

s1_rows = [
    f'<row r="1">' + "".join(f'<c r="{col_let(i)}1" t="s"><v>{sidx(strings[i])}</v></c>' for i in range(10)) + '</row>',
    f'<row r="2"><c r="A2" t="s"><v>{sidx("书韵经典")}</v></c><c r="B2"><v>120.5</v></c><c r="C2"><v>185.25</v></c><c r="D2"><v>210</v></c><c r="E2"><v>260.75</v></c><c r="F2"><v>776.5</v></c><c r="G2"><v>0.28</v></c><c r="H2" t="s"><v>{sidx("林舟")}</v></c><c r="I2" t="s"><v>{sidx("进行中")}</v></c><c r="J2" t="s"><v>{sidx("兼容测试")}</v></c></row>',
    f'<row r="3"><c r="A3" t="s"><v>{sidx("代理工具")}</v></c><c r="B3"><v>98</v></c><c r="C3"><v>142</v></c><c r="D3"><v>-12.5</v></c><c r="E3"><v>150</v></c><c r="F3"><v>377.5</v></c><c r="G3"><v>0.15</v></c><c r="H3" t="s"><v>{sidx("林羽")}</v></c><c r="I3" t="s"><v>{sidx("已发布")}</v></c><c r="J3" t="inlineStr"><is><t>含负数与小数</t></is></c></row>',
    f'<row r="4"><c r="A4" t="s"><v>{sidx("视频客户端")}</v></c><c r="B4"><v>210</v></c><c r="C4"><v>260</v></c><c r="D4"><v>305</v></c><c r="E4"><v>390</v></c><c r="F4"><v>1165</v></c><c r="G4"><v>0.42</v></c><c r="H4" t="s"><v>{sidx("林羽")}</v></c><c r="I4" t="s"><v>{sidx("已发布")}</v></c><c r="J4" t="inlineStr"><is><t>60fps 弹幕</t></is></c></row>',
]
s2_rows = [
    f'<row r="1"><c r="A1" t="s"><v>{sidx("设备型号")}</v></c><c r="B1" t="s"><v>{sidx("芯片")}</v></c><c r="C1" t="s"><v>{sidx("内存")}</v></c><c r="D1" t="s"><v>{sidx("分辨率")}</v></c><c r="E1" t="s"><v>{sidx("系统")}</v></c></row>',
    f'<row r="2"><c r="A2" t="s"><v>{sidx("iPad mini 1")}</v></c><c r="B2" t="s"><v>{sidx("A5 armv7")}</v></c><c r="C2" t="s"><v>{sidx("512MB")}</v></c><c r="D2" t="s"><v>{sidx("768x1024 @1x")}</v></c><c r="E2" t="s"><v>{sidx("iOS 6.1.3")}</v></c></row>',
    f'<row r="3"><c r="A3" t="s"><v>{sidx("iPhone 4S")}</v></c><c r="B3" t="s"><v>{sidx("A5 armv7")}</v></c><c r="C3" t="s"><v>{sidx("512MB")}</v></c><c r="D3" t="s"><v>{sidx("640x960 @2x")}</v></c><c r="E3" t="s"><v>{sidx("iOS 6.1.3")}</v></c></row>',
]
s3_rows = ['<row r="1">' + "".join(f'<c r="{col_let(c)}1" t="inlineStr"><is><t>列_{col_let(c)}</t></is></c>' for c in range(10)) + '</row>']
for r in range(2, 42):
    cells = [f'<c r="A{r}" t="inlineStr"><is><t>第 {r-1} 条记录</t></is></c>']
    for c in range(1, 10):
        cells.append(f'<c r="{col_let(c)}{r}"><v>{(r * 13 + c * 7) / 10:.1f}</v></c>')
    s3_rows.append(f'<row r="{r}">' + "".join(cells) + '</row>')

with zipfile.ZipFile(xlsx_path, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("[Content_Types].xml", '<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/worksheets/sheet3.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>')
    z.writestr("_rels/.rels", '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>')
    z.writestr("xl/workbook.xml", '<?xml version="1.0" encoding="UTF-8"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="季度财务汇总" sheetId="1" r:id="rId1"/><sheet name="兼容设备清单" sheetId="2" r:id="rId2"/><sheet name="40行宽表滚测" sheetId="3" r:id="rId3"/></sheets></workbook>')
    z.writestr("xl/_rels/workbook.xml.rels", '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/><Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet3.xml"/><Relationship Id="rId4" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/></Relationships>')
    z.writestr("xl/sharedStrings.xml", f'<?xml version="1.0" encoding="UTF-8"?><sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="{len(strings)}" uniqueCount="{len(strings)}">{si_xml()}</sst>')
    z.writestr("xl/worksheets/sheet1.xml", f'<?xml version="1.0" encoding="UTF-8"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><cols><col min="1" max="1" width="16"/><col min="10" max="10" width="22"/></cols><sheetData>{"".join(s1_rows)}</sheetData></worksheet>')
    z.writestr("xl/worksheets/sheet2.xml", f'<?xml version="1.0" encoding="UTF-8"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>{"".join(s2_rows)}</sheetData></worksheet>')
    z.writestr("xl/worksheets/sheet3.xml", f'<?xml version="1.0" encoding="UTF-8"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>{"".join(s3_rows)}</sheetData></worksheet>')

# 4b. CSV sample
with open(os.path.join(OUT, "示例数据表_CSV.csv"), "w", encoding="utf-8") as f:
    f.write("编号,格式,模式,支持状态,备注\n1,PDF,原版/文档/小说,已通过,CGPDF矢量+lopdf重排\n2,DOCX,小说/文档/原版,已通过,含样式/表格/内嵌图片\n3,XLSX,2D网格/卡片,已通过,多工作表冻结表头\n4,PPTX,比例画布/提纲,已通过,手势左右翻页+备注\n5,TXT,分卷分章,已通过,UTF-8与GBK自动识别\n6,MD,GFM完整排版,已通过,代码块横向滚动\n")

# 5. Rich 5-Slide PPTX (cover, bullets, embedded PNGs, table, summary + notes!)
pptx_path = os.path.join(OUT, "五页演示_PPT全格式.pptx")
with zipfile.ZipFile(pptx_path, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("[Content_Types].xml", '<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Default Extension="png" ContentType="image/png"/></Types>')
    z.writestr("_rels/.rels", '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/></Relationships>')
    z.writestr("ppt/presentation.xml", '<?xml version="1.0" encoding="UTF-8"?><p:presentation xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><p:sldIdLst>' + "".join(f'<p:sldId id="{255+i}" r:id="rId{i}"/>' for i in range(1, 6)) + '</p:sldIdLst><p:sldSz cx="12192000" cy="6858000"/></p:presentation>')
    z.writestr("ppt/_rels/presentation.xml.rels", '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' + "".join(f'<Relationship Id="rId{i}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide{i}.xml"/>' for i in range(1, 6)) + '</Relationships>')
    z.writestr("ppt/media/slide_pic1.png", PNG_IMG)
    z.writestr("ppt/media/slide_pic2.png", PNG_IMG2)

    z.writestr("ppt/slides/slide1.xml", '''<?xml version="1.0" encoding="UTF-8"?><p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="14405C"/></a:solidFill></p:bgPr></p:bg><p:spTree>
<p:sp><p:spPr><a:xfrm><a:off x="0" y="5900000"/><a:ext cx="12192000" cy="958000"/></a:xfrm><a:solidFill><a:srgbClr val="0A263B"/></a:solidFill></p:spPr></p:sp>
<p:sp><p:nvSpPr><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr><p:spPr><a:xfrm><a:off x="800000" y="1800000"/><a:ext cx="10592000" cy="1400000"/></a:xfrm></p:spPr><p:txBody><a:p><a:pPr algn="ctr"/><a:r><a:rPr sz="4800" b="1"><a:solidFill><a:srgbClr val="F7F0E0"/></a:solidFill></a:rPr><a:t>书韵经典 · SkeuoReader</a:t></a:r></a:p></p:txBody></p:sp>
<p:sp><p:spPr><a:xfrm><a:off x="1600000" y="3400000"/><a:ext cx="8992000" cy="900000"/></a:xfrm></p:spPr><p:txBody><a:p><a:pPr algn="ctr"/><a:r><a:rPr sz="2400"><a:solidFill><a:srgbClr val="DEB861"/></a:solidFill></a:rPr><a:t>支持左右滑屏翻页 · 5 页全元素演示文稿</a:t></a:r></a:p></p:txBody></p:sp>
<p:sp><p:spPr><a:xfrm><a:off x="1000000" y="6100000"/><a:ext cx="10192000" cy="500000"/></a:xfrm></p:spPr><p:txBody><a:p><a:pPr algn="ctr"/><a:r><a:rPr sz="1600"><a:solidFill><a:srgbClr val="D8C9A8"/></a:solidFill></a:rPr><a:t>iPad mini 1 (iOS 6.1.3) · 纯 Rust 核心 · 2026</a:t></a:r></a:p></p:txBody></p:sp>
</p:spTree></p:cSld></p:sld>''')
    z.writestr("ppt/slides/_rels/slide1.xml.rels", '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/notesSlide" Target="../notesSlides/notesSlide1.xml"/></Relationships>')
    z.writestr("ppt/notesSlides/notesSlide1.xml", '<?xml version="1.0" encoding="UTF-8"?><p:notes xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><p:cSld><p:spTree><p:sp><p:txBody><a:p><a:r><a:t>封面备注：向左滑动屏幕即可进入第 2 页；轻点屏幕两侧 20% 也可快速翻页。</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld></p:notes>')

    z.writestr("ppt/slides/slide2.xml", '''<?xml version="1.0" encoding="UTF-8"?><p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="F7F0E0"/></a:solidFill></p:bgPr></p:bg><p:spTree>
<p:sp><p:nvSpPr><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr><p:spPr><a:xfrm><a:off x="800000" y="600000"/><a:ext cx="10500000" cy="950000"/></a:xfrm></p:spPr><p:txBody><a:p><a:r><a:rPr sz="3400" b="1"><a:solidFill><a:srgbClr val="14405C"/></a:solidFill></a:rPr><a:t>第 2 页 · 六大格式与三种模式</a:t></a:r></a:p></p:txBody></p:sp>
<p:sp><p:spPr><a:xfrm><a:off x="900000" y="1900000"/><a:ext cx="10200000" cy="3900000"/></a:xfrm></p:spPr><p:txBody>
<a:p><a:r><a:rPr sz="2400"><a:solidFill><a:srgbClr val="1A2B3D"/></a:solidFill></a:rPr><a:t>• 小说风格：宽行距、首行缩进、适合长篇沉浸阅读</a:t></a:r></a:p>
<a:p><a:r><a:rPr sz="2400"><a:solidFill><a:srgbClr val="1A2B3D"/></a:solidFill></a:rPr><a:t>• 文档风格：层级标题、代码块、引用块、自适应表格</a:t></a:r></a:p>
<a:p><a:r><a:rPr sz="2400"><a:solidFill><a:srgbClr val="1A2B3D"/></a:solidFill></a:rPr><a:t>• 原版风格：PDF 矢量、Excel 2D 网格、PPT 比例画布</a:t></a:r></a:p>
</p:txBody></p:sp>
</p:spTree></p:cSld></p:sld>''')

    z.writestr("ppt/slides/slide3.xml", '''<?xml version="1.0" encoding="UTF-8"?><p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="FFFBF2"/></a:solidFill></p:bgPr></p:bg><p:spTree>
<p:sp><p:nvSpPr><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr><p:spPr><a:xfrm><a:off x="800000" y="500000"/><a:ext cx="10500000" cy="900000"/></a:xfrm></p:spPr><p:txBody><a:p><a:r><a:rPr sz="3200" b="1"><a:solidFill><a:srgbClr val="14405C"/></a:solidFill></a:rPr><a:t>第 3 页 · 内嵌双图混排测试</a:t></a:r></a:p></p:txBody></p:sp>
<p:pic><p:blipFill><a:blip r:embed="rIdImg1"/></p:blipFill><p:spPr><a:xfrm><a:off x="900000" y="1800000"/><a:ext cx="4800000" cy="2800000"/></a:xfrm></p:spPr></p:pic>
<p:pic><p:blipFill><a:blip r:embed="rIdImg2"/></p:blipFill><p:spPr><a:xfrm><a:off x="6400000" y="1800000"/><a:ext cx="4800000" cy="2800000"/></a:xfrm></p:spPr></p:pic>
<p:sp><p:spPr><a:xfrm><a:off x="900000" y="4900000"/><a:ext cx="10300000" cy="900000"/></a:xfrm></p:spPr><p:txBody><a:p><a:pPr algn="ctr"/><a:r><a:rPr sz="2000"><a:solidFill><a:srgbClr val="555555"/></a:solidFill></a:rPr><a:t>左：孔雀蓝配古铜图示 · 右：绯红配象牙棉纸图示</a:t></a:r></a:p></p:txBody></p:sp>
</p:spTree></p:cSld></p:sld>''')
    z.writestr("ppt/slides/_rels/slide3.xml.rels", '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rIdImg1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/slide_pic1.png"/><Relationship Id="rIdImg2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/slide_pic2.png"/></Relationships>')

    z.writestr("ppt/slides/slide4.xml", '''<?xml version="1.0" encoding="UTF-8"?><p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="F2ECE0"/></a:solidFill></p:bgPr></p:bg><p:spTree>
<p:sp><p:nvSpPr><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr><p:spPr><a:xfrm><a:off x="800000" y="550000"/><a:ext cx="10500000" cy="900000"/></a:xfrm></p:spPr><p:txBody><a:p><a:r><a:rPr sz="3200" b="1"><a:solidFill><a:srgbClr val="14405C"/></a:solidFill></a:rPr><a:t>第 4 页 · 幻灯片内置表格</a:t></a:r></a:p></p:txBody></p:sp>
<p:graphicFrame><p:xfrm><a:off x="900000" y="1850000"/><a:ext cx="10300000" cy="3400000"/></p:xfrm><a:graphic><a:graphicData><a:tbl>
  <a:tr><a:tc><a:txBody><a:p><a:r><a:t>应用名称</a:t></a:r></a:p></a:txBody></a:tc><a:tc><a:txBody><a:p><a:r><a:t>核心架构</a:t></a:r></a:p></a:txBody></a:tc><a:tc><a:txBody><a:p><a:r><a:t>后台策略</a:t></a:r></a:p></a:txBody></a:tc></a:tr>
  <a:tr><a:tc><a:txBody><a:p><a:r><a:t>SkeuoProxy</a:t></a:r></a:p></a:txBody></a:tc><a:tc><a:txBody><a:p><a:r><a:t>LaunchDaemon 常驻</a:t></a:r></a:p></a:txBody></a:tc><a:tc><a:txBody><a:p><a:r><a:t>保障全局代理不断网</a:t></a:r></a:p></a:txBody></a:tc></a:tr>
  <a:tr><a:tc><a:txBody><a:p><a:r><a:t>SkeuoBili</a:t></a:r></a:p></a:txBody></a:tc><a:tc><a:txBody><a:p><a:r><a:t>--watch-parent</a:t></a:r></a:p></a:txBody></a:tc><a:tc><a:txBody><a:p><a:r><a:t>App 退出 2 秒自动结束</a:t></a:r></a:p></a:txBody></a:tc></a:tr>
  <a:tr><a:tc><a:txBody><a:p><a:r><a:t>SkeuoReader</a:t></a:r></a:p></a:txBody></a:tc><a:tc><a:txBody><a:p><a:r><a:t>--watch-parent + trim</a:t></a:r></a:p></a:txBody></a:tc><a:tc><a:txBody><a:p><a:r><a:t>后台关端口省电，杀进程退出</a:t></a:r></a:p></a:txBody></a:tc></a:tr>
</a:tbl></a:graphicData></a:graphic></p:graphicFrame>
</p:spTree></p:cSld></p:sld>''')

    z.writestr("ppt/slides/slide5.xml", '''<?xml version="1.0" encoding="UTF-8"?><p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="9E1F24"/></a:solidFill></p:bgPr></p:bg><p:spTree>
<p:sp><p:nvSpPr><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr><p:spPr><a:xfrm><a:off x="900000" y="2200000"/><a:ext cx="10400000" cy="1400000"/></a:xfrm></p:spPr><p:txBody><a:p><a:pPr algn="ctr"/><a:r><a:rPr sz="4600" b="1"><a:solidFill><a:srgbClr val="F7F0E0"/></a:solidFill></a:rPr><a:t>感谢阅读 · Thanks!</a:t></a:r></a:p></p:txBody></p:sp>
<p:sp><p:spPr><a:xfrm><a:off x="1600000" y="3850000"/><a:ext cx="8992000" cy="800000"/></a:xfrm></p:spPr><p:txBody><a:p><a:pPr algn="ctr"/><a:r><a:rPr sz="2200"><a:solidFill><a:srgbClr val="DEB861"/></a:solidFill></a:rPr><a:t>向右滑动即可回看上一页</a:t></a:r></a:p></p:txBody></p:sp>
</p:spTree></p:cSld></p:sld>''')

# 6. Rich 3-page Vector PDF
def make_pdf(path):
    objs = []
    def add(b):
        objs.append(b)
        return len(objs)
    add(b"<< /Type /Catalog /Pages 2 0 R >>")
    add(b"<< /Type /Pages /Kids [3 0 R 5 0 R 7 0 R] /Count 3 >>")
    c1 = (b"0.08 0.25 0.36 rg 40 680 532 72 re f "
          b"0.97 0.94 0.88 rg BT /F1 26 Tf 60 706 Td (SkeuoReader PDF Showcase) Tj ET "
          b"0.10 0.17 0.24 rg BT /F1 14 Tf 50 630 Td (Page 1: Vector Shapes, Margins & Reflow Test) Tj "
          b"0 -28 Td /F1 12 Tf (Toggle Smart Margin Crop in the Aa panel to trim outer whitespace.) Tj "
          b"0 -22 Td (Swipe left or right to flip between pages on iPad mini 1 / iPhone.) Tj "
          b"0 -22 Td (Pinch to zoom up to 4x with crisp CoreGraphics vector resolution.) Tj ET "
          b"0.67 0.52 0.22 RG 2 w 50 510 512 2 re S")
    add(b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 9 0 R >> >> /Contents 4 0 R >>")
    add(b"<< /Length %d >>\nstream\n%s\nendstream" % (len(c1), c1))
    c2 = (b"0.64 0.11 0.13 rg 50 700 10 40 re f "
          b"0.10 0.17 0.24 rg BT /F1 20 Tf 72 712 Td (Page 2: Multi-Paragraph Layout) Tj "
          b"0 -48 Td /F1 12 Tf (Paragraph 1: Pure-Rust lopdf extracts text directly on-device without C deps.) Tj "
          b"0 -26 Td (Paragraph 2: Switch between Novel, Document, and Original modes at any time.) Tj "
          b"0 -26 Td (Paragraph 3: Bookmarks save both page index and scroll offset persistently.) Tj ET")
    add(b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 9 0 R >> >> /Contents 6 0 R >>")
    add(b"<< /Length %d >>\nstream\n%s\nendstream" % (len(c2), c2))
    c3 = (b"0.15 0.50 0.28 rg 50 700 512 44 re f "
          b"1 1 1 rg BT /F1 20 Tf 68 714 Td (Page 3: End of Vector PDF Test) Tj ET "
          b"0.10 0.17 0.24 rg BT /F1 13 Tf 50 640 Td (Tested natively on A5 ARMv7 iPad2,5 running iOS 6.1.3.) Tj ET")
    add(b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 9 0 R >> >> /Contents 8 0 R >>")
    add(b"<< /Length %d >>\nstream\n%s\nendstream" % (len(c3), c3))
    add(b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
    buf = bytearray(b"%PDF-1.4\n")
    offs = [0]
    for i, o in enumerate(objs, 1):
        offs.append(len(buf))
        buf += (f"{i} 0 obj\n".encode() + o + b"\nendobj\n")
    xref_off = len(buf)
    buf += f"xref\n0 {len(objs)+1}\n0000000000 65535 f \n".encode()
    for off in offs[1:]:
        buf += f"{off:010d} 00000 n \n".encode()
    buf += f"trailer\n<< /Size {len(objs)+1} /Root 1 0 R >>\nstartxref\n{xref_off}\n%%EOF\n".encode()
    with open(path, "wb") as f:
        f.write(buf)

make_pdf(os.path.join(OUT, "三页矢量_PDF全元素.pdf"))
print("Generated RICH sample pack in", OUT)
for n in sorted(os.listdir(OUT)):
    print(" ", n, os.path.getsize(os.path.join(OUT, n)), "B")

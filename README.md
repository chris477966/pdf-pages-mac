# PDF Trim

在 Apple Silicon Mac 本机整理 PDF 页面，支持 Word 与 PDF 双向转换。使用 SwiftUI、PDFKit、Vision 和系统自带的 libarchive，不需要账号、浏览器、本地服务或安装 Microsoft Word。

## 使用

1. 按 ⌘O 打开本机 PDF。点击缩略图进入单页预览，左右箭头翻页，⌘− 和 ⌘= 缩放，⌘0 适合窗口，Esc 返回。
2. 点击独立勾选框标记要删除的页面。也可以输入 `2, 4-6` 后点击「批量勾选」。页码从 1 开始，以文件顺序为准。
3. 核对待删除页数和保留页数，按 ⌘S 导出到新文件。至少保留一页。

## Word 与 PDF 互转

在首页或页面列表选择转换方向，选择文件和输出位置。转换只写入新文件。在页面列表中导出 Word 时，会跳过标为待删除的页。

- **Word 转 PDF** 支持 DOCX 和旧版 DOC。使用 macOS 文档导入与 TextKit 重新排版，支持普通正文和分页，并为常见 DOCX 嵌入图片补充处理。复杂表格、浮动对象、字体、页眉页脚、批注及旧版 DOC 图片可能改变或缺失。
- **PDF 转 Word · 可编辑文字** 按行写入 DOCX。无文字层的页使用系统 Vision 进行中英文 OCR，空白或无法识别的页可能没有文字。请核对数字和阅读顺序，特别是混排与多栏内容。不会重建图片、表格或原始样式。
- **PDF 转 Word · 保留原貌** 将每页缩放为图片放入 A4 DOCX，文字不可直接编辑。图片是有损压缩的，文件可能较大。超大文件可先分段处理。

## 构建与测试

使用 macOS 14 或更高版本及已安装的 Swift 命令行工具。本机验证使用 macOS 27 和 macOS 26.5 SDK。构建脚本优先使用该兼容 SDK，否则使用 xcrun 默认 SDK。

```sh
./build.sh test
open "build/PDF Trim.app"
```

测试动态生成六页样本，检查页码解析、原件保护、输出顺序、两种 DOCX 模式及 PDF 往返页数，并在 build 下渲染三个界面。构建产物使用本地临时签名，未进行 Apple 公证。

## 隐私与限制

应用沙盒只声明用户所选文件读写权限，无客户端或服务端网络权限。请使用本地非同步目录，其他程序和操作系统的云同步不受应用控制。自动检查无法识别所有同步目录。不支持加密 PDF。签名、交互表单及复杂书签可能因重写文件而失效。删页不等于安全清除元数据或机密信息。

## 来源

文件选择及删页逻辑改编自 [Acroromi](https://github.com/romizone/acroromi)，见 NOTICE.txt。首页与卡片光效参考 [React Bits Aurora](https://reactbits.dev/backgrounds/aurora) 和 [Spotlight Card](https://reactbits.dev/components/spotlight-card)，使用 SwiftUI 实现，无远程资源。

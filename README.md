# PDF Trim

在 Apple Silicon Mac 本机预览、勾选并删除 PDF 页面。使用 SwiftUI 和 PDFKit，不需要账号、浏览器、本地服务或第三方运行库。

## 使用

1. 按 ⌘O 打开本机 PDF。点击缩略图进入单页预览，左右箭头翻页，⌘− 和 ⌘= 缩放，⌘0 适合窗口，Esc 返回。
2. 点击独立勾选框标记要删除的页面。也可以输入 `2, 4-6` 后点击「批量勾选」。页码从 1 开始，以文件顺序为准。
3. 核对待删除页数和保留页数，按 ⌘S 导出到新文件。至少保留一页。

## 构建与测试

使用 macOS 14 或更高版本及已安装的 Swift 命令行工具。本机验证使用 macOS 27 和 macOS 26.5 SDK。构建脚本优先使用该兼容 SDK，否则使用 xcrun 默认 SDK。

```sh
./build.sh test
open "build/PDF Trim.app"
```

测试动态生成六页样本，检查页码解析、原件保护、输出顺序和页数，并在 build 下渲染三个界面。构建产物使用本地临时签名，未进行 Apple 公证。

## 隐私与限制

应用沙盒只声明用户所选文件读写权限，无客户端或服务端网络权限。请使用本地非同步目录，其他程序和操作系统的云同步不受应用控制。自动检查无法识别所有同步目录。不支持加密 PDF。签名、交互表单及复杂书签可能因重写文件而失效。删页不等于安全清除元数据或机密信息。

## 来源

文件选择及删页逻辑改编自 [Acroromi](https://github.com/romizone/acroromi)，见 NOTICE.txt。首页与卡片光效参考 [React Bits Aurora](https://reactbits.dev/backgrounds/aurora) 和 [Spotlight Card](https://reactbits.dev/components/spotlight-card)，使用 SwiftUI 实现，无远程资源。

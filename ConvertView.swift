import SwiftUI
import UniformTypeIdentifiers

struct ConversionSheet:View {
    let job:ConversionJob
    @Environment(\.dismiss) var dismiss
    @State private var images=false
    @State private var busy=false
    @State private var failure=""
    @State private var saved:URL?
    var body:some View {
        VStack(alignment:.leading,spacing:18) {
            Label(job.format.rawValue,systemImage:"arrow.left.arrow.right").font(.title2.bold())
            Text(job.input.lastPathComponent).lineLimit(1).truncationMode(.middle)
            if let saved {
                Label("已保存新文件",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                Text(saved.path).textSelection(.enabled)
            } else {
                if job.format == .word {
                    Picker("输出模式",selection:$images) {
                        Text("可编辑文字").tag(false)
                        Text("保留原貌").tag(true)
                    }.pickerStyle(.segmented).disabled(busy)
                    Text(images ? "将每页作为一张图片插入 DOCX，文字无法直接编辑。" : "提取正文，无文字层的页面使用本机 OCR。图片和表格布局不会保留，请核对识别结果。")
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    if !job.omit.isEmpty { Text("跳过已勾选的 \(job.omit.count) 页").foregroundStyle(.pink) }
                } else {
                    Text("按文档纸张尺寸重新排版。复杂表格、浮动图片、字体及页眉页脚可能与原件不同，请核对导出结果。").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                if !failure.isEmpty {Text(failure).foregroundStyle(.pink).fixedSize(horizontal:false,vertical:true)}
            }
            Divider()
            HStack {
                if busy {
                    ProgressView().controlSize(.small)
                    Text("正在本机转换…")
                } else if saved != nil {
                    Spacer()
                    Button("完成"){dismiss()}.keyboardShortcut(.defaultAction)
                } else {
                    Text("原件保持不变").foregroundStyle(.secondary)
                    Spacer()
                    Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
                    Button("转换并另存…",action:save).keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                }
            }
        }.padding(26).frame(width:460).background(ink).tint(violet).interactiveDismissDisabled(busy)
    }
    func save() {
        let panel=NSSavePanel()
        let pdf=job.format == .pdf
        panel.allowedContentTypes=pdf ? [.pdf]:[UTType(filenameExtension:"docx")!]
        panel.nameFieldStringValue=job.input.deletingPathExtension().lastPathComponent+(pdf ? "-转换.pdf":images ? "-原貌.docx":"-文字.docx")
        guard panel.runModal() == .OK,let url=panel.url else {return}
        failure=""
        busy=true
        let job=self.job, images=self.images
        Task {
            do {
                try await Task.detached(priority:.userInitiated){ try job.run(to:url,images:images) }.value
                saved=url
            } catch {failure=error.localizedDescription}
            busy=false
        }
    }
}

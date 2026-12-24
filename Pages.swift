import SwiftUI
import PDFKit

struct Problem: LocalizedError {
    let text: String
    init(_ text: String) { self.text = text }
    var errorDescription: String? { text }
}

func checkDisk(_ url: URL) throws {
    let path = url.resolvingSymlinksInPath()
    guard path.isFileURL, !path.path.contains("/Library/CloudStorage/"),
          !path.path.contains("/Library/Mobile Documents/"),
          try path.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal == true,
          !FileManager.default.isUbiquitousItem(at: path)
    else { throw Problem("请选择本机磁盘上的非同步目录。") }
}

func parse(_ text: String, count: Int) throws -> Set<Int> {
    var result = Set<Int>()
    for part in text.replacingOccurrences(of:"，",with:",").components(separatedBy:",") {
        let ends = part.components(separatedBy:"-").map { $0.trimmingCharacters(in:.whitespaces) }
        guard ends.count <= 2, let a = Int(ends[0]), let b = Int(ends.last!),
              a > 0, a <= b, b <= count else { throw Problem("请输入 1 到 \(count) 之间的页码，例如 2, 4-6。") }
        result.formUnion((a-1)..<b)
    }
    return result
}

struct Source {
    let bytes: Data
    let doc: PDFDocument
    let url: URL
    init(_ file: URL) throws {
        try checkDisk(file)
        let data = try Data(contentsOf: file)
        guard let pdf = PDFDocument(data:data), !pdf.isEncrypted, pdf.pageCount > 0,
              pdf.allowsDocumentAssembly || pdf.allowsDocumentChanges else {
            throw Problem("无法编辑此文件。请选择未加密且允许整理页面的有效 PDF。")
        }
        bytes = data; doc = pdf; url = file
    }
    func save(_ selected: Set<Int>, to out: URL) throws {
        guard !selected.isEmpty, selected.count < doc.pageCount,
              let copy = PDFDocument(data:bytes) else {throw Problem("请至少保留一页。")}
        guard out.resolvingSymlinksInPath() != url.resolvingSymlinksInPath(),
              !FileManager.default.fileExists(atPath:out.path) else {throw Problem("为保护已有文件，请使用新的文件名。")}
        try checkDisk(out.deletingLastPathComponent())
        for page in selected.sorted(by: >) { PDFDocumentManager.deletePage(copy, at:page) }
        guard let data = copy.dataRepresentation(),
              PDFDocument(data:data)?.pageCount == doc.pageCount - selected.count else {throw Problem("导出页数校验失败。")}
        try data.write(to:out, options:.withoutOverwriting)
    }
}

struct Editor: View {
    @State var source: Source?
    @State var selected = Set<Int>()
    @State var ranges = ""
    @State var message = ""
    @State var showing = false
    func report(_ s:String) { message=s; showing=true }
    func load() {
        guard let url = PDFDocumentManager.openPanel() else {return}
        do { source = try Source(url); selected=[]; ranges="" }
        catch { report(error.localizedDescription) }
    }
    func add(_ count:Int) {
        do { selected.formUnion(try parse(ranges,count:count)); ranges="" }
        catch { report(error.localizedDescription) }
    }
    func export(_ item:Source) {
        let name = item.url.deletingPathExtension().lastPathComponent + "-已删页.pdf"
        guard let url = PDFDocumentManager.savePanel(defaultName:name) else {return}
        do {
            try item.save(selected,to:url)
            report("已保存 \(item.doc.pageCount-selected.count) 页，原件未改动。\n\(url.path)")
        } catch { report(error.localizedDescription) }
    }
    var body: some View {
        VStack(spacing:0) {
            if let item = source {
                let count = item.doc.pageCount
                HStack {
                    Button("换一个 PDF",action:load).keyboardShortcut("o")
                    Text(item.url.lastPathComponent).font(.headline).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text("共 \(count) 页").foregroundStyle(.secondary)
                }.padding()
                Divider()
                HStack {
                    Text("点击要删除的页面，或输入页码")
                    TextField("例如 2, 4-6",text:$ranges).frame(width:150).onSubmit { add(count) }
                    Button("加入选择") { add(count) }.disabled(ranges.isEmpty)
                    Spacer()
                    Button("清空选择") { selected=[];ranges="" }
                }.padding()
                ScrollView { PageGridContent(document:item.doc,selectedPages:$selected) }
                    .id(ObjectIdentifier(item.doc)).background(Color.secondary.opacity(0.07))
                Divider()
                HStack {
                    Label("删除 \(selected.count) 页",systemImage:"trash").foregroundStyle(.red)
                    Text("·   保留 \(count-selected.count) 页").bold()
                    Spacer()
                    if !ranges.isEmpty { Text("请先加入选择").foregroundStyle(.secondary) }
                    else if count == selected.count {Text("至少保留一页")}
                    Button("导出副本…") {export(item)}.buttonStyle(.borderedProminent)
                        .keyboardShortcut("s").disabled(selected.isEmpty || count == selected.count || !ranges.isEmpty)
                }.padding().controlSize(.large)
            } else {
                Spacer()
                Image(systemName:"doc.on.doc.fill").font(.system(size:56)).foregroundStyle(.teal)
                Text("PDF 删页").font(.largeTitle.bold()).padding(.top,16)
                Text("点选缩略图或输入页码，删除后另存为新文件。").foregroundStyle(.secondary).padding(.top,6)
                Button(action:load) { Label("打开 PDF…",systemImage:"folder").frame(width:150) }
                    .keyboardShortcut("o").controlSize(.large).buttonStyle(.borderedProminent).padding(.top,26)
                Spacer()
                Label("本机离线处理   ·   请使用非同步文件夹",systemImage:"lock.fill").foregroundStyle(.secondary).padding()
            }
        }.frame(minWidth:760,minHeight:490).tint(.teal)
        .alert("PDF 删页",isPresented:$showing) { Button("好") {} } message: { Text(message) }
    }
}
#if !TEST
@main struct LocalPages: App {
    var body: some Scene {
        Window("PDF 删页",id:"editor") { Editor() }.defaultSize(width:920,height:650)
    }
}
#endif

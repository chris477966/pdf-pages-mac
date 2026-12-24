import SwiftUI
import UniformTypeIdentifiers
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
    @State var conversion:ConversionJob?
    func choose(_ format:Format) {
        let panel=NSOpenPanel()
        panel.title=format.rawValue
        panel.allowedContentTypes=format == .pdf ? ["doc","docx"].compactMap{UTType(filenameExtension:$0)}:[.pdf]
        panel.message="选择本机非同步目录中的文件"
        guard panel.runModal() == .OK,let url=panel.url else {return}
        conversion=ConversionJob(format:format,input:url,snapshot:nil,omit:[])
    }
    @State var reading=false
    @State var index=0
    @Environment(\.accessibilityReduceMotion) var reduced
    var body:some View {
        ZStack {
            ink
            if let item=source {
                library(item).opacity(reading ? 0:1).disabled(reading).accessibilityHidden(reading)
                if reading {
                    Reader(doc:item.doc,index:$index,selected:$selected) {reading=false}
                        .transition(reduced ? .identity:.scale(scale:0.97).combined(with:.opacity))
                }
            } else { Landing(open:load,choose:choose) }
        }.frame(minWidth:800,minHeight:530)
        .animation(reduced ? nil:.easeOut(duration:0.19),value:reading)
        .preferredColorScheme(.dark).environment(\.colorScheme,.dark).foregroundStyle(.white).tint(violet)
        .sheet(item:$conversion){ job in ConversionSheet(job:job) }
        .alert("PDF Trim",isPresented:$showing) { Button("好") {} } message: { Text(message) }
    }
    func library(_ item:Source)->some View {
        let count=item.doc.pageCount
        return VStack(spacing:0) {
            HStack(spacing:12) {
                Image(systemName:"doc.text.fill").font(.title2).foregroundStyle(violet)
                Text(item.url.lastPathComponent).font(.title3.bold()).lineLimit(1).truncationMode(.middle)
                Text("\(count) 页").foregroundStyle(.secondary)
                Spacer()
                Button("PDF 转 Word") {conversion=ConversionJob(format:.word,input:item.url,snapshot:item.bytes,omit:selected)}
                    .disabled(selected.count==count || !ranges.isEmpty)
                Button("Word 转 PDF") {choose(.pdf)}
                Button("更换文件",action:load).keyboardShortcut("o")
            }.padding(20)
            Divider()
            HStack {
                Label("点击缩略图预览，勾选要删除的页",systemImage:"plus.magnifyingglass").foregroundStyle(.secondary)
                Spacer()
                TextField("页码，如 2, 4-6",text:$ranges).frame(width:144).onSubmit {add(count)}
                Button("批量勾选"){add(count)}.disabled(ranges.isEmpty)
                Button("清空"){selected=[];ranges=""}.disabled(selected.isEmpty && ranges.isEmpty)
            }.padding(.horizontal,20).padding(.vertical,14)
            ScrollView {
                LazyVGrid(columns:[GridItem(.adaptive(minimum:172,maximum:232),spacing:16)],spacing:16) {
                    ForEach(0..<count,id:\.self) { i in
                        if let page=item.doc.page(at:i) {
                            Tile(page:page,index:i,selected:$selected) {index=i;reading=true}
                        }
                    }
                }.padding(.horizontal,20).padding(.vertical,8)
            }.id(ObjectIdentifier(item.doc))
            Divider()
            HStack(spacing:16) {
                Label("待删除 \(selected.count) 页",systemImage:"trash").foregroundStyle(selected.isEmpty ? Color.gray:Color.pink)
                Text("保留 \(count-selected.count) 页").bold()
                Spacer()
                if !ranges.isEmpty { Text("请先批量勾选") }
                else if count == selected.count {Text("至少保留一页")}
                else { Text("原件保持不变").foregroundStyle(.secondary) }
                Button("导出副本…") {export(item)}.buttonStyle(.borderedProminent)
                    .keyboardShortcut("s").disabled(selected.isEmpty || count == selected.count || !ranges.isEmpty)
            }.padding(18).background(.white.opacity(0.04))
        }.controlSize(.large)
    }
}

struct Landing:View {
    let open:()->Void
    let choose:(Format)->Void
    @State var drift=false
    @State var hover=false
    @Environment(\.accessibilityReduceMotion) var reduced
    var body:some View {
        ZStack {
            GeometryReader { g in
                ForEach(0..<3,id:\.self) { n in
                    let hue = [Color.indigo,violet,Color.cyan][n]
                    Ellipse().fill(EllipticalGradient(colors:[hue.opacity(0.48),hue.opacity(0.16),hue.opacity(0)],center:.center,startRadiusFraction:0,endRadiusFraction:0.5))
                        .frame(width:g.size.width*0.94,height:g.size.height*0.85)
                        .rotationEffect(.degrees(n==1 ? -20:20))
                        .position(x:g.size.width*(0.2+CGFloat(n)*0.30)+(drift ? 54:-54),y:drift ? -30:0)
                }
            }.clipped().allowsHitTesting(false)
            VStack(spacing:0) {
                Spacer()
                ZStack {
                    ForEach(-1...1,id:\.self) { n in
                        RoundedRectangle(cornerRadius:13).fill(n==0 ? Color.white:violet.opacity(0.62))
                            .frame(width:72,height:92)
                            .overlay {
                                if n==0 {Image(systemName:"water.waves").font(.system(size:36)).foregroundStyle(violet)}
                            }
                            .rotationEffect(.degrees(Double(n)*(hover ? 24:16)))
                            .offset(x:CGFloat(n)*(hover ? 44:32),y:n==0 ? -8:0).zIndex(n==0 ? 2:0)
                    }
                }.padding(.bottom,30)
                Text("PDF Trim").tracking(0.5).font(.system(size:40,weight:.bold,design:.rounded))
                Text("预览、整理 PDF 页面，或在 Word 与 PDF 之间转换。").font(.title3).foregroundStyle(.secondary).padding(.top,12)
                Button(action:open) {
                    HStack(spacing:12) {
                        Image(systemName:"folder")
                        Text("打开 PDF").bold()
                        Text("⌘ O").font(.caption).padding(4).background(.white.opacity(0.17),in:RoundedRectangle(cornerRadius:5))
                    }.padding(.horizontal,24).frame(height:46)
                        .background(LinearGradient(colors:[violet,.indigo],startPoint:.leading,endPoint:.trailing),in:Capsule())
                        .shadow(color:violet.opacity(hover ? 0.6:0.3),radius:hover ? 20:10,y:5)
                }.buttonStyle(.plain).keyboardShortcut("o").onHover{hover=$0}.padding(.top,30)
                HStack(spacing:14) {
                    ForEach([Format.pdf,.word]) { mode in
                        Button {choose(mode)} label:{
                            Label(mode.rawValue,systemImage:mode == .pdf ? "doc.richtext":"doc.text")
                                .font(.body.weight(.medium)).frame(width:148,height:38)
                                .background(.white.opacity(0.075),in:Capsule())
                                .overlay(Capsule().stroke(.white.opacity(0.14)))
                        }.buttonStyle(.plain)
                    }
                }.padding(.top,18)
                Spacer()
                Label("离线处理   ·   请使用本机非同步文件夹",systemImage:"lock.shield").foregroundStyle(.secondary).padding(24)
            }.animation(reduced ? nil:.spring(duration:0.32),value:hover)
        }.onAppear { if !reduced {withAnimation(.easeInOut(duration:6).repeatForever(autoreverses:true)){drift=true}} }
    }
}
#if !TEST
@main struct LocalPages: App {
    var body: some Scene {
        Window("PDF Trim",id:"editor") { Editor() }.defaultSize(width:980,height:720)
    }
}
#endif

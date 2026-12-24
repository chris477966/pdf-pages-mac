import Foundation
import PDFKit
import AppKit

struct PDFDocumentManager {

    static func openPanel() -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = "打开 PDF"
        panel.message = "请选择已下载到本机的 PDF，避免使用同步文件夹"
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func savePanel(defaultName: String = "Untitled.pdf") -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = defaultName
        panel.title = "保存删页副本"
        return panel.runModal() == .OK ? panel.url : nil
    }
    static func deletePage(_ document: PDFDocument, at index: Int) {
        // FIX: Guard against negative index
        guard index >= 0, index < document.pageCount else { return }
        document.removePage(at: index)
    }
}
import SwiftUI

let violet = Color(red:0.58,green:0.46,blue:1)
let ink = Color(red:0.052,green:0.049,blue:0.078)

struct Mark: View {
    let index:Int
    @Binding var selected:Set<Int>
    var body:some View {
        let marked = selected.contains(index)
        Button {
            if marked {selected.remove(index)} else {selected.insert(index)}
        } label:{
            HStack(spacing:6) {
                Image(systemName:marked ? "checkmark.square.fill":"square").font(.system(size:16))
                Text(marked ? "待删除":"勾选").font(.callout)
            }.foregroundStyle(marked ? Color.pink : Color.white.opacity(0.85))
                .frame(minWidth:66,minHeight:30).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("第 \(index+1) 页，" + (marked ? "取消删除":"勾选删除"))
    }
}

struct Tile: View {
    let page:PDFPage
    let index:Int
    @Binding var selected:Set<Int>
    let open:()->Void
    @State private var point:CGPoint?
    @State private var thumb:NSImage?
    @Environment(\.accessibilityReduceMotion) var reduced
    var body:some View {
        let marked = selected.contains(index)
        let shape = RoundedRectangle(cornerRadius:16,style:.continuous)
        VStack(spacing:6) {
            Button(action:open) {
                ZStack {
                    if let thumb {
                        Image(nsImage:thumb).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius:4))
                            .shadow(color:.black.opacity(0.32),radius:6,y:4)
                    }
                    if point != nil {
                        Label("放大查看",systemImage:"plus.magnifyingglass").font(.callout.bold())
                            .padding(9).background(.black.opacity(0.78),in:Capsule())
                            .transition(.opacity)
                    }
                }.frame(maxWidth:.infinity).frame(height:184).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("预览第 \(index+1) 页")
            HStack {
                Text("第 \(index+1) 页").font(.callout.weight(.medium)).monospacedDigit()
                Spacer()
                Mark(index:index,selected:$selected)
            }
        }.padding(.horizontal,14).padding(.top,16).padding(.bottom,7)
        .background(marked ? Color.pink.opacity(0.13) : Color.white.opacity(0.052),in:shape)
        .background {
            GeometryReader { g in
                if let p=point {
                    RadialGradient(colors:[violet.opacity(0.5),.clear],center:UnitPoint(x:p.x/g.size.width,y:p.y/g.size.height),startRadius:0,endRadius:170)
                }
            }.clipShape(shape)
        }
        .overlay(shape.stroke(marked ? Color.pink : point != nil ? violet : .white.opacity(0.12),lineWidth:marked ? 1.6:1).allowsHitTesting(false))
        .onContinuousHover { phase in
            if case .active(let p) = phase {point=p} else {point=nil}
        }
        .offset(y:point == nil || reduced ? 0:-3)
        .animation(reduced ? nil:.easeOut(duration:0.17),value:point != nil)
        .task { if thumb == nil {thumb=page.thumbnail(of:CGSize(width:400,height:460),for:.cropBox)} }
    }
}

struct Paper: NSViewRepresentable {
    let page:PDFPage
    class Surface:NSView {
        var page:PDFPage? {didSet { needsDisplay=true }}
        override func draw(_ dirtyRect:NSRect) {
            guard let page,let ctx=NSGraphicsContext.current?.cgContext else {return}
            NSColor.white.setFill(); bounds.fill()
            let box=page.bounds(for:.cropBox)
            ctx.saveGState()
            ctx.scaleBy(x:bounds.width/max(1,box.width),y:bounds.height/max(1,box.height))
            ctx.translateBy(x:-box.minX,y:-box.minY)
            page.draw(with:.cropBox,to:ctx)
            ctx.restoreGState()
        }
    }
    func makeNSView(context:Context)->Surface {Surface()}
    func updateNSView(_ v:Surface,context:Context) {v.page=page}
}

struct Reader:View {
    let doc:PDFDocument
    @Binding var index:Int
    @Binding var selected:Set<Int>
    let close:()->Void
    @State var zoom:CGFloat=1
    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:14) {
                Button(action:close) {Label("返回缩略图",systemImage:"chevron.left")}.keyboardShortcut(.cancelAction)
                Spacer()
                Button {index-=1} label:{Image(systemName:"chevron.left")}.disabled(index==0).keyboardShortcut(.leftArrow,modifiers:[])
                Text("\(index+1) / \(doc.pageCount)").monospacedDigit()
                Button {index+=1} label:{Image(systemName:"chevron.right")}.disabled(index>=doc.pageCount-1).keyboardShortcut(.rightArrow,modifiers:[])
                Spacer()
                Mark(index:index,selected:$selected)
            }.padding()
            Divider()
            GeometryReader { g in
                if let page=doc.page(at:index) {
                    let size=page.bounds(for:.cropBox).size
                    let fit=min((g.size.width-44)/max(1,size.width),(g.size.height-36)/max(1,size.height))
                    ScrollView([.vertical,.horizontal]) {
                        Paper(page:page).frame(width:size.width*fit*zoom,height:size.height*fit*zoom)
                            .shadow(radius:10).padding(14)
                            .frame(minWidth:g.size.width,minHeight:g.size.height)
                    }.id(index).defaultScrollAnchor(.center)
                }
            }
            Divider()
            HStack(spacing:18) {
                Button {zoom=max(0.5,zoom-0.25)} label:{Image(systemName:"minus.magnifyingglass")}.keyboardShortcut("-").disabled(zoom<=0.5)
                Text("\(Int(zoom*100))%").monospacedDigit().frame(width:50)
                Button {zoom=min(5,zoom+0.25)} label:{Image(systemName:"plus.magnifyingglass")}.keyboardShortcut("=").disabled(zoom>=5)
                Button("适合窗口"){zoom=1}.keyboardShortcut("0")
            }.padding()
        }.background(ink).controlSize(.large)
    }
}

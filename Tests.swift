import SwiftUI
import PDFKit
@main struct Checks {
    @MainActor static func main() throws {
        let _ = NSApplication.shared
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:dir)}
        let url=dir.appendingPathComponent("Sample.pdf")
        let target=dir.appendingPathComponent("Copy.pdf")
        var box=CGRect(x:0,y:0,width:500,height:700)
        let ctx=CGContext(url as CFURL,mediaBox:&box,nil)!
        for i in 1...6 {
            ctx.beginPDFPage(nil)
            let font=CTFontCreateWithName("Helvetica" as CFString,52,nil)
            let line=CTLineCreateWithAttributedString(NSAttributedString(string:"Page \(i)",attributes:[.font:font]))
            ctx.textPosition=CGPoint(x:100,y:460)
            CTLineDraw(line,ctx)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        let src=try Source(url)
        let chosen=try parse("2， 4-5, 2",count:6)
        precondition(chosen == [1,3,4])
        precondition((try? parse("7",count:6)) == nil)
        precondition((try? src.save(chosen,to:url)) == nil)
        precondition((try? src.save(Set(0..<6),to:target)) == nil)
        try src.save(chosen,to:target)
        let data=try Data(contentsOf:url)
        precondition(data == src.bytes)
        let result=PDFDocument(url:target)!
        precondition(result.pageCount==3)
        for (i,n) in [1,3,6].enumerated() {
            precondition(result.page(at:i)?.string?.contains("Page \(n)") == true)
        }
        for mode in [false,true] {
            let output=dir.appendingPathComponent(mode ? "Image.docx":"Text.docx")
            let job=ConversionJob(format:.word,input:url,snapshot:src.bytes,omit:chosen)
            try job.run(to:output,images:mode)
            let parts=try OfficeZip.unpack(Data(contentsOf:output))
            let body=String(decoding:parts["word/document.xml"]!,as:UTF8.self)
            if mode {
                precondition(parts.keys.filter{$0.hasPrefix("word/media/")}.count==3)
            } else {
                precondition(body.contains("Page 6") && !body.contains("Page 2"))
            }
            let converted=dir.appendingPathComponent(mode ? "Image.pdf":"Text.pdf")
            let back=ConversionJob(format:.pdf,input:output,snapshot:nil,omit:[])
            try back.run(to:converted,images:false)
            let roundTrip=PDFDocument(url:converted)!
            precondition(roundTrip.pageCount==3)
            if !mode {precondition(roundTrip.page(at:1)?.string?.contains("Page 3")==true)}
            precondition((try? back.run(to:converted,images:false))==nil)
        }
        for (name,editor) in [("home",Editor()),("grid",Editor(source:src,selected:chosen)),("reader",Editor(source:src,selected:chosen,reading:true,index:2))] {
            let view=NSHostingView(rootView:editor.frame(width:980,height:720))
            let window=NSWindow(contentRect:NSRect(x:0,y:0,width:980,height:720),styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView=view
            view.layoutSubtreeIfNeeded()
            RunLoop.current.run(until:Date().addingTimeInterval(0.25))
            let rep=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
            view.cacheDisplay(in:view.bounds,to:rep)
            try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/\(name).png"))
        }
        print("Checks passed")
    }
}

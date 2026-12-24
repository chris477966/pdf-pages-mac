import AppKit
import PDFKit
import Vision
import UniformTypeIdentifiers

enum OfficeZip {
    static let invalid = Problem("无法解析 Word 文档。请确认文件完整且未加密。")
    static func unpack(_ data:Data) throws -> [String:Data] {
        try data.withUnsafeBytes { bytes in
            let a=archive_read_new()
            defer {archive_read_free(a)}
            guard archive_read_support_format_zip(a)==0,archive_read_open_memory(a,bytes.baseAddress,data.count)==0 else {throw invalid}
            var files=[String:Data](), entry:OpaquePointer?, total=0
            while true {
                let status=archive_read_next_header(a,&entry)
                if status==1 {break}
                guard status==0,let ptr=archive_entry_pathname(entry) else {throw invalid}
                let path=String(cString:ptr)
                if path.hasSuffix("/") {continue}
                let length=Int(archive_entry_size(entry))
                guard length>=0,length<=256_000_000-total,files.count<10000 else {throw Problem("文档解压后过大，请拆分后重试。")}
                total+=length
                var value=Data(count:length)
                if length>0 {
                    let read=value.withUnsafeMutableBytes {archive_read_data(a,$0.baseAddress,length)}
                    guard read==length else {throw invalid}
                }
                files[path]=value
            }
            return files
        }
    }
    static func pack(_ files:[String:Data]) throws -> Data {
        let count=files.values.reduce(0){$0+$1.count}
        guard count<300_000_000 else {throw Problem("导出文件过大，请分段处理。")}
        let capacity=count+count/10+files.count*1024+65536
        var output=Data(count:capacity),used=0
        try output.withUnsafeMutableBytes { raw in
            let a=archive_write_new()
            defer {archive_write_free(a)}
            guard archive_write_set_format_zip(a)==0,archive_write_open_memory(a,raw.baseAddress,capacity,&used)==0 else {throw invalid}
            for (path,data) in files {
                let entry=archive_entry_new()
                defer {archive_entry_free(entry)}
                archive_entry_set_pathname(entry,path)
                archive_entry_set_filetype(entry,0o100000)
                archive_entry_set_size(entry,Int64(data.count))
                guard archive_write_header(a,entry)==0 else {throw invalid}
                let written=data.withUnsafeBytes {archive_write_data(a,$0.baseAddress,data.count)}
                guard written==data.count else {throw invalid}
            }
            guard archive_write_close(a)==0 else {throw invalid}
        }
        output.count=used
        return output
    }
}

enum Convert {
    static func xml(_ data:Data?) throws -> XMLDocument {
        guard let data, data.range(of:Data("<!DOCTYPE".utf8))==nil else {throw OfficeZip.invalid}
        return try XMLDocument(data:data,options:[.nodeLoadExternalEntitiesNever,.nodePreserveWhitespace])
    }
    static func pdf(_ input:Data,legacy:Bool=false) throws -> Data {
        var data=input
        var pictures=[String:(Data,CGFloat,CGFloat)]()
        if !legacy {
            var files=try OfficeZip.unpack(input)
            let doc=try xml(files["word/document.xml"])
            let drawings=try doc.nodes(forXPath:"//*[local-name()='drawing']")
            if !drawings.isEmpty {
                let rels=try xml(files["word/_rels/document.xml.rels"])
                var targets=[String:String]()
                for case let rel as XMLElement in try rels.nodes(forXPath:"//*[local-name()='Relationship']") {
                    if let id=rel.attribute(forName:"Id")?.stringValue,let path=rel.attribute(forName:"Target")?.stringValue {
                        targets[id]=path.hasPrefix("/") ? String(path.dropFirst()):"word/"+path
                    }
                }
                for drawing in drawings {
                    guard let id=try drawing.nodes(forXPath:".//*[local-name()='blip']/@*[local-name()='embed']").first?.stringValue,
                          let path=targets[id],let bytes=files[path],
                          let extent=try drawing.nodes(forXPath:".//*[local-name()='extent']").first as? XMLElement else {continue}
                    let marker=UUID().uuidString
                    let w=(extent.attribute(forName:"cx")?.stringValue.flatMap(Double.init) ?? 0)/12700
                    let h=(extent.attribute(forName:"cy")?.stringValue.flatMap(Double.init) ?? 0)/12700
                    pictures[marker]=(bytes,w,h)
                    guard let parent=drawing.parent as? XMLElement else {continue}
                    let i=drawing.index
                    drawing.detach()
                    parent.insertChild(XMLElement(name:"w:t",stringValue:marker),at:i)
                }
                files["word/document.xml"]=doc.xmlData
                data=try OfficeZip.pack(files)
            }
        }
        var meta:NSDictionary?
        let type:NSAttributedString.DocumentType=legacy ? .docFormat:.officeOpenXML
        let text=try NSMutableAttributedString(data:data,options:[.documentType:type],documentAttributes:&meta)
        let size=(meta?["PaperSize"] as? NSValue)?.sizeValue ?? CGSize(width:595,height:842)
        func margin(_ key:String)->CGFloat {max(0,(meta?[key+"Margin"] as? NSNumber)?.doubleValue ?? 54)}
        let left=margin("Left"),top=margin("Top")
        let area=CGSize(width:size.width-left-margin("Right"),height:size.height-top-margin("Bottom"))
        guard area.width>10,area.height>10,size.width<14400,size.height<14400 else {throw Problem("不支持该纸张尺寸。")}
        for (marker,(bytes,w,h)) in pictures {
            let range=(text.string as NSString).range(of:marker)
            guard range.location != NSNotFound,let image=NSImage(data:bytes),w>0,h>0 else {throw Problem("存在无法显示的嵌入图片。")}
            let scale=min(1,area.width/w,(area.height-8)/h)
            image.size=CGSize(width:w*scale,height:h*scale)
            let attachment=NSTextAttachment()
            attachment.attachmentCell=NSTextAttachmentCell(imageCell:image)
            text.replaceCharacters(in:range,with:NSAttributedString(attachment:attachment))
        }
        guard text.length>0 else {throw Problem("没有可转换的正文。")}
        let result=NSMutableData()
        var box=CGRect(origin:.zero,size:size)
        guard let consumer=CGDataConsumer(data:result),let ctx=CGContext(consumer:consumer,mediaBox:&box,nil) else {throw OfficeZip.invalid}
        let strings=text.string.components(separatedBy:"\u{c}")
        var start=0
        for part in strings {
            let len=(part as NSString).length
            let storage=NSTextStorage(attributedString:text.attributedSubstring(from:NSRange(location:start,length:len)))
            start+=len+1
            let layout=NSLayoutManager()
            storage.addLayoutManager(layout)
            var offset=0
            repeat {
                let container=NSTextContainer(size:area)
                container.lineFragmentPadding=0
                layout.addTextContainer(container)
                let range=layout.glyphRange(for:container)
                guard NSMaxRange(range)>offset || layout.numberOfGlyphs==0 else {throw Problem("部分内容超出纸张，请调整源文件的图片或表格大小。")}
                offset=NSMaxRange(range)
                ctx.beginPDFPage(nil)
                ctx.saveGState()
                ctx.translateBy(x:left,y:size.height-top)
                ctx.scaleBy(x:1,y:-1)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current=NSGraphicsContext(cgContext:ctx,flipped:true)
                layout.drawBackground(forGlyphRange:range,at:.zero)
                layout.drawGlyphs(forGlyphRange:range,at:.zero)
                NSGraphicsContext.restoreGraphicsState()
                ctx.restoreGState()
                ctx.endPDFPage()
            } while offset<layout.numberOfGlyphs
        }
        ctx.closePDF()
        guard let pdf=PDFDocument(data:result as Data),pdf.pageCount>0 else {throw OfficeZip.invalid}
        return result as Data
    }
}

extension Convert {
    static func raster(_ page:PDFPage) throws -> CGImage {
        let size=page.bounds(for:.cropBox).size
        guard size.width>0,size.height>0 else {throw Problem("页面尺寸无效。")}
        let ratio=min(3,2600/max(size.width,size.height))
        let thumb=page.thumbnail(of:CGSize(width:max(1,size.width*ratio),height:max(1,size.height*ratio)),for:.cropBox)
        guard let image=thumb.cgImage(forProposedRect:nil,context:nil,hints:nil) else {throw Problem("无法渲染页面。")}
        return image
    }
    static func recognize(_ page:PDFPage) throws -> String {
        let request=VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages=["zh-Hans","en-US","zh-Hant"]
        try VNImageRequestHandler(cgImage:raster(page)).perform([request])
        return (request.results ?? []).compactMap{$0.topCandidates(1).first?.string}.joined(separator:"\n")
    }
    static func word(_ doc:PDFDocument,images:Bool) throws -> Data {
        guard !doc.isEncrypted,doc.allowsCopying,doc.pageCount>0 else {throw Problem("该 PDF 已加密、为空或不允许复制。")}
        var files=[String:Data](),body="",rels="",hasText=false,total=0
        let rel="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let packages="http://schemas.openxmlformats.org/package/2006/relationships"
        let drawing="http://schemas.openxmlformats.org/drawingml/2006"
        for i in 0..<doc.pageCount {
            try autoreleasepool {
                guard let page=doc.page(at:i) else {throw Problem("无法读取第 \(i+1) 页。")}
                let newPage=i==0 ? "" : #"<w:r><w:br w:type="page"/></w:r>"#
                if images {
                    let image=try raster(page)
                    let rep=NSBitmapImageRep(cgImage:image)
                    guard let bytes=rep.representation(using:.jpeg,properties:[.compressionFactor:0.93]) else {throw OfficeZip.invalid}
                    total+=bytes.count
                    guard total<280_000_000 else {throw Problem("图片总量过大，请分段转换。")}
                    let name="media/page\(i).jpg"
                    files["word/"+name]=bytes
                    let factor=min(520.0/Double(image.width),740.0/Double(image.height))*12700
                    let x=Int(Double(image.width)*factor),y=Int(Double(image.height)*factor)
                    rels += #"<Relationship Id="pic\#(i)" Type="\#(rel)/image" Target="\#(name)"/>"#
                    body += """
                    <w:p><w:pPr><w:spacing w:before="0" w:after="0"/><w:jc w:val="center"/></w:pPr>\(newPage)<w:r><w:drawing>
                    <wp:inline><wp:extent cx="\(x)" cy="\(y)"/><wp:docPr id="\(i+1)" name="Page \(i+1)"/>
                    <a:graphic><a:graphicData uri="\(drawing)/picture"><pic:pic>
                    <pic:nvPicPr><pic:cNvPr id="\(i+1)" name="Page \(i+1)"/><pic:cNvPicPr/></pic:nvPicPr>
                    <pic:blipFill><a:blip r:embed="pic\(i)"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>
                    <pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="\(x)" cy="\(y)"/></a:xfrm>
                    <a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic>
                    </wp:inline></w:drawing></w:r></w:p>
                    """
                } else {
                    var text=(page.string ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
                    if text.isEmpty {text=try recognize(page)}
                    if !text.isEmpty {hasText=true}
                    for (lineNo,line) in text.components(separatedBy:.newlines).enumerated() {
                        let normalized=line.unicodeScalars.map { (0x2F00...0x2FD5).contains($0.value) ? String($0).precomposedStringWithCompatibilityMapping : String($0) }.joined()
                        let clean=String(normalized.unicodeScalars.filter{$0.value>=32 || $0.value==9})
                        let safe=clean.replacingOccurrences(of:"&",with:"&amp;").replacingOccurrences(of:"<",with:"&lt;").replacingOccurrences(of:">",with:"&gt;")
                        body += """
                        <w:p><w:pPr><w:spacing w:after="40"/></w:pPr>\(lineNo==0 ? newPage:"")<w:r><w:rPr><w:rFonts w:ascii="Arial" w:eastAsia="PingFang SC"/><w:sz w:val="22"/></w:rPr><w:t xml:space="preserve">\(safe)</w:t></w:r></w:p>
                        """
                    }
                }
            }
        }
        guard images || hasText else {throw Problem("未识别出文字，请使用保留原貌模式。")}
        files["[Content_Types].xml"]=Data("""
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Default Extension="jpg" ContentType="image/jpeg"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>
        """.utf8)
        files["_rels/.rels"]=Data("""
        <Relationships xmlns="\(packages)"><Relationship Id="doc" Type="\(rel)/officeDocument" Target="word/document.xml"/></Relationships>
        """.utf8)
        files["word/_rels/document.xml.rels"]=Data("""
        <Relationships xmlns="\(packages)">\(rels)</Relationships>
        """.utf8)
        files["word/document.xml"]=Data("""
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="\(rel)" xmlns:wp="\(drawing)/wordprocessingDrawing" xmlns:a="\(drawing)/main" xmlns:pic="\(drawing)/picture"><w:body>\(body)<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="720" w:right="720" w:bottom="720" w:left="720" w:header="360" w:footer="360" w:gutter="0"/></w:sectPr></w:body></w:document>
        """.utf8)
        return try OfficeZip.pack(files)
    }
}

enum Format: String, Identifiable {
    case pdf = "Word 转 PDF"
    case word = "PDF 转 Word"
    var id:String {rawValue}
}
struct ConversionJob:Identifiable {
    let id=UUID()
    let format:Format
    let input:URL
    let snapshot:Data?
    let omit:Set<Int>
    func run(to output:URL,images:Bool) throws {
        try checkDisk(input)
        try checkDisk(output.deletingLastPathComponent())
        guard !FileManager.default.fileExists(atPath:output.path) else {throw Problem("请选择新文件名，避免覆盖已有文件。")}
        let data=try snapshot ?? Data(contentsOf:input)
        let result:Data
        if format == .pdf {
            result=try Convert.pdf(data,legacy:input.pathExtension.lowercased()=="doc")
        } else {
            guard let doc=PDFDocument(data:data),!doc.isEncrypted,doc.allowsCopying,doc.pageCount>omit.count else {throw Problem("请选择允许复制的未加密 PDF，至少保留一页。")}
            for index in omit.sorted(by:>) {doc.removePage(at:index)}
            result=try Convert.word(doc,images:images)
        }
        try result.write(to:output,options:.withoutOverwriting)
    }
}

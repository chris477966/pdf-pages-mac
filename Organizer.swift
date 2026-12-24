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
struct PageGridContent: View {
    let document: PDFDocument
    @Binding var selectedPages: Set<Int>

    let columns = [
        GridItem(.adaptive(minimum: 140, maximum: 180), spacing: 12)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(0..<document.pageCount, id: \.self) { index in
                PageGridItem(
                    document: document,
                    index: index,
                    isSelected: selectedPages.contains(index)
                )
                .onTapGesture {
                    if selectedPages.contains(index) {
                        selectedPages.remove(index)
                    } else {
                        selectedPages.insert(index)
                    }
                }
            }
        }
        .padding(16)
    }
}

struct PageGridItem: View {
    let document: PDFDocument
    let index: Int
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 4) {
            if let page = document.page(at: index) {
                Image(nsImage: page.thumbnail(of: CGSize(width: 320, height: 440), for: .cropBox))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 128, height: 170)
                    .border(isSelected ? Color.red : Color.gray.opacity(0.3),
                           width: isSelected ? 3 : 1)
                    .shadow(color: .black.opacity(0.15), radius: 3)
            }
            Text(isSelected ? "删除 · 第 \(index + 1) 页" : "第 \(index + 1) 页")
                .font(.caption)
                .foregroundColor(isSelected ? .red : .secondary)
        }
        .padding(8)
        .background(isSelected ? Color.red.opacity(0.1) : Color.clear)
        .cornerRadius(8).contentShape(Rectangle())
    }
}


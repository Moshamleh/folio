import SwiftUI
import Quartz

struct QuickLookInlineView: NSViewRepresentable {
    let url: URL
    
    func makeNSView(context: Context) -> QLPreviewView {
        let v = QLPreviewView(frame: .zero, style: .normal)
        v.autostarts = true
        v.previewItem = url as NSURL
        return v
    }
    
    func updateNSView(_ nsView: QLPreviewView, context: Context) {
        nsView.previewItem = url as NSURL
    }
}
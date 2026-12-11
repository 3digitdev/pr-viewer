import SwiftUI
import WebKit

/// One document lets WebKit handle selection across Markdown block boundaries.
struct SelectableDescription: NSViewRepresentable {
    let source: String
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.syntaxThemeRevision) private var syntaxThemeRevision
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> WKWebView {
        let view = WKWebView()
        view.navigationDelegate = context.coordinator
        view.setValue(false, forKey: "drawsBackground")
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {
        let style = AppPreferences.shared.value.style(.description)
        let key = source + (colorScheme == .dark ? "dark" : "light") + String(style.size) + style.family + String(syntaxThemeRevision)
        guard context.coordinator.key != key else { return }
        context.coordinator.key = key
        view.loadHTMLString(DescriptionDocument.html(source, dark: colorScheme == .dark), baseURL: nil)
    }
    final class Coordinator: NSObject, WKNavigationDelegate {
        var key = ""
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            if action.navigationType == .linkActivated {
                if let url = action.request.url, ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") { NSWorkspace.shared.open(url) }
                decisionHandler(.cancel)
            } else { decisionHandler(action.navigationType == .other && action.request.url?.scheme == "about" ? .allow : .cancel) }
        }
    }
}

@MainActor enum DescriptionDocument {
    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "'", with: "&#39;")
    }
    static func inline(_ text: String) -> String {
        let attributed = CommentMarkdown.inline(text)
        return attributed.runs.map { run in
            var value = escape(String(attributed[run.range].characters)).replacingOccurrences(of: "\n", with: "<br>")
            let intent = run.inlinePresentationIntent
            if intent?.contains(.code) == true { value = "<code>\(value)</code>" }
            if intent?.contains(.stronglyEmphasized) == true { value = "<strong>\(value)</strong>" }
            if intent?.contains(.emphasized) == true { value = "<em>\(value)</em>" }
            if intent?.contains(.strikethrough) == true { value = "<del>\(value)</del>" }
            if let link = run.link { value = "<a href=\"\(escape(link.absoluteString))\">\(value)</a>" }
            return value
        }.joined()
    }
    static func paragraph(_ text: String) -> String {
        let content = CommentMarkdown.htmlImages(text)
        return content.images.map { "<img src=\"\(escape($0.url.absoluteString))\" alt=\"\(escape($0.alt))\" width=\"\(Int($0.width))\" style=\"max-height:\(Int($0.height))px\">" }.joined() + inline(content.text)
    }
    static func code(_ text: String, language: String) -> String {
        let attributed = NSAttributedString(CodeGem.code(text, language: language))
        var result = ""
        attributed.enumerateAttributes(in: NSRange(location: 0, length: attributed.length)) { attributes, range, _ in
            let value = escape((attributed.string as NSString).substring(with: range))
            if let color = (attributes[.foregroundColor] as? NSColor)?.usingColorSpace(.deviceRGB) {
                result += "<span style=\"color:rgb(\(Int(color.redComponent * 255)),\(Int(color.greenComponent * 255)),\(Int(color.blueComponent * 255)))\">\(value)</span>"
            } else { result += value }
        }
        return result
    }
    static func blocks(_ blocks: [CommentBlock]) -> String {
        blocks.map { block -> String in
            switch block {
            case .paragraph(let text): return "<p>\(paragraph(text))</p>"
            case .heading(let level, let text): return "<h\(level)>\(paragraph(text))</h\(level)>"
            case .item(let marker, let text): return "<div class=\"item\"><span class=\"marker\">\(escape(marker))</span><div>\(paragraph(text))</div></div>"
            case .quote(let text): return "<blockquote>\(paragraph(text))</blockquote>"
            case .rule: return "<hr>"
            case .details(let title, let children, let open): return "<details \(open ? "open" : "")><summary>\(inline(title))</summary>\(self.blocks(children))</details>"
            case .table(let headers, let rows, _):
                let head = headers.map { "<th>\(inline($0))</th>" }.joined()
                let body = rows.map { row in
                    let cells = row.map { "<td>\(inline($0))</td>" }.joined()
                    return "<tr>\(cells)</tr>"
                }.joined()
                return "<div class=\"table\"><table><thead><tr>\(head)</tr></thead><tbody>\(body)</tbody></table></div>"
            case .code(let language, let text):
                let diagram = language.lowercased() == "mermaid"
                return "<section><header>\(escape(language.isEmpty ? "Code" : language)) <button class=\"copy\">Copy</button>\(diagram ? "<button class=\"toggle\">Source</button>" : "")</header><pre\(diagram ? " class=\"mermaid-source\"" : "")><code>\(diagram ? escape(text) : code(text, language: language))</code></pre>\(diagram ? "<div class=\"diagram\"></div>" : "")</section>"
            }
        }.joined()
    }
    static func html(_ source: String, dark: Bool) -> String {
        let style = AppPreferences.shared.value.style(.description)
        return """
        <!doctype html><html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src https: http: data:; font-src data:; connect-src 'none'">
        <style>
        #raw{white-space:pre-wrap}#source-toggle{float:none;margin:12px 0 0}
        :root{color-scheme:\(dark ? "dark" : "light")}body{margin:0;padding:20px;font:\(style.size)px/1.4 \(style.cssFamily);color:\(dark ? "#e5e9ed" : "#17191b");overflow-wrap:anywhere}p{margin:8px 0}h1,h2{font-size:1.3em}h3,h4,h5,h6{font-size:1.1em}h1,h2,h3,h4,h5,h6{margin:14px 0 8px}a{color:\(dark ? "#73b7ff" : "#0969da")}code{font-family:ui-monospace,monospace;background:\(dark ? "#ffffff16" : "#0000000c");border-radius:3px;padding:0 2px}pre{overflow:auto;margin:8px 0;white-space:pre;overflow-wrap:normal}pre code{background:none;padding:0}.item{display:flex;gap:4px;margin:4px 0}.marker{min-width:14px}blockquote{border-left:3px solid #8886;margin:8px 0;padding-left:10px}section{background:\(dark ? "#ffffff09" : "#00000006");padding:12px;border-radius:6px;margin:8px 0}header{color:\(dark ? "#adb8c2" : "#57636d");font-size:12px}button{float:right;margin-left:8px}table{border-collapse:collapse}td,th{border:1px solid #8885;padding:8px;min-width:140px;text-align:left}.table{overflow:auto}img{max-width:100%;object-fit:contain}svg{max-width:100%;height:auto}.mermaid-source{display:none}summary{cursor:pointer}hr{border:0;border-top:1px solid #8885}
        </style></head><body><main id="formatted">\(blocks(CommentMarkdown.parse(source)))</main><pre id="raw" hidden>\(escape(source))</pre><button id="source-toggle">Show Markdown source</button>
        <script>\(MermaidDocument.runtime ?? "")</script><script>
        document.getElementById('source-toggle').onclick=()=>{const f=document.getElementById('formatted'),r=document.getElementById('raw'),b=document.getElementById('source-toggle');r.hidden=!r.hidden;f.hidden=!r.hidden;b.textContent=r.hidden?'Show Markdown source':'Show formatted description'};
        document.querySelectorAll('.copy').forEach(b=>b.onclick=()=>{const s=window.getSelection(),r=document.createRange();r.selectNodeContents(b.closest('section').querySelector('pre'));s.removeAllRanges();s.addRange(r);document.execCommand('copy');s.removeAllRanges()});
        document.querySelectorAll('.toggle').forEach(b=>b.onclick=()=>{const p=b.closest('section'),raw=p.querySelector('pre'),d=p.querySelector('.diagram'),show=raw.style.display!=='block';raw.style.display=show?'block':'none';d.hidden=show;b.textContent=show?'Diagram':'Source'});
        if(typeof mermaid!=='undefined'){mermaid.initialize({startOnLoad:false,securityLevel:'strict',theme:'\(dark ? "dark" : "default")',htmlLabels:false,maxTextSize:100000,maxEdges:1000,suppressErrorRendering:true});(async()=>{let i=0;for(const d of document.querySelectorAll('.diagram')){try{const r=await mermaid.render('diagram'+i++,d.previousElementSibling.textContent);d.innerHTML=r.svg}catch(e){d.textContent='Unable to render diagram. Use Source to read it.'}}})();}else{document.querySelectorAll('.mermaid-source').forEach(p=>p.style.display='block')}
        </script></body></html>
        """
    }
}

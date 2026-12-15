import SwiftUI
import WebKit

/// One document lets WebKit handle selection across Markdown block boundaries.
struct SelectableDescription: NSViewRepresentable {
    let source: String
    let client: GitHubClient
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
        context.coordinator.task?.cancel()
        context.coordinator.client = client
        context.coordinator.key = key
        view.loadHTMLString(DescriptionDocument.html(source, dark: colorScheme == .dark), baseURL: nil)
    }
    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) { coordinator.task?.cancel(); view.stopLoading() }
    final class Coordinator: NSObject, WKNavigationDelegate {
        var key = ""
        var client: GitHubClient?
        var task: Task<Void, Never>?
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            task?.cancel()
            guard let client else { return }
            task = Task { @MainActor [weak webView] in
                guard let webView,
                      let sources = try? await webView.evaluateJavaScript("Array.from(document.querySelectorAll('[data-private-src]')).map(e=>e.dataset.privateSrc)" ) as? [String], !sources.isEmpty else { return }
                let credential = (try? await client.attachmentCredential()) ?? ""
                let configuration = URLSessionConfiguration.ephemeral
                configuration.urlCache = nil
                let session = URLSession(configuration: configuration, delegate: AttachmentRedirect(), delegateQueue: nil)
                defer { session.invalidateAndCancel() }
                let urls = Array(Set(sources)).compactMap(URL.init(string:))
                for start in stride(from: 0, to: urls.count, by: 4) {
                    if Task.isCancelled { return }
                    let resolved = await withTaskGroup(of: (String, String?).self) { group in
                        for url in urls.dropFirst(start).prefix(4) {
                            group.addTask { (url.absoluteString, try? await GitHubClient.attachmentURL(url, credential: credential, session: session).absoluteString) }
                        }
                        var result: [String: String] = [:]
                        for await (original, signed) in group { result[original] = signed ?? "" }
                        return result
                    }
                    guard !Task.isCancelled, let data = try? JSONSerialization.data(withJSONObject: resolved), let json = String(data: data, encoding: .utf8) else { return }
                    _ = try? await webView.evaluateJavaScript("""
                    (()=>{const urls=\(json);document.querySelectorAll('[data-private-src]').forEach(e=>{const u=urls[e.dataset.privateSrc];if(u){if(/\\.(mp4|mov|m4v|webm|ogv)$/i.test(new URL(u).pathname)){const v=document.createElement('video');v.controls=true;v.playsInline=true;v.preload='metadata';v.src=u;v.addEventListener('error',()=>{v.replaceWith(document.createTextNode('Preview unavailable. '))},{once:true});e.replaceWith(v)}else{e.src=u;e.removeAttribute('data-private-src')}}else if(u===''){e.replaceWith(document.createTextNode('Preview unavailable. '))}})})()
                    """)
                }
            }
        }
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
    static func media(_ url: URL, alt: String = "", image: Bool = false) -> String? {
        guard ["https", "http"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        let ext = url.pathExtension.lowercased()
        let opaque = url.host?.lowercased() == "github.com" && url.path.hasPrefix("/user-attachments/assets/")
        let src = escape(url.absoluteString)
        let sourceAttribute = GitHubClient.isAttachment(url) ? "data-private-src" : "src"
        let link = "<a href=\"\(src)\">Open media in browser</a>"
        if !image && ["mp4", "mov", "m4v", "webm", "ogv"].contains(ext) {
            return "<span class=\"media\"><video controls playsinline preload=\"metadata\" src=\"\(src)\"></video>\(link)</span>"
        }
        guard image || opaque || ["png", "jpg", "jpeg", "gif", "webp", "svg", "avif", "bmp"].contains(ext) else { return nil }
        return "<span class=\"media\"><img loading=\"lazy\" \(sourceAttribute)=\"\(src)\" alt=\"\(escape(alt))\"\(opaque && !image ? " data-video-fallback=\"true\"" : "")>\(link)</span>"
    }
    static func inline(_ text: String) -> String {
        // Keep code and complete Markdown links intact while recognizing images
        // and pasted media URLs. Raw HTML is still escaped by styledInline.
        let pattern = #"`+[^`]*`+|!?\[[^\]\n]*\]\(<?https?://[^\s<>]+?>?\)|https?://[^\s<>]+"#
        let regex = try! NSRegularExpression(pattern: pattern)
        let ns = text as NSString
        var replacements: [(String, String)] = []
        let mutable = NSMutableString(string: text)
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed() {
            let token = ns.substring(with: match.range)
            var preview: String?
            if token.hasPrefix("!["), let split = token.range(of: "]("), let url = URL(string: String(token[split.upperBound...].dropLast()).trimmingCharacters(in: CharacterSet(charactersIn: "<>"))) {
                preview = media(url, alt: String(token[token.index(token.startIndex, offsetBy: 2)..<split.lowerBound]), image: true)
            } else if token.hasPrefix("http"), let url = URL(string: token) { preview = media(url) }
            if let preview {
                let placeholder = "MEDIA" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
                replacements.append((placeholder, preview))
                mutable.replaceCharacters(in: match.range, with: placeholder)
            }
        }
        var result = styledInline(mutable as String)
        for (placeholder, preview) in replacements { result = result.replacingOccurrences(of: placeholder, with: preview) }
        return result
    }
    static func styledInline(_ text: String) -> String {
        let attributed = CommentMarkdown.inline(text)
        var previews = Set<URL>()
        return attributed.runs.map { run in
            var value = escape(String(attributed[run.range].characters)).replacingOccurrences(of: "\n", with: "<br>")
            let intent = run.inlinePresentationIntent
            if intent?.contains(.code) == true { value = "<code>\(value)</code>" }
            if intent?.contains(.stronglyEmphasized) == true { value = "<strong>\(value)</strong>" }
            if intent?.contains(.emphasized) == true { value = "<em>\(value)</em>" }
            if intent?.contains(.strikethrough) == true { value = "<del>\(value)</del>" }
            if let link = run.link {
                value = "<a href=\"\(escape(link.absoluteString))\">\(value)</a>"
                if intent?.contains(.code) != true, previews.insert(link).inserted, let preview = media(link) { value += preview }
            }
            return value
        }.joined()
    }
    static func paragraph(_ text: String) -> String {
        let content = CommentMarkdown.htmlImages(text)
        return content.images.map { image in
            if GitHubClient.isAttachment(image.url) { return media(image.url, alt: image.alt, image: true) ?? "" }
            return "<img src=\"\(escape(image.url.absoluteString))\" alt=\"\(escape(image.alt))\" width=\"\(Int(image.width))\" style=\"max-height:\(Int(image.height))px\">" }.joined() + inline(content.text)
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
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src https: http: data:; media-src https: http:; font-src data:; connect-src 'none'">
        <style>
        #raw{white-space:pre-wrap}#source-toggle{float:none;margin:12px 0 0}
        :root{color-scheme:\(dark ? "dark" : "light")}body{margin:0;padding:20px;font:\(style.size)px/1.4 \(style.cssFamily);color:\(dark ? "#e5e9ed" : "#17191b");overflow-wrap:anywhere}p{margin:8px 0}h1,h2{font-size:1.3em}h3,h4,h5,h6{font-size:1.1em}h1,h2,h3,h4,h5,h6{margin:14px 0 8px}a{color:\(dark ? "#73b7ff" : "#0969da")}code{font-family:ui-monospace,monospace;background:\(dark ? "#ffffff16" : "#0000000c");border-radius:3px;padding:0 2px}pre{overflow:auto;margin:8px 0;white-space:pre;overflow-wrap:normal}pre code{background:none;padding:0}.item{display:flex;gap:4px;margin:4px 0}.marker{min-width:14px}blockquote{border-left:3px solid #8886;margin:8px 0;padding-left:10px}section{background:\(dark ? "#ffffff09" : "#00000006");padding:12px;border-radius:6px;margin:8px 0}header{color:\(dark ? "#adb8c2" : "#57636d");font-size:12px}button{float:right;margin-left:8px}table{border-collapse:collapse}td,th{border:1px solid #8885;padding:8px;min-width:140px;text-align:left}.table{overflow:auto}img{max-width:100%;object-fit:contain}.media{display:block;margin:10px 0}.media img,.media video{display:block;max-width:100%;max-height:560px;border-radius:6px}.media video{width:640px;background:#000}.media>a{display:inline-block;font-size:.85em;margin-top:4px}svg{max-width:100%;height:auto}.mermaid-source{display:none}summary{cursor:pointer}hr{border:0;border-top:1px solid #8885}
        </style></head><body><main id="formatted">\(blocks(CommentMarkdown.parse(source)))</main><pre id="raw" hidden>\(escape(source))</pre><button id="source-toggle">Show Markdown source</button>
        <script>\(MermaidDocument.runtime ?? "")</script><script>
        document.querySelectorAll('.media img[data-video-fallback]').forEach(img=>img.addEventListener('error',()=>{const video=document.createElement('video');video.controls=true;video.playsInline=true;video.preload='metadata';video.src=img.src;img.replaceWith(video);video.addEventListener('error',()=>{video.hidden=true},{once:true})},{once:true}));
        document.querySelectorAll('.media video').forEach(video=>video.addEventListener('error',()=>{video.hidden=true},{once:true}));
        document.getElementById('source-toggle').onclick=()=>{const f=document.getElementById('formatted'),r=document.getElementById('raw'),b=document.getElementById('source-toggle');r.hidden=!r.hidden;f.hidden=!r.hidden;b.textContent=r.hidden?'Show Markdown source':'Show formatted description'};
        document.querySelectorAll('.copy').forEach(b=>b.onclick=()=>{const s=window.getSelection(),r=document.createRange();r.selectNodeContents(b.closest('section').querySelector('pre'));s.removeAllRanges();s.addRange(r);document.execCommand('copy');s.removeAllRanges()});
        document.querySelectorAll('.toggle').forEach(b=>b.onclick=()=>{const p=b.closest('section'),raw=p.querySelector('pre'),d=p.querySelector('.diagram'),show=raw.style.display!=='block';raw.style.display=show?'block':'none';d.hidden=show;b.textContent=show?'Diagram':'Source'});
        if(typeof mermaid!=='undefined'){mermaid.initialize({startOnLoad:false,securityLevel:'strict',theme:'\(dark ? "dark" : "default")',htmlLabels:false,maxTextSize:100000,maxEdges:1000,suppressErrorRendering:true});(async()=>{let i=0;for(const d of document.querySelectorAll('.diagram')){try{const r=await mermaid.render('diagram'+i++,d.previousElementSibling.textContent);d.innerHTML=r.svg}catch(e){d.textContent='Unable to render diagram. Use Source to read it.'}}})();}else{document.querySelectorAll('.mermaid-source').forEach(p=>p.style.display='block')}
        </script></body></html>
        """
    }
}

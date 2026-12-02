import SwiftUI
import WebKit

/// Local Mermaid 12.4.1 (MIT). Repository text is passed as data, never HTML or script.
enum MermaidDocument {
    static func diagrams(source: String?, path: String) -> [String] {
        guard let source else { return [] }
        if ["mmd", "mermaid"].contains(URL(fileURLWithPath: path).pathExtension.lowercased()) { return [source] }
        guard ["md", "markdown"].contains(URL(fileURLWithPath: path).pathExtension.lowercased()) else { return [] }
        return CommentMarkdown.parse(source).compactMap { block in
            if case .code(let language, let text) = block, language.lowercased() == "mermaid" { return text }
            return nil
        }
    }
    static let runtime: String? = AppResources.url("mermaid.min", extension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    static func html(_ source: String, dark: Bool) -> String {
        let json = String(data: try! JSONEncoder().encode(source), encoding: .utf8)!.replacingOccurrences(of: "<", with: "\\u003c")
        return """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:; font-src data:; connect-src 'none'">
        <style>body{margin:0;padding:12px;box-sizing:border-box;font:13px -apple-system;color:\(dark ? "#dce3ea" : "#303940");}svg{max-width:100%;height:auto}#error{white-space:pre-wrap}a{pointer-events:none}</style></head><body><div id="diagram"></div><div id="error"></div>
        <script>\(runtime ?? "")</script><script>
        const report=(value)=>window.webkit.messageHandlers.diagram.postMessage(value);
        (async()=>{try{
          mermaid.initialize({startOnLoad:false,securityLevel:'strict',theme:'\(dark ? "dark" : "default")',htmlLabels:false,maxTextSize:100000,maxEdges:1000,suppressErrorRendering:true,secure:['secure','securityLevel','startOnLoad','maxTextSize','maxEdges','htmlLabels','suppressErrorRendering'],flowchart:{htmlLabels:false}});
          const result=await mermaid.render('prviewerDiagram',\(json));
          document.getElementById('diagram').innerHTML=result.svg;
          const size=()=>report({height:Math.min(900,Math.max(100,document.getElementById('diagram').getBoundingClientRect().height+24))});
          size();new ResizeObserver(size).observe(document.getElementById('diagram'));
        }catch(error){document.getElementById('diagram').replaceChildren();document.getElementById('error').textContent='Unable to render diagram: '+String(error.message||error);report({height:140,error:true});}})();
        </script></body></html>
        """
    }
}
struct MermaidDiagram: View {
    let source: String
    @Environment(\.colorScheme) private var colorScheme
    @State private var raw = false
    @State private var height: CGFloat = 180
    @State private var loading = true
    @State private var failure: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Mermaid", systemImage: "point.3.connected.trianglepath.dotted").foregroundStyle(AppTheme.secondary)
                Spacer()
                Button(raw ? "Diagram" : "Source") { raw.toggle() }
                Button("Copy") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(source, forType: .string) }
            }.font(AppTheme.metadataFont)
            if raw || MermaidDocument.runtime == nil {
                if MermaidDocument.runtime == nil { Text("Diagram renderer unavailable. Rebuild or reinstall PR Viewer.").foregroundStyle(AppTheme.secondary) }
                ScrollView(.horizontal) { Text(source).font(.system(.callout, design: .monospaced)).textSelection(.enabled).fixedSize(horizontal: true, vertical: false) }
            } else {
                MermaidWebView(source: source, dark: colorScheme == .dark, height: $height, loading: $loading, failure: $failure)
                    .frame(height: height).overlay {
                        if let failure { Text(failure + " Use Source to read the diagram.").foregroundStyle(AppTheme.secondary).padding() }
                        else if loading { ProgressView("Rendering diagram…").controlSize(.small) }
                    }
            }
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(AppTheme.subtle, in: RoundedRectangle(cornerRadius: 6))
    }
}
private struct MermaidWebView: NSViewRepresentable {
    let source: String
    let dark: Bool
    @Binding var height: CGFloat
    @Binding var loading: Bool
    @Binding var failure: String?
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(context.coordinator, name: "diagram")
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.setValue(false, forKey: "drawsBackground")
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.parent = self
        let key = source + (dark ? "dark" : "light")
        guard context.coordinator.key != key else { return }
        context.coordinator.key = key
        DispatchQueue.main.async { loading = true; failure = nil }
        view.loadHTMLString(MermaidDocument.html(source, dark: dark), baseURL: nil)
    }
    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading(); view.configuration.userContentController.removeScriptMessageHandler(forName: "diagram")
    }
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var parent: MermaidWebView
        var key = ""
        init(_ parent: MermaidWebView) { self.parent = parent }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let height = body["height"] as? Double, height.isFinite else { return }
            parent.height = CGFloat(min(900, max(100, height))); parent.loading = false
        }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            decisionHandler(navigationAction.navigationType == .other && navigationAction.request.url?.absoluteString == "about:blank" ? .allow : .cancel)
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { parent.loading = false; parent.failure = "Unable to load diagram renderer." }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { parent.loading = false; parent.failure = "Unable to load diagram renderer." }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { parent.loading = false; parent.failure = "Diagram renderer stopped." }
    }
}
struct MermaidFilePreview: View {
    let file: ChangedFile
    @State private var original = false
    var body: some View {
        VStack(spacing: 8) {
            AppSegments(title: "Diagram revision", selection: $original, options: [("Original", true), ("Modified", false)]).frame(width: 220).padding(.top, 10)
            let diagrams = MermaidDocument.diagrams(source: original ? file.oldSource : file.newSource, path: file.id)
            if diagrams.isEmpty {
                Text("No Mermaid diagrams in this revision").foregroundStyle(AppTheme.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView { LazyVStack(spacing: 12) { ForEach(diagrams.indices, id: \.self) { MermaidDiagram(source: diagrams[$0]).id("\(original)-\($0)") } }.padding(12) }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

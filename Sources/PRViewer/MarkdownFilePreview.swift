import SwiftUI

struct MarkdownFilePreview: View {
    let file: ChangedFile
    @State private var original: Bool
    init(file: ChangedFile) {
        self.file = file
        _original = State(initialValue: file.newSource == nil && file.oldSource != nil)
    }
    static func supports(_ path: String) -> Bool {
        ["md", "markdown", "mdown", "mkd", "mkdn"].contains(URL(fileURLWithPath: path).pathExtension.lowercased())
    }
    var body: some View {
        VStack(spacing: 8) {
            AppSegments(title: "Markdown revision", selection: $original, options: [("Original", true), ("Modified", false)])
                .frame(width: 220).padding(.top, 10)
            if let source = original ? file.oldSource : file.newSource {
                if source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    placeholder("This file is empty")
                } else {
                    GeometryReader { geometry in
                        ScrollView {
                            CommentBlocksView(blocks: CommentMarkdown.parse(source))
                                .frame(width: max(1, geometry.size.width - 40), alignment: .leading)
                                .padding(20)
                        }
                    }
                }
            } else {
                placeholder("No content available for this revision. Switch to Raw to see the patch.")
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func placeholder(_ text: String) -> some View {
        Text(text).foregroundStyle(AppTheme.secondary).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity).padding()
    }
}

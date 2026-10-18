import SwiftUI

/// Renders the repository's Markdown legal document from the app bundle. Keeping
/// the source document as the resource avoids a second, silently diverging legal
/// copy in Swift source.
struct LegalDocumentView: View {
    let resourceName: String
    let title: String

    @State private var document: AttributedString?
    @State private var failedToLoad = false

    var body: some View {
        ScrollView {
            if let document {
                Text(document)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            } else if failedToLoad {
                Text("This document is unavailable in this build.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ProgressView("Loading…")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            loadDocumentIfNeeded()
        }
    }

    private func loadDocumentIfNeeded() {
        guard document == nil, !failedToLoad else { return }
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "md") else {
            failedToLoad = true
            return
        }

        do {
            let markdown = try String(contentsOf: url, encoding: .utf8)
            document = try AttributedString(
                markdown: markdown,
                options: .init(interpretedSyntax: .full)
            )
        } catch {
            failedToLoad = true
        }
    }
}

#Preview {
    NavigationStack {
        LegalDocumentView(resourceName: "PRIVACY", title: "Privacy Policy")
    }
}

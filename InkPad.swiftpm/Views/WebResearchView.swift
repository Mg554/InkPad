import SwiftUI
import WebKit

/// An in-app browser that clips a page or a selection into a text note,
/// with the source URL kept in the note. No account and no sync service.
struct WebResearchView: View {
    @EnvironmentObject private var store: LibraryStore
    @StateObject private var bridge = WebViewBridge()

    @State private var address = "https://"
    @State private var currentURL: URL?
    @State private var previewTitle = ""
    @State private var previewText: String?
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TextField(tr("Address"), text: $address)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .onSubmit { loadAddress() }
                Button(tr("Go")) { loadAddress() }
                .buttonStyle(.borderedProminent)
            }
            .padding(10)
            Divider()
            ZStack {
                WebView(bridge: bridge, url: currentURL)
                if bridge.isLoading { ProgressView().padding(16).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)) }
            }
        }
        .navigationTitle(tr("Web Research"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        Task { await clip(selectionOnly: false) }
                    } label: {
                        Label(tr("Clip Page Text"), systemImage: "doc.text")
                    }
                    Button {
                        Task { await clip(selectionOnly: true) }
                    } label: {
                        Label(tr("Clip Selection"), systemImage: "selection.pin.in.out")
                    }
                } label: {
                    Label(tr("Clip to Note"), systemImage: "square.and.arrow.down")
                }
            }
        }
        .sheet(isPresented: Binding(get: { previewText != nil }, set: { if !$0 { previewText = nil } })) {
            NavigationStack {
                VStack {
                    TextField(tr("Name"), text: $previewTitle)
                        .textFieldStyle(.roundedBorder)
                        .padding()
                    ScrollView {
                        Text(verbatim: previewText ?? "")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                }
                .navigationTitle(tr("Clip to Note"))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(tr("Cancel")) { previewText = nil }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(tr("Save")) { saveClip() }
                    }
                }
            }
        }
        .alert(tr("Web Research"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button(tr("OK"), role: .cancel) {}
        } message: {
            Text(trMessage(problem ?? ""))
        }
        .themedBackground()
    }

    private func loadAddress() {
        guard let url = normalized(address) else {
            problem = tr("Enter a web address.")
            return
        }
        currentURL = url
        address = url.absoluteString
        bridge.load(url)
    }

    private func normalized(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.contains("://") { return URL(string: trimmed) }
        return URL(string: "https://" + trimmed)
    }

    private func clip(selectionOnly: Bool) async {
        guard let text = await bridge.text(selectionOnly: selectionOnly), !text.isEmpty else {
            problem = tr(selectionOnly ? "Select some text on the page first." : "This page has no text to clip.")
            return
        }
        previewTitle = currentURL?.host() ?? tr("Web Clip")
        previewText = String(text.prefix(200_000))
    }

    private func saveClip() {
        guard let text = previewText else { return }
        let title = previewTitle.isEmpty ? tr("Web Clip") : previewTitle
        let source = currentURL?.absoluteString ?? ""
        _ = store.createTextNote(titled: title, in: nil, extraText: "Source: \(source)\n\n" + text)
        previewText = nil
    }
}

@MainActor
final class WebViewBridge: ObservableObject {
    @Published var isLoading = false
    weak var webView: WKWebView?

    func attach(_ webView: WKWebView) { self.webView = webView }

    func load(_ url: URL) {
        webView?.load(URLRequest(url: url))
    }

    func text(selectionOnly: Bool) async -> String? {
        guard let webView else { return nil }
        let script = selectionOnly
            ? "window.getSelection ? window.getSelection().toString() : ''"
            : "document.body ? document.body.innerText : ''"
        return await withCheckedContinuation { continuation in
            webView.evaluateJavaScript(script) { value, _ in
                continuation.resume(returning: value as? String)
            }
        }
    }
}

private struct WebView: UIViewRepresentable {
    @ObservedObject var bridge: WebViewBridge
    let url: URL?

    func makeCoordinator() -> Coordinator { Coordinator(bridge: bridge) }

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView(frame: .zero)
        webView.navigationDelegate = context.coordinator
        bridge.attach(webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        guard let url, webView.url != url else { return }
        bridge.load(url)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        let bridge: WebViewBridge

        init(bridge: WebViewBridge) { self.bridge = bridge }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            bridge.isLoading = true
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            bridge.isLoading = false
        }
    }
}

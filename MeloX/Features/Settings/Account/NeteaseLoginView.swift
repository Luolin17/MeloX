import SwiftUI
import WebKit

struct NeteaseLoginView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Environment(LibraryStore.self) private var library

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                NeteaseLoginModernWebView()
            } else {
                NeteaseLoginLegacyContainerView()
            }
        }
        .navigationTitle("ui.settings.account.login")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("ui.common.cancel", role: .cancel) {
                    dismiss()
                }
            }
        }
        .task {
            await waitForAuthenticatedCookie()
        }
    }

    private func waitForAuthenticatedCookie() async {
        while !Task.isCancelled {
            if let cookieHeader = await NeteaseWebCookieStore.authenticatedCookieHeader() {
                settings.cookie = cookieHeader
                await library.refresh(force: true)
                dismiss()
                return
            }

            do {
                try await Task.sleep(for: .milliseconds(500))
            } catch {
                return
            }
        }
    }
}

@available(iOS 26.0, *)
private struct NeteaseLoginModernWebView: View {
    @State private var page: WebPage

    init() {
        _page = State(initialValue: NeteaseWebCookieStore.makePage())
    }

    var body: some View {
        WebView(page)
            .webViewBackForwardNavigationGestures(.enabled)
            .overlay(alignment: .top) {
                if page.isLoading {
                    ProgressView(value: page.estimatedProgress)
                        .progressViewStyle(.linear)
                }
            }
            .task {
                _ = page.load(NeteaseWebCookieStore.loginURL)
            }
    }
}

private struct NeteaseLoginLegacyContainerView: View {
    @State private var isLoading = true
    @State private var estimatedProgress = 0.0

    var body: some View {
        NeteaseLoginLegacyWebView(
            isLoading: $isLoading,
            estimatedProgress: $estimatedProgress
        )
        .overlay(alignment: .top) {
            if isLoading {
                ProgressView(value: estimatedProgress)
                    .progressViewStyle(.linear)
            }
        }
    }
}

private struct NeteaseLoginLegacyWebView: UIViewRepresentable {
    @Binding var isLoading: Bool
    @Binding var estimatedProgress: Double

    func makeCoordinator() -> Coordinator {
        Coordinator(isLoading: $isLoading, estimatedProgress: $estimatedProgress)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = NeteaseWebCookieStore.dataStore
        configuration.defaultWebpagePreferences.preferredContentMode = .desktop

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        context.coordinator.observe(webView)
        if let url = NeteaseWebCookieStore.loginURL {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let isLoading: Binding<Bool>
        private let estimatedProgress: Binding<Double>
        private var loadingObservation: NSKeyValueObservation?
        private var progressObservation: NSKeyValueObservation?

        init(isLoading: Binding<Bool>, estimatedProgress: Binding<Double>) {
            self.isLoading = isLoading
            self.estimatedProgress = estimatedProgress
        }

        func observe(_ webView: WKWebView) {
            loadingObservation = webView.observe(\.isLoading, options: [.initial, .new]) { [weak self] _, change in
                guard let loading = change.newValue else { return }
                Task { @MainActor [weak self] in
                    self?.isLoading.wrappedValue = loading
                }
            }
            progressObservation = webView.observe(\.estimatedProgress, options: [.initial, .new]) { [weak self] _, change in
                guard let progress = change.newValue else { return }
                Task { @MainActor [weak self] in
                    self?.estimatedProgress.wrappedValue = progress
                }
            }
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoading.wrappedValue = false
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            isLoading.wrappedValue = false
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            isLoading.wrappedValue = false
        }
    }
}

@MainActor
enum NeteaseWebCookieStore {
    static let dataStore = WKWebsiteDataStore.default()
    static let loginURL = URL(string: "https://music.163.com/#")

    @available(iOS 26.0, *)
    static func makePage() -> WebPage {
        var configuration = WebPage.Configuration()
        configuration.websiteDataStore = dataStore
        configuration.defaultNavigationPreferences.preferredContentMode = .desktop
        return WebPage(configuration: configuration)
    }

    static func authenticatedCookieHeader() async -> String? {
        let cookies = await allCookies().filter(isUsableNeteaseCookie)
        guard cookies.contains(where: { $0.name == "MUSIC_U" && !$0.value.isEmpty }) else {
            return nil
        }

        let values = cookies.reduce(into: [String: String]()) { result, cookie in
            result[cookie.name] = cookie.value
        }
        return values.keys.sorted().map { "\($0)=\(values[$0] ?? "")" }.joined(separator: "; ")
    }

    static func clear() async {
        for cookie in await allCookies() where isNeteaseCookie(cookie) {
            await dataStore.httpCookieStore.deleteCookie(cookie)
        }
    }

    private static func allCookies() async -> [HTTPCookie] {
        await withCheckedContinuation { continuation in
            dataStore.httpCookieStore.getAllCookies { cookies in
                continuation.resume(returning: cookies)
            }
        }
    }

    private static func isUsableNeteaseCookie(_ cookie: HTTPCookie) -> Bool {
        isNeteaseCookie(cookie) && (cookie.expiresDate.map { $0 > Date() } ?? true)
    }

    private static func isNeteaseCookie(_ cookie: HTTPCookie) -> Bool {
        let domain = cookie.domain
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
        return domain == "163.com" || domain.hasSuffix(".163.com")
    }
}

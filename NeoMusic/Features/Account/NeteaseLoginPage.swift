// Official-site authentication follows MeloX / NeoDizzy (GPL-3.0).
import SwiftUI
import UIKit
import WebKit

struct NeteaseLoginPage: View {
    @ObservedObject var account: NeteaseAccount
    var onClose: (() -> Void)? = nil
    let completed: () -> Void
    @StateObject private var browser = NeteaseLoginBrowser()
    @State private var loginTask: Task<Void, Never>?
    @State private var error: String?
    @State private var errorTechnicalDetails: String?
    @State private var pageError: String?
    @State private var loadID = 0
    @State private var hasAppeared = false
    @State private var checking = false

    var body: some View {
        VStack(spacing: 0) {
            if let pageError {
                VStack(alignment: .leading, spacing: 8) {
                    Text(pageError).foregroundStyle(.red)
                    Button("重新加载") {
                        self.pageError = nil
                        loadID += 1
                    }
                }
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            if let error {
                AccountErrorMessage(message: error, technicalDetails: errorTechnicalDetails)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .accessibilityIdentifier("account.login.error")
            }
            if browser.isLoading {
                ProgressView(value: browser.estimatedProgress)
                    .accessibilityLabel("正在加载网易云音乐官网")
            }
            NeteaseLoginWebView(browser: browser, loadID: loadID) { message in
                pageError = message
            }
        }
        .navigationTitle("登录网易云音乐")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(onClose != nil)
        .interactiveDismissDisabled(checking)
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭", systemImage: "xmark", action: onClose)
                        .disabled(checking)
                        .accessibilityIdentifier("account.login.close")
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    loginTask = Task { await finishLogin() }
                } label: {
                    LoginCompletionLabel(checking: checking)
                }
                .disabled(checking || account.isAuthenticating || account.isLoggingOut)
                .accessibilityIdentifier("account.login.complete")
            }
        }
        .onAppear {
            // The iOS 26 version loaded from `.task(id: loadID)`, which reran
            // (and so reloaded the page) every time the view reappeared.
            if hasAppeared {
                pageError = nil
                loadID += 1
            }
            hasAppeared = true
        }
        .onDisappear {
            let pendingLogin = loginTask
            pendingLogin?.cancel()
            browser.stopLoading()
            Task { await pendingLogin?.value }
        }
    }

    private func finishLogin() async {
        checking = true
        error = nil
        errorTechnicalDetails = nil
        defer { checking = false }
        do {
            let cookies = await browser.dataStore.httpCookieStore.allCookies()
            try Task.checkCancellation()
            let credential = try NeteaseCredential(cookies: cookies)
            try await account.completeLogin(credential: credential)
            try Task.checkCancellation()
            completed()
        } catch is CancellationError { }
        catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
            errorTechnicalDetails = (error as? NeteaseAccountError)?.technicalDetails
        }
    }
}

struct LoginCompletionLabel: View {
    let checking: Bool

    var body: some View {
        HStack(spacing: 6) {
            if checking { ProgressView().controlSize(.small) }
            Text(checking ? "正在验证登录" : "完成")
        }
        .accessibilityElement(children: .combine)
    }
}

@MainActor
private final class NeteaseLoginBrowser: ObservableObject {
    let dataStore = WKWebsiteDataStore.nonPersistent()
    @Published private(set) var isLoading = false
    @Published private(set) var estimatedProgress = 0.0
    weak var webView: WKWebView?

    func stopLoading() {
        webView?.stopLoading()
    }

    func updateLoading(isLoading: Bool, estimatedProgress: Double) {
        if self.isLoading != isLoading {
            self.isLoading = isLoading
        }
        if self.estimatedProgress != estimatedProgress {
            self.estimatedProgress = estimatedProgress
        }
    }
}

/// `WKWebView` stand-in for the iOS 26 SwiftUI `WebView`/`WebPage` pair:
/// same non-persistent data store, same desktop content mode, same URL.
private struct NeteaseLoginWebView: UIViewRepresentable {
    private static let loginURL = URL(string: "https://music.163.com/#")!

    let browser: NeteaseLoginBrowser
    let loadID: Int
    var onLoadError: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(browser: browser, onLoadError: onLoadError)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = browser.dataStore
        configuration.defaultWebpagePreferences.preferredContentMode = .desktop
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        context.coordinator.attach(to: webView)
        browser.webView = webView
        context.coordinator.loadLoginPage(in: webView, loadID: loadID)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.onLoadError = onLoadError
        if context.coordinator.lastLoadID != loadID {
            context.coordinator.loadLoginPage(in: webView, loadID: loadID)
        }
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        coordinator.detach(from: webView)
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let browser: NeteaseLoginBrowser
        var onLoadError: (String) -> Void
        private(set) var lastLoadID: Int?
        private var observations: [NSKeyValueObservation] = []

        init(browser: NeteaseLoginBrowser, onLoadError: @escaping (String) -> Void) {
            self.browser = browser
            self.onLoadError = onLoadError
        }

        func attach(to webView: WKWebView) {
            observations = [
                webView.observe(\.estimatedProgress, options: [.initial, .new]) { [weak self] webView, _ in
                    self?.publishLoadingState(of: webView)
                },
                webView.observe(\.isLoading, options: [.initial, .new]) { [weak self] webView, _ in
                    self?.publishLoadingState(of: webView)
                },
            ]
        }

        func detach(from webView: WKWebView) {
            observations.forEach { $0.invalidate() }
            observations = []
            webView.stopLoading()
            webView.navigationDelegate = nil
            webView.uiDelegate = nil
            // WebKit delegate/KVO callbacks and dismantle all run on the main thread.
            MainActor.assumeIsolated {
                if browser.webView === webView {
                    browser.webView = nil
                }
            }
        }

        func loadLoginPage(in webView: WKWebView, loadID: Int) {
            lastLoadID = loadID
            webView.load(URLRequest(url: NeteaseLoginWebView.loginURL))
        }

        private func publishLoadingState(of webView: WKWebView) {
            let isLoading = webView.isLoading
            let estimatedProgress = webView.estimatedProgress
            MainActor.assumeIsolated {
                browser.updateLoading(isLoading: isLoading, estimatedProgress: estimatedProgress)
            }
        }

        // MARK: WKNavigationDelegate

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            preferences: WKWebpagePreferences,
            decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void
        ) {
            // Keep every navigation (not just the first load) in desktop mode,
            // matching `WebPage.Configuration.defaultNavigationPreferences`.
            preferences.preferredContentMode = .desktop
            decisionHandler(.allow, preferences)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            reportLoadFailure(error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            reportLoadFailure(error)
        }

        private func reportLoadFailure(_ error: Error) {
            let nsError = error as NSError
            // Stopping a load (disappear, reload) surfaces as a cancellation,
            // which the original `load` sequence also swallowed.
            guard !(nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled) else { return }
            let message = "无法打开网易云音乐官网：\(error.localizedDescription)"
            MainActor.assumeIsolated {
                onLoadError(message)
            }
        }

        // MARK: WKUIDelegate

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            // `target="_blank"` links stay in this web view (and its cookie
            // store) instead of being dropped.
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptAlertPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping () -> Void
        ) {
            presentAlert(from: webView, message: message, configure: { alert in
                alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler() })
            }, fallback: completionHandler)
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptConfirmPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping (Bool) -> Void
        ) {
            presentAlert(from: webView, message: message, configure: { alert in
                alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
                alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler(true) })
            }, fallback: { completionHandler(false) })
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptTextInputPanelWithPrompt prompt: String,
            defaultText: String?,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping (String?) -> Void
        ) {
            presentAlert(from: webView, message: prompt, configure: { alert in
                alert.addTextField { $0.text = defaultText }
                alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(nil) })
                alert.addAction(UIAlertAction(title: "好", style: .default) { _ in
                    completionHandler(alert.textFields?.first?.text)
                })
            }, fallback: { completionHandler(nil) })
        }

        private func presentAlert(
            from webView: WKWebView,
            message: String,
            configure: (UIAlertController) -> Void,
            fallback: () -> Void
        ) {
            guard var presenter = webView.window?.rootViewController else {
                fallback()
                return
            }
            while let presented = presenter.presentedViewController {
                presenter = presented
            }
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            configure(alert)
            presenter.present(alert, animated: true)
        }
    }
}

#if DEBUG
#Preview("登录核查进度") {
    NavigationStack {
        Color(.systemBackground)
            .navigationTitle("登录网易云音乐")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {} label: { LoginCompletionLabel(checking: true) }
                        .disabled(true)
                }
            }
    }
}
#endif

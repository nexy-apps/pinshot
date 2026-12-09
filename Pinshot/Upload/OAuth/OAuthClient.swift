import AppKit
import AuthenticationServices
import os

/// OAuth 2.0 のログイン（どの保存先でも同じ部品）。
/// ログインの画面は ASWebAuthenticationSession で出し、引換券は localhost の受け口で受け取る
@MainActor
final class OAuthClient: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = OAuthClient()

    private var session: ASWebAuthenticationSession?

    /// ログインして、許可証を受け取る
    func signIn(with configuration: OAuthConfiguration, for destination: UploadDestinationID) async throws -> OAuthToken {
        let pkce = PKCE.generate()
        let state = PKCE.randomURLSafeString(byteCount: 16)
        switch configuration.redirect {
        case .loopback(let ports, let path):
            guard let receiver = await LoopbackReceiver.start(ports: ports, path: path) else {
                throw UploadError.loopbackUnavailable
            }
            defer { receiver.stop() }
            let redirectURI = OAuthRedirect.loopbackURI(port: receiver.port, path: path)
            let url = configuration.authorizationURL(redirectURI: redirectURI, state: state, pkce: pkce)
            let callback = try await authorize(url, receiver: receiver)
            let code = try Self.code(from: callback, expectedState: state)
            return try await exchange(code: code, pkce: pkce, redirectURI: redirectURI, configuration: configuration, for: destination)
        }
    }

    /// 許可証を取り直す
    func refresh(_ token: OAuthToken, with configuration: OAuthConfiguration, for destination: UploadDestinationID) async throws -> OAuthToken {
        guard let refreshToken = token.refreshToken else { throw UploadError.notSignedIn(destination) }
        var request = URLRequest(url: configuration.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = configuration.refreshRequestBody(refreshToken: refreshToken)
        let data: Data
        do {
            data = try await UploadHTTP.send(request, for: destination)
        } catch UploadError.server(_, let status, _) where status == 400 {
            // 取り直す許可証が取り消された・切れた
            throw UploadError.notSignedIn(destination)
        }
        let response = try UploadHTTP.decode(OAuthTokenResponse.self, from: data, for: destination)
        return response.token(keepingRefreshToken: refreshToken)
    }

    // MARK: - ログインの画面

    /// ログインの画面を出し、受け口に引換券が届いたら閉じる（利用者が画面を閉じたら、やめたことにする）
    private func authorize(_ url: URL, receiver: LoopbackReceiver) async throws -> OAuthCallback {
        NSApp.activate()
        return try await withCheckedThrowingContinuation { continuation in
            let once = OAuthOnce()
            let finish: @MainActor (Result<OAuthCallback, Error>) -> Void = { [weak self] result in
                guard once.claim() else { return }
                self?.session?.cancel()
                self?.session = nil
                continuation.resume(with: result)
            }
            // 戻り先は localhost なので、画面のほうでは受け取らない（閉じられたときだけ知らせが来る）
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: nil) { _, _ in
                Task { @MainActor in finish(.failure(UploadError.cancelled)) }
            }
            session.presentationContextProvider = self
            self.session = session
            Task {
                do {
                    let callback = try await receiver.waitForCallback()
                    finish(.success(callback))
                } catch {
                    finish(.failure(error))
                }
            }
            if !session.start() {
                finish(.failure(UploadError.cancelled))
            }
        }
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            NSApp.keyWindow ?? NSApp.windows.first { $0.isVisible && $0.canBecomeKey } ?? NSWindow()
        }
    }

    // MARK: - 引換券を許可証に替える

    private func exchange(
        code: String,
        pkce: PKCE,
        redirectURI: String,
        configuration: OAuthConfiguration,
        for destination: UploadDestinationID
    ) async throws -> OAuthToken {
        var request = URLRequest(url: configuration.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = configuration.tokenRequestBody(code: code, pkce: pkce, redirectURI: redirectURI)
        let data = try await UploadHTTP.send(request, for: destination)
        return try UploadHTTP.decode(OAuthTokenResponse.self, from: data, for: destination).token()
    }

    /// 届いた知らせから引換券を取り出す（state が違うものは、ほかから送られたものとして断る）
    private static func code(from callback: OAuthCallback, expectedState: String) throws -> String {
        switch callback {
        case .code(let code, let state):
            guard state == expectedState else { throw UploadError.cancelled }
            return code
        case .denied:
            throw UploadError.cancelled
        }
    }
}

/// 一度だけ通す印（先に来た結果だけを採用し、2 回目以降は無視する）
final class OAuthOnce: Sendable {
    private let claimed = OSAllocatedUnfairLock(initialState: false)

    func claim() -> Bool {
        claimed.withLock { state in
            guard !state else { return false }
            state = true
            return true
        }
    }
}

/// 保存先 1 つぶんのログインの状態（許可証をキーチェーンに置き、切れそうなら取り直す）
@MainActor
final class OAuthSession {
    let destination: UploadDestinationID
    let configuration: OAuthConfiguration
    /// 読んだ許可証（キーチェーンを何度も読まないよう、覚えておく）
    private let cache: KeychainTokenCache
    /// 実行中の取り直し（複数のアップロードから同時に呼ばれたときは、同じ処理に合流する）
    private var refreshTask: Task<OAuthToken, Error>?

    init(destination: UploadDestinationID, configuration: OAuthConfiguration) {
        self.destination = destination
        self.configuration = configuration
        self.cache = KeychainTokenCache(destination: destination)
    }

    var isSignedIn: Bool { cache.isSignedIn }

    func signIn() async throws {
        let token = try await OAuthClient.shared.signIn(with: configuration, for: destination)
        try cache.save(token)
    }

    /// 使える許可証（切れそうなら取り直す。取り直せなければ、ログインし直しが要る）。
    /// forceRefresh: 保存先に断られた（401）ときに、期限の前でも取り直す
    func validAccessToken(forceRefresh: Bool = false) async throws -> String {
        guard let token = cache.token else { throw UploadError.notSignedIn(destination) }
        if forceRefresh || token.needsRefresh() {
            return try await refreshedToken(from: token).accessToken
        }
        return token.accessToken
    }

    /// 実行中の取り直しがあれば待ち合わせ、なければ新しく取り直す
    private func refreshedToken(from token: OAuthToken) async throws -> OAuthToken {
        if let refreshTask {
            return try await refreshTask.value
        }
        let destination = destination
        let configuration = configuration
        let task = Task { @MainActor in
            try await OAuthClient.shared.refresh(token, with: configuration, for: destination)
        }
        refreshTask = task
        defer {
            if refreshTask == task { refreshTask = nil }
        }
        do {
            let updated = try await task.value
            try Task.checkCancellation()
            try cache.save(updated)
            return updated
        } catch UploadError.notSignedIn(let failedDestination) {
            forget()
            throw UploadError.notSignedIn(failedDestination)
        }
    }

    /// 許可証を手放す（保存先での取り消しは、保存先ごとに行う）
    func forget() {
        refreshTask?.cancel()
        refreshTask = nil
        cache.delete()
    }
}

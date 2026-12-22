import AppKit

/// アップロードの入口（どの保存先でも同じに動かす）。
/// 選んでいる保存先に上げ → 共有リンクを作り → 設定の形でクリップボードに入れ → 履歴に残し → 知らせる
@MainActor
final class UploadCenter {
    static let shared = UploadCenter()

    /// 上げている途中の数が 0 になった・0 でなくなったとき（メニューバーのアイコンを変える）
    var onActivityChange: ((Bool) -> Void)?
    /// 上げている途中の数
    private(set) var activeCount = 0 {
        didSet {
            if (activeCount > 0) != (oldValue > 0) { onActivityChange?(activeCount > 0) }
        }
    }

    /// 画像を上げて、共有リンクをコピーする（PNG にする重い処理は裏で行う）。
    /// automatic: 撮ったときに自動で上げる（つないでいなければ、確かめる画面を出さずにやめる）。
    /// notify には、進み具合と結果の知らせを渡す（浮かせた画像の上のお知らせなど）
    func shareImage(_ image: CGImage, pointSize: CGSize, automatic: Bool = false, notify: @escaping (UploadStatus) -> Void) {
        if automatic, !isReadyForAutomaticUpload {
            notify(.finished(String(localized: "自動アップロードできませんでした（アップロード先に未接続です）")))
            return
        }
        Task {
            notify(.working(String(localized: "アップロードの準備をしています…"), progress: nil))
            let data = await Task.detached(priority: .userInitiated) {
                ImageExporter.pngData(image, pointSize: pointSize)
            }.value
            guard let data else {
                notify(.finished(String(localized: "画像を用意できませんでした")))
                return
            }
            let item = UploadItem(data: data, fileName: UploadRules.fileName(kind: .image, date: Date()), kind: .image)
            await run(item, thumbnail: image, automatic: automatic, notify: notify)
        }
    }

    /// 自動で上げられる状態か（上げる先を選び、つないでいる）
    private var isReadyForAutomaticUpload: Bool {
        UploadDestinations.current?.isSignedIn == true
    }

    // MARK: - 録画を GIF にして上げる

    /// 録画を GIF にして上げ、共有リンクをコピーする（浮かせた録画の窓から）。
    /// 上げる先の大きさの上限は分からないので、Pinshot の上限（UploadRules.gifMaxBytes）を超えたら、
    /// 小さい作り方（RecordingRules.gifUploadSteps）で作り直す。上げる先に「大きすぎる」と断られたときも、小さくして上げ直す。
    /// いちばん小さくしても上げられなければ、そう知らせる。notify には、進み具合と結果を渡す（最後はいつも finished）。
    /// 録画は中身が変わらないので、同じ録画をもう同じ上げる先に上げていれば、作り直さずに、そのときのリンクをコピーする
    /// （上げる先から消したものは、上げたものの履歴からも外れるので、また上げる）
    func shareGIF(fromMovieAt movieURL: URL, notify: @escaping (UploadStatus) -> Void) {
        Task {
            // GIF を作るのは時間がかかるので、先に上げる先を選んでいて、つないでいるかを確かめる
            guard let destination = await readyDestination(automatic: false, notify: notify) else { return }
            let label = destination.id.label
            let sourceName = movieURL.lastPathComponent
            if let previous = UploadHistory.shared.latestEntry(forSource: sourceName, destination: destination.id) {
                NSPasteboard.copyString(UploadRules.clipboardText(for: previous.link, format: AppSettings.shared.shareLinkFormat))
                notify(.finished(String(localized: "アップロード済みのリンクをコピーしました")))
                return
            }
            let thumbnail = await GIFExporter.firstFrame(of: movieURL, maxSide: 480)
            let steps = RecordingRules.gifUploadSteps
            var lastBytes = 0
            for (index, settings) in steps.enumerated() {
                let isLast = index == steps.count - 1
                let making = index == 0 ? String(localized: "GIF を作っています…") : String(localized: "GIF を縮小して作り直しています…")
                notify(.working(making, progress: 0))
                let data: Data
                do {
                    data = try await Self.makeGIF(from: movieURL, settings: settings) { value in
                        notify(.working(making, progress: value))
                    }
                } catch {
                    notify(.finished(String(localized: "GIF を作れませんでした")))
                    AppAlert.inform(String(localized: "GIF を作れませんでした"), detail: error.localizedDescription)
                    return
                }
                lastBytes = data.count
                // Pinshot の上限を超えたら、小さい作り方で作り直す
                guard UploadRules.fitsGIFUpload(bytes: data.count) else { continue }
                let item = UploadItem(data: data, fileName: UploadRules.fileName(kind: .gif, date: Date()), kind: .gif)
                // 上げる先に「大きすぎる」と断られたら、小さい作り方があれば作り直して上げ直す
                if await run(item, thumbnail: thumbnail, destination: destination, automatic: false, retriesIfTooLarge: !isLast, sourceName: sourceName, notify: notify) == .tooLarge {
                    continue
                }
                return
            }
            // いちばん小さい作り方でも、Pinshot の上限を超えた・上げる先に断られた
            notify(.finished(String(localized: "GIF のサイズが大きすぎるため、アップロードできませんでした")))
            informGIFTooLarge(label: label, bytes: lastBytes)
        }
    }

    /// 録画から、settings の作り方で GIF を作り、中身を返す（作るのに使った一時ファイルは消す）
    private static func makeGIF(
        from movieURL: URL,
        settings: GIFSettings,
        progress: @escaping @MainActor @Sendable (Double) -> Void
    ) async throws -> Data {
        let temporary = try await GIFExporter.exportToTemporaryFile(videoAt: movieURL, settings: settings, progress: progress)
        return try await Task.detached(priority: .userInitiated) {
            defer { try? FileManager.default.removeItem(at: temporary) }
            return try Data(contentsOf: temporary)
        }.value
    }

    /// いちばん小さくしても上げられなかったことを、大きさ・上限と、どうすればよいかと一緒に知らせる
    private func informGIFTooLarge(label: String, bytes: Int) {
        let size = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
        let limit = ByteCountFormatter.string(fromByteCount: Int64(UploadRules.gifMaxBytes), countStyle: .file)
        AppAlert.inform(
            String(localized: "GIF のサイズが大きすぎるため、\(label) にアップロードできませんでした"),
            detail: String(localized: "最小サイズまで圧縮しても \(size) ありました（アップロードできる GIF は \(limit) まで）。録画を短くするか、範囲を小さくして録り直してください。「GIF で保存」「MP4 で保存」で書き出したファイルを別の方法で共有することもできます。")
        )
    }

    // MARK: - 上げる

    /// 上げたときの終わり方（上げる先に「大きすぎる」と断られて、呼ぶ側が作り直すときだけ tooLarge）
    private enum RunResult {
        case done
        case tooLarge
    }

    /// 上げる先を選んでいて、つないでいれば、その上げる先を返す。
    /// 選んでいなければ設定を開くよう勧め、つないでいなければつなぐ案内を出して（自動のときは出さずに）nil を返す
    private func readyDestination(automatic: Bool, notify: @escaping (UploadStatus) -> Void) async -> UploadDestination? {
        guard let destination = UploadDestinations.current else {
            notify(.finished(String(localized: "アップロード先が設定されていません")))
            if !automatic {
                openSettings(
                    String(localized: "共有リンクのアップロード先が設定されていません"),
                    detail: String(localized: "設定の「共有」でアップロード先（Gyazo など）を選んで接続してください。")
                )
            }
            return nil
        }
        if !destination.isSignedIn {
            guard !automatic, await signIn(destination) else {
                notify(.finished(String(localized: "\(destination.id.label) に接続してから、もう一度アップロードしてください")))
                return nil
            }
        }
        return destination
    }

    /// item を上げて、共有リンクをコピーする。retriesIfTooLarge なら、上げる先に「大きすぎる」と断られたときに
    /// 知らせずに tooLarge を返す（呼ぶ側が小さくして上げ直す）
    @discardableResult
    private func run(
        _ item: UploadItem,
        thumbnail: CGImage?,
        destination preResolved: UploadDestination? = nil,
        automatic: Bool,
        retriesIfTooLarge: Bool = false,
        sourceName: String? = nil,
        notify: @escaping (UploadStatus) -> Void
    ) async -> RunResult {
        let resolved: UploadDestination?
        if let preResolved {
            resolved = preResolved
        } else {
            resolved = await readyDestination(automatic: automatic, notify: notify)
        }
        guard let destination = resolved else { return .done }
        let label = destination.id.label
        if item.kind == .movie, !destination.capabilities.uploadsMovies {
            notify(.finished(String(localized: "アップロードできませんでした")))
            reportUploadConstraint(label: label, error: .unsupportedKind(destination.id, item.kind), automatic: automatic)
            return .done
        }
        guard destination.capabilities.accepts(item.kind, bytes: item.byteCount) else {
            if retriesIfTooLarge { return .tooLarge }
            notify(.finished(String(localized: "アップロードできませんでした")))
            reportUploadConstraint(label: label, error: .tooLarge(destination.id), automatic: automatic)
            return .done
        }

        let working = String(localized: "\(label) にアップロードしています…")
        notify(.working(working, progress: 0))
        activeCount += 1
        defer { activeCount -= 1 }
        // 送った割合を、1% ずつ知らせる（細かく知らせすぎないように）
        let reporter = ProgressReporter { value in notify(.working(working, progress: value)) }
        do {
            let file = try await destination.upload(item) { value in
                Task { @MainActor in reporter.report(value) }
            }
            notify(.working(String(localized: "リンクを作成しています…"), progress: nil))
            let link = try await destination.shareLink(for: file)
            let text = UploadRules.clipboardText(for: link, format: AppSettings.shared.shareLinkFormat)
            NSPasteboard.copyString(text)
            UploadHistory.shared.add(remote: file, link: link, kind: item.kind, fileName: item.fileName, thumbnail: thumbnail, sourceName: sourceName)
            notify(.finished(String(localized: "リンクをコピーしました")))
            UploadNotifier.shared.notify(title: String(localized: "\(label) のリンクをコピーしました"), body: text, link: link.pageURL)
        } catch UploadError.tooLarge where retriesIfTooLarge {
            // 呼ぶ側が小さくして上げ直す
            return .tooLarge
        } catch UploadError.cancelled {
            notify(.finished(String(localized: "キャンセルしました")))
        } catch UploadError.notSignedIn {
            notify(.finished(String(localized: "\(label) に再接続してください")))
            let title = String(localized: "\(label) に再接続してください")
            let detail = String(localized: "認証の有効期限が切れたか、取り消されました。接続し直してから、もう一度アップロードしてください。")
            if automatic {
                // 撮るたびに画面を止めないよう、自動のときは通知で知らせる（ほかの失敗と同じ）
                UploadNotifier.shared.notify(title: title, body: detail)
            } else {
                openSettings(title, detail: detail)
            }
        } catch {
            notify(.finished(String(localized: "アップロードできませんでした")))
            if automatic {
                // 撮るたびに画面を止めないよう、自動のときは通知で知らせる
                UploadNotifier.shared.notify(title: String(localized: "\(label) にアップロードできませんでした"), body: error.localizedDescription)
            } else {
                AppAlert.inform(String(localized: "\(label) にアップロードできませんでした"), detail: error.localizedDescription)
            }
        }
        return .done
    }

    /// ログインしていなければ、ログインしてもらう（できたら true）
    private func signIn(_ destination: UploadDestination) async -> Bool {
        switch destination.signInStyle {
        case .oauth:
            do {
                try await destination.signIn()
                return true
            } catch UploadError.cancelled {
                return false
            } catch {
                AppAlert.inform(String(localized: "\(destination.id.label) にログインできませんでした"), detail: error.localizedDescription)
                return false
            }
        case .pastedToken:
            // つなぐまでの手順を、案内の窓で進めてもらう（つないだら、もう一度上げてもらう）
            destination.presentSetup()
            return false
        }
    }

    private func reportUploadConstraint(label: String, error: UploadError, automatic: Bool) {
        if automatic {
            UploadNotifier.shared.notify(title: String(localized: "\(label) にアップロードできませんでした"), body: error.localizedDescription)
        } else {
            AppAlert.inform(error.localizedDescription)
        }
    }

    private func openSettings(_ message: String, detail: String) {
        AppAlert.confirm(message, detail: detail, confirmTitle: String(localized: "設定を開く")) {
            SettingsWindowController.shared.show(tab: .share)
        }
    }
}

/// 送った割合を、1% 進むごとに知らせる
@MainActor
private final class ProgressReporter {
    private let onReport: (Double) -> Void
    private var last = -1.0

    init(_ onReport: @escaping (Double) -> Void) {
        self.onReport = onReport
    }

    func report(_ value: Double) {
        guard value - last >= 0.01 || value >= 1 else { return }
        last = value
        onReport(value)
    }
}

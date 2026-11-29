import AppKit
import os

/// Pinshot を開き直す（設定の「一般」で言語を変えたとき・画面収録を許可したあと。macOS は起動したときに言語と許可を決めるため）
///
/// 新しい Pinshot を開いてから、いまの Pinshot を終了する（終了するときに、浮かせている画像を保存する）。
/// 新しい Pinshot は、前の Pinshot が終わるのを待ってから動き始める（保存し終える前の画像を読まないように。
/// ショートカットやメニューバーのアイコンも、2 つが同時に動かないように）。
enum AppRelaunch {
    private static let logger = Logger(pinshot: "app")

    /// 新しい Pinshot に、待つ相手（いまの Pinshot のプロセス番号）を伝える起動の引数
    private static let waitArgument = "--wait-for-pid"

    /// 前の Pinshot を待つ長さの上限（終了が止まっても、いつまでも動き出さないことがないように）
    private static let waitLimit: Duration = .seconds(10)

    /// 新しい Pinshot を開いて、いまの Pinshot を終了する
    @MainActor
    static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.arguments = [waitArgument, String(ProcessInfo.processInfo.processIdentifier)]
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            DispatchQueue.main.async {
                if let error {
                    // 開けなかったときは終了しない（浮かせている画像が消えたように見えないように）
                    logger.error("開き直せませんでした: \(error.localizedDescription, privacy: .public)")
                    NSSound.beep()
                    return
                }
                NSApp.terminate(nil)
            }
        }
    }

    /// 開き直したときは、前の Pinshot が終わるまで待つ（ふつうに開いたときは、すぐ戻る）
    @MainActor
    static func waitForPreviousInstance() async {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: waitArgument),
              index + 1 < arguments.count,
              let pid = pid_t(arguments[index + 1])
        else { return }

        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: waitLimit)
        while let previous = NSRunningApplication(processIdentifier: pid), !previous.isTerminated {
            guard clock.now < deadline else {
                logger.error("前の Pinshot が終わらないまま、開き直しました")
                return
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}

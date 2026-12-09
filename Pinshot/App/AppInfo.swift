import Foundation
import os

extension Logger {
    /// Pinshot の記録（Console や make update-test-log では、subsystem「app.nexy.Pinshot」で探す）
    ///
    /// subsystem は、更新の試験用アプリ（ID が違う）でも同じにしておく（記録を同じ条件で探せるように）。
    init(pinshot category: String) {
        self.init(subsystem: "app.nexy.Pinshot", category: category)
    }
}

extension Bundle {
    /// 版（CFBundleShortVersionString。例: 0.5.0）
    var shortVersion: String? {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    /// ビルド番号（CFBundleVersion。Sparkle は、これで新旧を比べる）
    var buildNumber: String? {
        object(forInfoDictionaryKey: "CFBundleVersion") as? String
    }

    /// 画面に出すアプリの名前（CFBundleDisplayName。開発版は「Pinshot Dev」、試験用は「Pinshot UpdateTest」）
    var displayName: String {
        (object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? "Pinshot"
    }

    /// 版の番号の表示（β 版なら「0.4.0 (β 版)」）。版は Info.plist の CFBundleShortVersionString、
    /// β 版かは PinshotIsBeta（どちらも project.yml で決める）
    var versionText: String {
        let number = shortVersion ?? "—"
        return object(forInfoDictionaryKey: "PinshotIsBeta") as? Bool == true ? String(localized: "\(number) (β 版)") : number
    }
}

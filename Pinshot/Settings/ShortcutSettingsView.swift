import AppKit
import SwiftUI

/// ショートカット
struct ShortcutSettingsView: View {
    @ObservedObject var settings: AppSettings
    let recorder: ShortcutRecorderModel

    var body: some View {
        SettingsPane {
            Section {
                rows(for: ShortcutAction.captureActions)
            } header: {
                SettingTitle("キャプチャ", info: "ボタンをクリックしてからキーを押すと割り当てられます（⌘・⌥・⌃ のいずれかと組み合わせます）。どのアプリを使っていても有効です。")
            }
            Section("録画") {
                rows(for: ShortcutAction.recordActions)
            }
            Section("浮かせた画像") {
                rows(for: ShortcutAction.pinActions)
            }
            Section {
                rows(for: ShortcutAction.historyActions)
            } header: {
                Text("履歴")
            } footer: {
                HStack {
                    Spacer()
                    Button("初期設定に戻す") {
                        recorder.stop()
                        settings.resetShortcuts()
                    }
                    .controlSize(.small)
                    .hoverRole()
                }
            }
        }
        .onDisappear { recorder.stop() }
    }

    private func rows(for actions: [ShortcutAction]) -> some View {
        ForEach(actions) { action in
            LabeledContent {
                ShortcutRecorder(settings: settings, model: recorder, action: action)
            } label: {
                Label {
                    Text(action.label)
                } icon: {
                    Image(systemName: action.symbolName)
                }
            }
        }
    }
}

/// クリックしてからキーを押すと、そのキーをショートカットとして記録する
struct ShortcutRecorder: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var model: ShortcutRecorderModel
    @ObservedObject private var runtime = ShortcutRuntimeState.shared
    let action: ShortcutAction

    private var isRecording: Bool { runtime.recordingAction == action }

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 6) {
                Button {
                    model.toggle(action)
                } label: {
                    buttonText
                        .foregroundStyle(settings.shortcut(for: action) == nil && !isRecording ? .secondary : .primary)
                        .frame(minWidth: 130)
                }
                .hoverRole()
                Button {
                    model.stop()
                    settings.setShortcut(nil, for: action)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("ショートカットを解除")
                .hoverRole(settings.shortcut(for: action) == nil ? .inactive : .pressable)
                .disabled(settings.shortcut(for: action) == nil)
                .opacity(settings.shortcut(for: action) == nil ? 0.3 : 1)
            }
            if let message = model.message, message.action == action {
                SettingsNote(message.text)
            } else if runtime.unavailableShortcuts.contains(action), !isRecording {
                // ほかのアプリが同じキーを使っていると、登録できない
                Label("ほかのアプリで使用中のため使えません", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }

    /// 記録のボタンの文字（記録中は案内、割り当てていれば ⇧⌘2 などのキーの記号、なければ「なし」）
    private var buttonText: Text {
        if isRecording { return Text("キーを押してください…") }
        if let shortcut = settings.shortcut(for: action) { return Text(verbatim: shortcut.displayString) }
        return Text("なし")
    }
}

/// ショートカットの記録（操作ごと）
@MainActor
final class ShortcutRecorderModel: ObservableObject {
    /// 記録の案内や、ほかの操作から外したことを知らせる文（どの操作の行に出すか）
    @Published private(set) var message: (action: ShortcutAction, text: LocalizedStringResource)?
    /// 設定のウィンドウ。記録するのは、このウィンドウで押したキーだけ（ほかのウィンドウのキーは横取りしない）
    weak var window: NSWindow?
    private let settings: AppSettings
    private let runtime: ShortcutRuntimeState
    private var monitor: Any?

    init(settings: AppSettings, runtime: ShortcutRuntimeState? = nil) {
        self.settings = settings
        self.runtime = runtime ?? .shared
    }

    func toggle(_ action: ShortcutAction) {
        if runtime.recordingAction == action {
            stop()
        } else {
            start(action)
        }
    }

    func start(_ action: ShortcutAction) {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        runtime.recordingAction = action
        message = (action, "esc でキャンセル")
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if let window = self.window, event.window !== window { return event }
            if event.keyCode == KeyCode.escape {
                self.stop()
                return nil
            }
            guard let shortcut = Shortcut(event: event) else {
                self.message = (action, "⌘・⌥・⌃ のどれかと一緒に押してください")
                return nil
            }
            let removed = self.settings.setShortcut(shortcut, for: action)
            self.stop()
            if let removed {
                self.message = (action, "「\(removed.label)」の割り当てを解除して、ここに設定しました")
            }
            return nil
        }
    }

    func stop() {
        guard monitor != nil || message != nil || runtime.recordingAction != nil else { return }
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        message = nil
        if runtime.recordingAction != nil {
            runtime.recordingAction = nil
        }
    }
}

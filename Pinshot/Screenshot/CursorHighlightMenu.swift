import AppKit
import SwiftUI

/// 「カーソル」の選択肢（バーのボタンの上に出す。オン・オフ、色、大きさ）。
/// 続けて選べるように、選んでも閉じない。オフのときも色と大きさは押せて、選ぶとオンになる
struct CursorHighlightMenu: View {
    @ObservedObject var settings = AppSettings.shared
    /// 部品からマウスが離れたときに戻すカーソル（キャプチャ用のカーソル）
    let exitCursor: NSCursor

    var body: some View {
        VStack(spacing: 4) {
            row(Text("カーソルを強調").fontWeight(.semibold)) {
                Toggle("カーソルを強調", isOn: $settings.highlightsCursor)
                    .toggleStyle(BarSwitchStyle())
                    .hoverRole(exit: exitCursor)
            }
            row(Text("色")) {
                HStack(spacing: 4) {
                    ForEach(CursorHighlightColor.allCases) { colorButton($0) }
                }
            }
            row(Text("大きさ")) {
                HStack(spacing: 0) {
                    ForEach(CursorHighlightSize.allCases) { sizeButton($0) }
                }
                .padding(2)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.15)))
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        // 英語など、大きさの名前が長い言葉では、中身に合わせて広げる
        .frame(minWidth: 260)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.82)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.15)))
        .fixedSize()
    }

    private func row(_ title: Text, @ViewBuilder content: () -> some View) -> some View {
        HStack {
            title
            Spacer(minLength: 16)
            content()
        }
        .frame(minHeight: 30)
    }

    /// 色の丸（選んでいる色は、白い輪で囲む）
    private func colorButton(_ color: CursorHighlightColor) -> some View {
        let isSelected = settings.cursorHighlightColor == color
        return Button { settings.chooseCursorHighlight(color: color) } label: {
            Circle()
                .fill(Color(nsColor: color.rgba.nsColor))
                .frame(width: 18, height: 18)
                .padding(4)
                .overlay(Circle().strokeBorder(Color.white.opacity(isSelected ? 1 : 0), lineWidth: 2))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(color.label))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .hoverRole(exit: exitCursor)
    }

    private func sizeButton(_ size: CursorHighlightSize) -> some View {
        let isSelected = settings.cursorHighlightSize == size
        return Button { settings.chooseCursorHighlight(size: size) } label: {
            Text(size.label)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(isSelected ? Color.accentColor : Color.white.opacity(0.001))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .hoverRole(exit: exitCursor)
    }
}

/// オンのとき、いつもアクセント色にするスイッチ。
/// 範囲を選ぶ画面はアプリを前に出さずに使うので、標準のスイッチだと、オンでも灰色になって見分けにくい
private struct BarSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule()
                .fill(configuration.isOn ? Color.accentColor : Color.white.opacity(0.3))
                .frame(width: 36, height: 21)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle().fill(.white).padding(2)
                }
                .contentShape(Rectangle())
                .animation(.easeOut(duration: 0.15), value: configuration.isOn)
        }
        .buttonStyle(.plain)
        // 読み上げでは、標準のスイッチと同じに扱う
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

import SwiftUI

/// アイコンの枠と ▾ の枠を並べたボタン。アイコンを押すと primaryAction（なければメニュー）、▾ でメニュー。
/// アイコンは固定の幅の枠の真ん中に置くので、アイコンが変わっても ▾ の位置は変わらない
private struct SplitMenuButton<Icon: View>: View {
    let hint: LocalizedStringResource
    var isSelected = false
    var primaryAction: (@MainActor () -> Void)?
    let menu: @MainActor () -> [MenuEntry]
    @ViewBuilder var icon: Icon

    var body: some View {
        HStack(spacing: 0) {
            Button {
                if let primaryAction {
                    primaryAction()
                } else {
                    PopupMenu.popUp(menu())
                }
            } label: {
                icon
                    .frame(width: ToolbarMetrics.iconWidth, height: ToolbarMetrics.cell.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                PopupMenu.popUp(menu())
            } label: {
                Image(systemName: "chevron.down")
                    .font(ToolbarMetrics.chevronFont)
                    .foregroundStyle(isSelected ? ToolbarMetrics.selectedForeground.opacity(0.85) : Color.secondary)
                    .frame(width: ToolbarMetrics.chevronWidth, height: ToolbarMetrics.cell.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(width: ToolbarMetrics.groupCellWidth, height: ToolbarMetrics.cell.height)
        .background(
            RoundedRectangle(cornerRadius: ToolbarMetrics.cellCorner)
                .fill(isSelected ? ToolbarMetrics.selectedFill : .clear)
        )
        .hoverHint(hint)
        .hoverRole()
    }
}

/// 似たツールをまとめたボタン（押すと最後に使ったツール、▾ でほかのツール）
struct ToolGroupButton: View {
    @ObservedObject var state: EditorState
    let group: ToolGroup

    private var current: Tool { state.lastToolInGroup[group] ?? group.tools[0] }
    private var isSelected: Bool { group.tools.contains(state.tool) }

    /// 組のツールの名前とキーを「・」でつないだ一覧（つなぎ方も訳す）
    private var toolList: String {
        let names = group.tools.map { String(localized: $0.labelWithShortcut) }
        return names.dropFirst().reduce(names.first ?? "") { String(localized: "\($0)・\($1)") }
    }

    var body: some View {
        if group.tools.count == 1 {
            ToolButton(state: state, tool: group.tools[0])
        } else {
            SplitMenuButton(
                hint: "\(group.label)：押すと「\(current.labelWithShortcut)」、▾ で \(toolList) から選ぶ",
                isSelected: isSelected,
                primaryAction: { state.tool = current },
                menu: {
                    group.tools.map { tool in
                        .item(
                            title: String(localized: tool.labelWithShortcut),
                            image: NSImage(systemSymbolName: tool.symbolName, accessibilityDescription: String(localized: tool.label)),
                            isChecked: state.tool == tool
                        ) { state.tool = tool }
                    }
                }
            ) {
                Image(systemName: current.symbolName)
                    .font(ToolbarMetrics.iconFont)
                    .foregroundStyle(isSelected ? ToolbarMetrics.selectedForeground : Color.primary)
            }
        }
    }
}

/// 色のボタン（押すと色の一覧）
struct ColorMenuButton: View {
    @ObservedObject var state: EditorState

    var body: some View {
        SplitMenuButton(
            hint: "色：\(state.color.name)（押すと色の一覧。1〜6 キーでも選べる）",
            menu: {
                var entries: [MenuEntry] = (RGBAColor.palette + state.customColors).map { color in
                    .item(title: color.name, image: color.swatchImage(diameter: 12), isChecked: state.color == color) {
                        state.color = color
                    }
                }
                entries.append(.separator)
                entries.append(.item(title: String(localized: "オリジナルの色…")) { ColorPanelController.shared.open(for: state) })
                return entries
            }
        ) {
            ColorSwatchView(color: state.color, size: ToolbarMetrics.swatchSize)
        }
    }
}

/// 背景のボタン。押すと、ツールバーの 2 行目に背景のオプション（付ける・外す・色・余白・角の丸み・影）を出す（もう一度押すと閉じる）
struct BackdropButton: View {
    @ObservedObject var state: EditorState

    var body: some View {
        ToolbarIconButton(
            symbol: "photo.artframe",
            hint: "背景：押すと、下の行で背景を付ける・外す、色・余白・角の丸み・影を選べる（書き出しも同じ見た目）",
            isSelected: state.showsBackdropOptions
        ) {
            state.showsBackdropOptions.toggle()
        }
    }
}

/// メニューに出す丸い色見本を作る共通ヘルパー
private func makeSwatchImage(diameter: CGFloat, fill: @escaping (NSBezierPath) -> Void) -> NSImage {
    let size = NSSize(width: diameter + 2, height: diameter + 2)
    return NSImage(size: size, flipped: false) { rect in
        let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1))
        fill(circle)
        NSColor.labelColor.withAlphaComponent(0.25).setStroke()
        circle.lineWidth = 1
        circle.stroke()
        return true
    }
}

extension RGBAColor {
    /// メニューに出す、色の丸い見本
    func swatchImage(diameter: CGFloat) -> NSImage {
        makeSwatchImage(diameter: diameter) { circle in
            self.nsColor.setFill()
            circle.fill()
        }
    }
}

extension ExportBackground {
    /// メニューに出す、背景の丸い見本（グラデーションは左上から右下へ）
    func swatchImage(diameter: CGFloat) -> NSImage {
        let colors = self.colors.map(\.nsColor)
        return makeSwatchImage(diameter: diameter) { circle in
            if colors.count >= 2, let gradient = NSGradient(colors: colors) {
                gradient.draw(in: circle, angle: -45)
            } else {
                (colors.first ?? .white).setFill()
                circle.fill()
            }
        }
    }
}

/// SwiftUI ツールバー用の丸い色見本
struct ColorSwatchView: View {
    let color: RGBAColor
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(Color(nsColor: color.nsColor))
            .frame(width: size, height: size)
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 1))
    }
}

/// スタイルのボタン（保存したスタイルを名前で呼び出す・保存する・名前を変える・上書き・消す）
struct PresetMenuButton: View {
    @ObservedObject var state: EditorState
    @ObservedObject var store = StylePresetStore.shared

    var body: some View {
        ToolbarIconButton(symbol: "paintpalette", hint: "スタイル：保存した色・太さ・オプションを名前で呼び出す・保存する") {
            PopupMenu.popUp(entries)
        }
    }

    private var entries: [MenuEntry] {
        let presets = store.presets
        var entries: [MenuEntry] = presets.map { preset in
            .item(title: preset.name, image: preset.color.withAlpha(CGFloat(preset.opacity)).swatchImage(diameter: 12)) {
                state.apply(preset)
            }
        }
        if presets.isEmpty {
            entries.append(.disabled(title: String(localized: "保存したスタイルはありません")))
        }
        entries.append(.separator)
        entries.append(.item(title: String(localized: "いまのスタイルを保存…")) {
            TextInputController.shared.show(initial: store.suggestedName, width: 220, placeholder: String(localized: "スタイルの名前")) { text in
                let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return false }
                store.add(state.makePreset(name: name))
                return true
            }
        })
        if !presets.isEmpty {
            entries.append(.submenu(title: String(localized: "名前を変える"), entries: presets.map { preset in
                .item(title: preset.name) {
                    TextInputController.shared.show(initial: preset.name, width: 220, placeholder: String(localized: "スタイルの名前")) { text in
                        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !name.isEmpty else { return false }
                        store.rename(preset.id, to: name)
                        return true
                    }
                }
            }))
            entries.append(.submenu(title: String(localized: "いまのスタイルで上書き"), entries: presets.map { preset in
                .item(title: preset.name) { store.overwrite(preset.id, with: state.makePreset(name: preset.name)) }
            }))
            entries.append(.submenu(title: String(localized: "削除"), entries: presets.map { preset in
                .item(title: preset.name) { store.remove(preset.id) }
            }))
        }
        return entries
    }
}

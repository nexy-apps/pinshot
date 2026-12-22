import AppKit
import AVKit
import SwiftUI

/// 録画の窓の中身。浮かせた画像と同じ見た目にする：動画の左上の外側に閉じるボタン（×）、
/// 動画の下（間 6pt）に黒い半透明の台の操作バー、乗せている間は動画に細い白い枠、知らせは動画の真ん中
struct RecordingPlayerView: View {
    /// 閉じるボタン（直径 20）を、丸の縁が動画の角にほぼ触れるところに出すための余白（浮かせた画像と同じ置き方）
    static let closeInset: CGFloat = 18
    /// 動画と操作バーの間（浮かせた画像と同じ）
    static let barGap: CGFloat = 6

    @ObservedObject var model: RecordingPlayerModel
    @ObservedObject private var settings = AppSettings.shared
    let videoSize: NSSize

    var body: some View {
        VStack(spacing: Self.barGap) {
            video
            bar
        }
        // 閉じるボタンを、動画の左上の外側に出す分の余白（左右は同じにして、操作バーを動画の真ん中にそろえる）
        .padding(.top, Self.closeInset)
        .padding(.horizontal, Self.closeInset)
    }

    /// 動画（上をドラッグすると窓ごと動く。乗せている間は細い白い枠）
    private var video: some View {
        PlayerLayerView(player: model.player)
            .frame(width: videoSize.width, height: videoSize.height)
            .background(Color.black)
            // 浮かせた画像と同じく、動画にだけ影を付ける（操作バーには付けない）
            .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
            // 動画の上をドラッグすると、窓ごと動く（動画の部品がマウスを受け取ってしまうため、上に重ねる）
            .overlay(dragArea.hoverRole(.movable))
            .overlay(Rectangle().strokeBorder(Color.white.opacity(model.isHoveringVideo ? 0.8 : 0), lineWidth: 1))
            .overlay { noticeView }
            .overlay(alignment: .topLeading) {
                RecordingCloseButton(action: model.close)
                    .frame(width: 20, height: 20)
                    .offset(x: -Self.closeInset, y: -Self.closeInset)
            }
            .onHover { model.isHoveringVideo = $0 }
    }

    /// 下の操作バー（浮かせた画像の操作バーと同じ色の台・同じボタン）。ボタンが多いので 2 行にする（1 行目は見る、2 行目は渡す）。
    /// 台の何もない所をドラッグしても、窓ごと動く
    private var bar: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(alignment: .leading, spacing: 3) {
            playbackRow
            // 2 行の間のうすい線（台の端から端まで）
            Rectangle()
                .fill(Color.white.opacity(0.15))
                .frame(height: 1)
                .padding(.horizontal, 4)
            actionRow
        }
        .padding(3)
        .background(shape.fill(Color.black.opacity(0.6)))
        .overlay(shape.strokeBorder(Color.white.opacity(0.25)))
        // 2 行目（渡す操作）の長さに合わせ、1 行目は再生の位置のつまみを伸ばして同じ幅にする
        .fixedSize()
        // 台の何もない所（縁まで）をドラッグしても、窓ごと動く（ボタン・つまみは、その上で押せる）
        .background(dragArea.clipShape(shape).hoverRole(.movable))
    }

    /// 1 行目（見る）: 動かすつまみ・再生 / 一時停止・時間・位置のつまみ・音
    private var playbackRow: some View {
        HStack(spacing: 2) {
            moveHandle
            QuickActionDivider()
            QuickActionButton(
                symbol: model.isPlaying ? "pause.fill" : "play.fill",
                help: model.isPlaying ? "一時停止" : "再生（最後まで再生すると最初から繰り返す）",
                action: model.togglePlay
            )
            Text(verbatim: "\(RecordingRules.elapsedText(model.currentTime)) / \(RecordingRules.elapsedText(model.duration))")
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                // 長さが 10 分（上限）になっても、バーの幅が変わらないように
                .frame(width: 80)
            let maxDuration = max(model.duration, 0.01)
            Slider(
                value: Binding(get: { min(max(model.currentTime, 0), maxDuration) }, set: { model.scrub(to: $0) }),
                in: 0...maxDuration,
                onEditingChanged: { editing in editing ? model.beginScrub() : model.endScrub() }
            )
            .controlSize(.mini)
            .tint(.white)
            // 2 行目の幅まで伸ばす（短くても 120）
            .frame(minWidth: 120, idealWidth: 120, maxWidth: .infinity)
            .padding(.horizontal, 4)
            .hoverHint("ドラッグで再生位置を移動")
            .hoverRole()
            muteButton
        }
    }

    /// 2 行目（渡す）: コピー（MP4 | GIF）・保存（MP4 | GIF）・共有リンク・Finder で表示・履歴
    private var actionRow: some View {
        HStack(spacing: 2) {
            // 録画そのものを渡す（コピー・保存）は、どちらも「印 + MP4 | GIF」の枠だけの台にそろえる。
            // 共有リンクも、同じ枠だけの台にそろえる（リンクの印と、上げる先の名前で見分ける）
            formatPair(
                symbol: "doc.on.doc",
                mp4: ("動画（MP4）をクリップボードにコピー（ファイルとして貼り付け可能）", model.copy),
                gif: ("GIF を作成してクリップボードにコピー（画像やファイルとして貼り付け可能・音声なし）", model.copyGIF),
                gifBusy: model.isCopyingGIF,
                gifDisabled: model.isMakingGIF
            )
            formatPair(
                symbol: "square.and.arrow.down",
                mp4: ("動画（MP4）として保存（保存設定に従う）", model.saveMovie),
                gif: ("GIF を作成して保存（音声なし・長い録画はフレーム数を抑えて軽量化）", model.saveGIF),
                gifBusy: model.gifProgress != nil,
                gifDisabled: model.isMakingGIF
            )
            linkButton
            QuickActionDivider()
            QuickActionButton(symbol: "folder", help: "Finder で表示", action: model.revealInFinder)
            QuickActionDivider()
            // 浮かせた画像の操作バーと同じく、右端に履歴を置く
            QuickActionButton(symbol: "clock.arrow.circlepath", help: "履歴（この録画を選択した状態で一覧を開く）", action: model.openHistory)
        }
    }

    /// 動かすつまみ ✙（浮かせた画像の操作バーと同じく、左端に置く）。動画の上・バーの何もない所をドラッグしても動く
    private var moveHandle: some View {
        QuickActionMoveIcon()
            .overlay(dragArea)
            .hoverHint("ドラッグで録画ウィンドウを移動（動画上やバーの余白のドラッグでも移動可能）")
            .hoverRole(.movable)
    }

    /// ドラッグで窓ごと動かす部品（動画の上・バーの何もない所・✙ に重ねる）。右クリックで、操作バーと同じ操作のメニューを出す
    private var dragArea: WindowDragArea {
        WindowDragArea(menu: { model.makeContextMenu() })
    }

    /// 録画を MP4 か GIF で渡す台（枠だけの台に、何をするかの印と「MP4 | GIF」を並べる。コピーと保存で同じ形）。
    /// GIF は作るのに時間がかかるので、作っている間は「…」にして押せなくする（進み具合は、動画の上の知らせに出す）
    private func formatPair(
        symbol: String,
        mp4: (help: LocalizedStringResource, action: () -> Void),
        gif: (help: LocalizedStringResource, action: () -> Void),
        gifBusy: Bool,
        gifDisabled: Bool
    ) -> some View {
        HStack(spacing: 0) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.leading, 8)
                .padding(.trailing, 2)
            formatSegment("MP4", help: mp4.help, action: mp4.action)
            Rectangle().fill(Color.white.opacity(0.35)).frame(width: 1, height: 12)
            formatSegment(gifBusy ? "…" : "GIF", help: gif.help, action: gif.action)
                .disabled(gifDisabled)
                .opacity(gifDisabled && !gifBusy ? 0.5 : 1)
        }
        .barOutline()
    }

    private func formatSegment(_ title: String, help: LocalizedStringResource, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .barLabel()
                .frame(width: 34, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverHint(help)
        .hoverRole()
    }

    /// 上げる先（Gyazo）に GIF を上げて、共有リンクをコピー（コピー・保存と同じ枠だけの台に、リンクの印と上げる先の名前）
    private var linkButton: some View {
        let currentDestination = settings.uploadDestination.flatMap(UploadDestinations.destination(for:))
        let label = currentDestination?.id.label ?? String(localized: "リンク")
        let hint: LocalizedStringResource
        if let destName = currentDestination?.id.label {
            hint = "GIF に変換して \(destName) にアップロードし、共有リンクをコピー（音声なし・2 回目以降は前回のリンクをコピー）"
        } else {
            hint = "GIF に変換してアップロードし、共有リンクをコピー（アップロード先は設定の「共有」で選択）"
        }
        return Button(action: model.uploadGIF) {
            Label(label, systemImage: "link")
                .labelStyle(.titleAndIcon)
                .barLabel()
                .padding(.horizontal, 9)
                .barOutline()
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(model.isUploading)
        .opacity(model.isUploading ? 0.5 : 1)
        .hoverHint(hint)
        .hoverRole()
    }

    /// 音を出す・消す（音の入っていない録画では押せない。録画ごとにバーの幅が変わらないよう、いつも出しておく）
    private var muteButton: some View {
        QuickActionButton(
            symbol: model.hasAudio && !model.isMuted ? "speaker.wave.2.fill" : "speaker.slash.fill",
            help: model.hasAudio ? (model.isMuted ? "音を出す" : "音を消す") : "この録画には音声が含まれていません（範囲選択バーまたはメニューバーの「録画の音」で設定できます）",
            action: model.toggleMute
        )
        .opacity(model.hasAudio ? 1 : 0.4)
    }

    /// 操作したあとの短い知らせ（浮かせた画像のお知らせと同じく、動画の真ん中に出す）
    @ViewBuilder
    private var noticeView: some View {
        if let notice = model.notice {
            Text(notice)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.7)))
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }
}

/// 閉じるボタン（浮かせた画像の左上の外側の × と同じ部品）
private struct RecordingCloseButton: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> PinCloseButton {
        let button = PinCloseButton(frame: NSRect(x: 0, y: 0, width: 20, height: 20))
        button.hint = String(localized: "閉じる（録画は「履歴」に残ります）")
        button.onClick = action
        return button
    }

    func updateNSView(_ button: PinCloseButton, context: Context) {
        button.onClick = action
    }
}

/// 動画だけを映す（再生の操作は出さない。くり返し再生する）
private struct PlayerLayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        view.player = player
    }
}

/// 録画の窓の操作バーの、枠だけの台（コピー・保存の「MP4 | GIF」と、共有リンク）の見た目
private extension View {
    /// 台の上の文字
    func barLabel() -> some View {
        font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
    }

    /// 枠だけの台（高さをそろえ、細い白い枠で囲む）
    func barOutline() -> some View {
        frame(height: 22)
            .background(Capsule().strokeBorder(Color.white.opacity(0.4)))
    }
}

#if os(iOS)
import MediaPlayer
import SwiftUI
import WatchCore

/// Follows the song playing in Apple Music on this iPhone.
/// Apple gives apps no access to songs played by other apps, or to what plays on the watch.
@MainActor
@Observable
final class MusicModel {
    /// A copy of the song's details. Keeping the MPMediaItem itself crashes: observation compares
    /// the old item with the new one, and MediaPlayer's comparison fails on an item it has dropped.
    struct Song {
        let title: String?
        let artist: String?
        let album: String?
        let length: TimeInterval
        let cover: UIImage?

        init(_ item: MPMediaItem) {
            title = item.title
            artist = item.artist
            album = item.albumTitle
            length = Playback.position(item.playbackDuration, in: .greatestFiniteMagnitude)
            cover = item.artwork?.image(at: CGSize(width: 600, height: 600))
        }
    }

    private(set) var song: Song?
    private(set) var isPlaying = false
    private(set) var isDenied = false

    @ObservationIgnored private var player: MPMusicPlayerController?

    func start() async {
        guard player == nil else { return update() }
        let status = await MPMediaLibrary.requestAuthorization()
        isDenied = status != .authorized
        guard !isDenied, player == nil else { return }
        player = .systemMusicPlayer
        player?.beginGeneratingPlaybackNotifications()
        update()
    }

    func update() {
        guard let player else { return }
        song = player.nowPlayingItem.map(Song.init)
        isPlaying = player.playbackState == .playing
    }

    var length: TimeInterval { song?.length ?? 0 }
    var position: TimeInterval { Playback.position(player?.currentPlaybackTime ?? 0, in: length) }

    func seek(to seconds: TimeInterval) {
        player?.currentPlaybackTime = Playback.position(seconds, in: length)
    }

    func playOrPause() { isPlaying ? player?.pause() : player?.play() }
    func next() { player?.skipToNextItem() }
    func previous() { player?.skipToPreviousItem() }
}

struct MusicView: View {
    @State private var music = MusicModel()
    /// Where the finger is while dragging the slider.
    @State private var dragged: TimeInterval?

    var body: some View {
        NavigationStack {
            Group {
                if let song = music.song {
                    nowPlaying(song)
                } else {
                    ContentUnavailableView(
                        L(music.isDenied ? "No Access to Music" : "Nothing Playing"),
                        systemImage: "music.note",
                        description: Text(L(music.isDenied
                            ? "Allow access to Media & Apple Music for Pulsera in the Settings app."
                            : "Play a song in Apple Music. For other music apps, swipe left in Pulsera on your watch.")))
                }
            }
            .navigationTitle(L("Music"))
            .toolbar { LanguageMenu() }
        }
        .task { await music.start() }
        .onReceive(NotificationCenter.default.publisher(
            for: .MPMusicPlayerControllerNowPlayingItemDidChange)
            // These can arrive on a background thread.
            .receive(on: DispatchQueue.main)) { _ in
                dragged = nil
                music.update()
            }
        .onReceive(NotificationCenter.default.publisher(
            for: .MPMusicPlayerControllerPlaybackStateDidChange)
            .receive(on: DispatchQueue.main)) { _ in music.update() }
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.didBecomeActiveNotification)) { _ in music.update() }
    }

    private func nowPlaying(_ song: MusicModel.Song) -> some View {
        VStack(spacing: 24) {
            Group {
                if let cover = song.cover {
                    Image(uiImage: cover).resizable().scaledToFit()
                } else {
                    Image(systemName: "music.note").font(.system(size: 80))
                        .foregroundStyle(.secondary)
                        .frame(width: 260, height: 260).background(.quaternary)
                }
            }
            .frame(maxWidth: 260, maxHeight: 260)
            .clipShape(.rect(cornerRadius: 16))
            .accessibilityHidden(true)
            VStack(spacing: 4) {
                Text(song.title ?? L("Unknown song")).font(.title2.bold())
                Text(song.artist ?? "")
                Text(song.album ?? "").font(.subheadline).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let position = dragged ?? music.position
                VStack {
                    Slider(
                        value: Binding(get: { position }, set: { dragged = $0 }),
                        in: 0...max(music.length, 1)
                    ) {
                        Text(L("Position"))
                    } onEditingChanged: { isDragging in
                        if !isDragging, let target = dragged {
                            music.seek(to: target)
                            dragged = nil
                        }
                    }
                    .accessibilityValue(time(position))
                    .disabled(music.length == 0)
                    HStack {
                        Text(time(position))
                        Spacer()
                        Text(time(music.length))
                    }
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 18) {
                control("Previous", "backward.fill", music.previous)
                control("Back 10 seconds", "gobackward.10") { music.seek(to: music.position - 10) }
                control(music.isPlaying ? "Pause" : "Play",
                        music.isPlaying ? "pause.fill" : "play.fill", music.playOrPause)
                    .font(.largeTitle)
                control("Forward 10 seconds", "goforward.10") { music.seek(to: music.position + 10) }
                control("Next", "forward.fill", music.next)
            }
            .font(.title)
        }
        .padding(32)
    }

    private func control(_ name: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(L(name))
    }

    private func time(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }
}
#endif

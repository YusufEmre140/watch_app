#if os(iOS)
import MediaPlayer
import SwiftUI

/// Follows the song playing in Apple Music on this iPhone.
/// Apple gives apps no access to songs played by other apps, or to what plays on the watch.
@MainActor
@Observable
final class MusicModel {
    private(set) var song: MPMediaItem?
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
        song = player.nowPlayingItem
        isPlaying = player.playbackState == .playing
    }

    var position: TimeInterval { player?.currentPlaybackTime ?? 0 }

    func playOrPause() { isPlaying ? player?.pause() : player?.play() }
    func next() { player?.skipToNextItem() }
    func previous() { player?.skipToPreviousItem() }
}

struct MusicView: View {
    @State private var music = MusicModel()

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
            for: .MPMusicPlayerControllerNowPlayingItemDidChange)) { _ in music.update() }
        .onReceive(NotificationCenter.default.publisher(
            for: .MPMusicPlayerControllerPlaybackStateDidChange)) { _ in music.update() }
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.didBecomeActiveNotification)) { _ in music.update() }
    }

    private func nowPlaying(_ song: MPMediaItem) -> some View {
        VStack(spacing: 24) {
            Group {
                if let cover = song.artwork?.image(at: CGSize(width: 600, height: 600)) {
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
                Text(song.albumTitle ?? "").font(.subheadline).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let length = max(song.playbackDuration, 1)
                let position = min(max(music.position, 0), length)
                VStack {
                    ProgressView(value: position, total: length)
                    HStack {
                        Text(time(position))
                        Spacer()
                        Text(time(song.playbackDuration))
                    }
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 48) {
                control("Previous", "backward.fill", music.previous)
                control(music.isPlaying ? "Pause" : "Play",
                        music.isPlaying ? "pause.fill" : "play.fill", music.playOrPause)
                    .font(.largeTitle)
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

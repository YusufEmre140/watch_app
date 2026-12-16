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

        #if DEBUG
        /// For checking the layout in the Simulator, which has no music.
        init(demoCover: UIImage) {
            title = "Sample Song"
            artist = "Sample Artist"
            album = "Sample Album"
            length = 214
            cover = demoCover
        }
        #endif
    }

    private(set) var song: Song?
    private(set) var isPlaying = false
    private(set) var isDenied = false

    @ObservationIgnored private var player: MPMusicPlayerController?

    func start() async {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "demo") {
            song = Song(demoCover: UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300)).image { drawing in
                for (index, color) in [UIColor.systemIndigo, .systemTeal, .systemOrange].enumerated() {
                    color.setFill()
                    drawing.fill(CGRect(x: 0, y: index * 100, width: 300, height: 100))
                }
            })
            isPlaying = true
            return
        }
        #endif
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            .navigationBarTitleDisplayMode(music.song == nil ? .large : .inline)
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
        VStack(spacing: 28) {
            Spacer(minLength: 0)
            cover(song.cover)
                .scaleEffect(music.isPlaying || reduceMotion ? 1 : 0.88)
                .animation(.spring(duration: 0.4), value: music.isPlaying)
            VStack(spacing: 4) {
                Text(song.title ?? L("Unknown song")).font(.title2.bold())
                Text([song.artist, song.album].compactMap { $0 }.joined(separator: " · "))
                    .foregroundStyle(.secondary)
            }
            .lineLimit(2)
            .multilineTextAlignment(.center)
            progress
            HStack {
                control("Previous", "backward.fill", music.previous)
                Spacer()
                control("Back 10 seconds", "gobackward.10") { music.seek(to: music.position - 10) }
                Spacer()
                Button(action: music.playOrPause) {
                    Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title)
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 76, height: 76)
                        .background(Color(red: 0.88, green: 0.14, blue: 0.30), in: .circle)
                }
                .accessibilityLabel(L(music.isPlaying ? "Pause" : "Play"))
                Spacer()
                control("Forward 10 seconds", "goforward.10") { music.seek(to: music.position + 10) }
                Spacer()
                control("Next", "forward.fill", music.next)
            }
            OutputButton()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { backdrop(song.cover) }
    }

    private func cover(_ image: UIImage?) -> some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    ZStack {
                        Rectangle().fill(.quaternary)
                        Image(systemName: "music.note").font(.system(size: 72)).foregroundStyle(.secondary)
                    }
                }
            }
            .clipShape(.rect(cornerRadius: 20))
            .shadow(color: .black.opacity(0.25), radius: 24, y: 12)
            .frame(maxWidth: 320)
            .accessibilityHidden(true)
    }

    /// The cover, blurred until only its colors are left.
    private func backdrop(_ image: UIImage?) -> some View {
        Color(.systemBackground)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill().blur(radius: 60)
                }
            }
            .overlay(.regularMaterial)
            .clipped()
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }

    private var progress: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let position = dragged ?? music.position
            VStack(spacing: 4) {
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
                    Text("−" + time(music.length - position))
                }
                .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }

    private func control(_ name: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title2).frame(width: 44, height: 44)
        }
        .foregroundStyle(.primary)
        .accessibilityLabel(L(name))
    }

    private func time(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }
}
#endif

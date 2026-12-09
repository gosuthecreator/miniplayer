import SwiftUI

struct PlayerView: View {
    @ObservedObject var spotify: SpotifyController
    @ObservedObject var settings: Settings

    var body: some View {
        Group {
            switch settings.layout {
            case .compact: compact
            case .large: large
            }
        }
        .padding(Metrics.padding)
        .background(Backdrop(ambient: settings.showsArtwork ? spotify.ambient : nil))
        .clipShape(RoundedRectangle(cornerRadius: Metrics.windowRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Metrics.windowRadius, style: .continuous)
                .strokeBorder(Palette.ink.opacity(0.09), lineWidth: 1)
        )
        .environment(\.colorScheme, .dark)
        .fixedSize()
    }

    // MARK: Small: cover on the left, everything else beside it

    private var compact: some View {
        CompactPlayer(spotify: spotify, showsArtwork: settings.showsArtwork)
    }

    // MARK: Large: cover on top

    private var large: some View {
        VStack(alignment: .leading, spacing: 0) {
            if settings.showsArtwork {
                ArtworkView(image: spotify.artwork, trackID: spotify.track?.id, size: 240, onTap: spotify.openSpotify)
            }
            Group {
                if let track = spotify.track {
                    VStack(alignment: .leading, spacing: 0) {
                        TrackInfo(track: track, titleSize: 17)
                        Scrubber(spotify: spotify, duration: track.duration)
                            .padding(.top, 12)
                        HStack {
                            ElapsedTime(spotify: spotify, remaining: false)
                            Spacer()
                            ElapsedTime(spotify: spotify, remaining: true)
                        }
                        Controls(spotify: spotify, scale: .large)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 2)
                        VolumeRow(spotify: spotify)
                            .padding(.top, 12)
                    }
                } else {
                    StatusMessage(spotify: spotify)
                }
            }
            .frame(width: 240, height: 160, alignment: .topLeading)
            .padding(.top, settings.showsArtwork ? 16 : 4)
        }
    }

}

// MARK: - Background

private struct Backdrop: View {
    let ambient: NSImage?

    var body: some View {
        ZStack {
            BehindWindowBlur()
            if let ambient {
                // A faint tint taken from the cover, so the panel follows the song.
                Image(nsImage: ambient)
                    .resizable()
                    .interpolation(.high)
                    .blur(radius: 24)
                    .opacity(0.32)
                    .transition(.opacity)
            }
            Palette.paper.opacity(0.74)
            WindowDragArea()
        }
        .animation(Motion.fade, value: ambient)
    }
}

// MARK: - Cover

private struct ArtworkView: View {
    let image: NSImage?
    let trackID: String?
    let size: CGFloat
    let onTap: () -> Void

    var body: some View {
        ZStack {
            Palette.paper2
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .id(trackID)
                    .transition(.opacity)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.32, weight: .light))
                    .foregroundStyle(Palette.muted.opacity(0.6))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.artRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Metrics.artRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
        .animation(Motion.fade, value: trackID)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .help("Open Spotify")
        .accessibilityElement()
        .accessibilityLabel("Cover. Opens Spotify")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Small layout

private struct CompactPlayer: View {
    @ObservedObject var spotify: SpotifyController
    let showsArtwork: Bool
    /// While true, the progress bar turns into a volume bar.
    @State private var volumeMode = false
    @State private var volumeModeToken = Date()

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if showsArtwork {
                ArtworkView(image: spotify.artwork, trackID: spotify.track?.id, size: 84, onTap: spotify.openSpotify)
            }
            VStack(alignment: .leading, spacing: 0) {
                if let track = spotify.track {
                    TrackInfo(track: track, titleSize: 15)
                    Spacer(minLength: 0)
                    ZStack {
                        Scrubber(spotify: spotify, duration: track.duration)
                            .opacity(volumeMode ? 0 : 1)
                            .allowsHitTesting(!volumeMode)
                        VolumeSlider(spotify: spotify)
                            .opacity(volumeMode ? 1 : 0)
                            .allowsHitTesting(volumeMode)
                    }
                    .animation(Motion.quick, value: volumeMode)
                    HStack(spacing: 0) {
                        if volumeMode {
                            Text("Volume \(spotify.volume)")
                                .font(Typeface.time())
                                .foregroundStyle(Palette.muted)
                                .allowsHitTesting(false)
                        } else {
                            ElapsedTime(spotify: spotify, remaining: false)
                        }
                        Spacer(minLength: 8)
                        Controls(spotify: spotify, scale: .small)
                        Spacer(minLength: 8)
                        SpeakerButton(spotify: spotify, isActive: volumeMode, action: toggleVolumeMode)
                    }
                    .padding(.top, 2)
                } else {
                    StatusMessage(spotify: spotify)
                }
            }
            .frame(width: 240, height: 84, alignment: .topLeading)
        }
        .onChange(of: spotify.volumeChangedAt) { _, changed in
            guard changed != nil else { return }
            showVolume()
        }
    }

    private func toggleVolumeMode() {
        if volumeMode { volumeMode = false } else { showVolume() }
    }

    /// Shows the volume bar and switches back to progress after three quiet seconds.
    private func showVolume() {
        volumeMode = true
        let token = Date()
        volumeModeToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            if volumeModeToken == token { volumeMode = false }
        }
    }
}

// MARK: - Volume

private struct SpeakerButton: View {
    @ObservedObject var spotify: SpotifyController
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: Self.symbol(for: spotify.volume))
                .font(.system(size: 12, weight: .medium))
                .frame(width: 16, alignment: .leading)
                .foregroundStyle(isActive ? Palette.ink : Palette.muted)
        }
        .buttonStyle(IconButtonStyle(size: 26, tint: nil))
        .help("Volume")
        .accessibilityLabel("Volume")
        .accessibilityValue("\(spotify.volume) percent")
    }

    static func symbol(for volume: Int) -> String {
        switch volume {
        case 0: "speaker.slash.fill"
        case ..<34: "speaker.wave.1.fill"
        case ..<67: "speaker.wave.2.fill"
        default: "speaker.wave.3.fill"
        }
    }
}

/// Large layout: a quiet speaker, the bar and a loud speaker. Clicking the quiet speaker mutes.
private struct VolumeRow: View {
    @ObservedObject var spotify: SpotifyController
    @State private var volumeBeforeMute = 50

    var body: some View {
        HStack(spacing: 8) {
            Button(action: toggleMute) {
                Image(systemName: spotify.volume == 0 ? "speaker.slash.fill" : "speaker.fill")
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 14)
            }
            .buttonStyle(IconButtonStyle(size: 20, tint: Palette.muted))
            .help(spotify.volume == 0 ? "Unmute" : "Mute")
            .accessibilityLabel(spotify.volume == 0 ? "Unmute" : "Mute")

            VolumeSlider(spotify: spotify)

            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.muted)
                .frame(width: 20)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func toggleMute() {
        if spotify.volume == 0 {
            spotify.setVolume(max(volumeBeforeMute, 10))
        } else {
            volumeBeforeMute = spotify.volume
            spotify.setVolume(0)
        }
    }
}

/// Same shape as the progress bar, in ink rather than brass: brass is kept for progress.
private struct VolumeSlider: View {
    @ObservedObject var spotify: SpotifyController
    @State private var hovering = false
    @State private var dragging = false

    var body: some View {
        GeometryReader { geo in
            let fraction = CGFloat(spotify.volume) / 100
            let active = hovering || dragging
            let barHeight: CGFloat = active ? 6 : 4
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.rule2)
                    .frame(height: barHeight)
                Capsule().fill(Palette.ink2)
                    .frame(width: max(barHeight, geo.size.width * fraction), height: barHeight)
                Circle().fill(Palette.ink)
                    .frame(width: 12, height: 12)
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                    .offset(x: geo.size.width * fraction - 6)
                    .opacity(active ? 1 : 0)
            }
            .frame(height: 14)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        dragging = true
                        let target = min(max(value.location.x / max(geo.size.width, 1), 0), 1)
                        spotify.setVolume(Int((target * 100).rounded()))
                    }
                    .onEnded { _ in dragging = false }
            )
        }
        .frame(height: 14)
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
        .help("Volume \(spotify.volume)")
        .accessibilityElement()
        .accessibilityLabel("Volume")
        .accessibilityValue("\(spotify.volume) percent")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: spotify.setVolume(spotify.volume + 10)
            case .decrement: spotify.setVolume(spotify.volume - 10)
            @unknown default: break
            }
        }
    }
}

// MARK: - Title and artist

private struct TrackInfo: View {
    let track: Track
    let titleSize: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(track.name)
                .font(Typeface.title(titleSize))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .truncationMode(.tail)
            Text(track.artist)
                .font(Typeface.body(13))
                .foregroundStyle(Palette.muted)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        // Clicks on the text should move the panel, not stop at the label.
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Times

private struct ElapsedTime: View {
    @ObservedObject var spotify: SpotifyController
    let remaining: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let position = spotify.position(at: context.date)
            let duration = spotify.track?.duration ?? 0
            Text(remaining ? "−" + format(max(0, duration - position)) : format(position))
                .font(Typeface.time())
                .foregroundStyle(Palette.muted)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func format(_ seconds: Double) -> String {
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600, minutes = (total % 3600) / 60, secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }
}

// MARK: - Progress you can drag

private struct Scrubber: View {
    @ObservedObject var spotify: SpotifyController
    let duration: Double

    @State private var hovering = false
    @State private var dragFraction: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let live = duration > 0 ? spotify.position(at: context.date) / duration : 0
            let fraction = min(max(dragFraction ?? live, 0), 1)
            GeometryReader { geo in
                let active = hovering || dragFraction != nil
                let barHeight: CGFloat = active ? 6 : 4
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.rule2)
                        .frame(height: barHeight)
                    Capsule().fill(Palette.brass)
                        .frame(width: max(barHeight, geo.size.width * fraction), height: barHeight)
                    Circle().fill(Palette.ink)
                        .frame(width: 12, height: 12)
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                        .offset(x: geo.size.width * fraction - 6)
                        .opacity(active ? 1 : 0)
                }
                .frame(height: 14)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            dragFraction = Double(value.location.x / max(geo.size.width, 1))
                        }
                        .onEnded { value in
                            let target = min(max(Double(value.location.x / max(geo.size.width, 1)), 0), 1)
                            spotify.seek(to: target * duration)
                            dragFraction = nil
                        }
                )
            }
        }
        .frame(height: 14)
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
        .help("Drag to seek")
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int(spotify.position(at: Date()))) of \(Int(duration)) seconds")
        .accessibilityAdjustableAction { direction in
            let now = spotify.position(at: Date())
            switch direction {
            case .increment: spotify.seek(to: now + 10)
            case .decrement: spotify.seek(to: now - 10)
            @unknown default: break
            }
        }
    }
}

// MARK: - Buttons

private struct Controls: View {
    enum Scale { case small, large }

    @ObservedObject var spotify: SpotifyController
    let scale: Scale

    private var glyph: CGFloat { scale == .small ? 12 : 16 }
    private var hit: CGFloat { scale == .small ? 26 : 36 }
    private var playSize: CGFloat { scale == .small ? 30 : 44 }

    var body: some View {
        HStack(spacing: scale == .small ? 4 : 8) {
            if scale == .large {
                ToggleButton(symbol: "shuffle", label: "Shuffle", isOn: spotify.shuffling, size: hit, action: spotify.toggleShuffle)
            }

            Button(action: spotify.previousTrack) {
                Image(systemName: "backward.fill").font(.system(size: glyph))
            }
            .buttonStyle(IconButtonStyle(size: hit))
            .help("Previous")
            .accessibilityLabel("Previous")

            Button(action: spotify.playPause) {
                Image(systemName: spotify.status == .playing ? "pause.fill" : "play.fill")
                    .font(.system(size: glyph + 2, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(PlayButtonStyle(size: playSize))
            .help(spotify.status == .playing ? "Pause" : "Play")
            .accessibilityLabel(spotify.status == .playing ? "Pause" : "Play")

            Button(action: spotify.nextTrack) {
                Image(systemName: "forward.fill").font(.system(size: glyph))
            }
            .buttonStyle(IconButtonStyle(size: hit))
            .help("Next")
            .accessibilityLabel("Next")

            if scale == .large {
                ToggleButton(symbol: "repeat", label: "Repeat", isOn: spotify.repeating, size: hit, action: spotify.toggleRepeat)
            }
        }
    }
}

/// Shuffle and repeat: muted when off, brass when on.
private struct ToggleButton: View {
    let symbol: String
    let label: String
    let isOn: Bool
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isOn ? Palette.brass : Palette.muted)
        }
        .buttonStyle(IconButtonStyle(size: size, tint: nil))
        .help(isOn ? "\(label) on" : "\(label) off")
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

private struct IconButtonStyle: ButtonStyle {
    let size: CGFloat
    var tint: Color? = Palette.ink2

    func makeBody(configuration: Configuration) -> some View {
        HoverCircle(size: size, pressed: configuration.isPressed) {
            if let tint {
                configuration.label.foregroundStyle(tint)
            } else {
                configuration.label
            }
        }
    }
}

private struct HoverCircle<Label: View>: View {
    let size: CGFloat
    let pressed: Bool
    @ViewBuilder let label: () -> Label
    @State private var hovering = false

    var body: some View {
        label()
            .frame(width: size, height: size)
            .background(Circle().fill(Palette.ink.opacity(pressed ? 0.16 : hovering ? 0.09 : 0)))
            .contentShape(Circle())
            .scaleEffect(pressed ? 0.96 : 1)
            .onHover { hovering = $0 }
            .animation(Motion.quick, value: hovering)
            .animation(Motion.quick, value: pressed)
    }
}

private struct PlayButtonStyle: ButtonStyle {
    let size: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        PlayFace(size: size, pressed: configuration.isPressed) { configuration.label }
    }
}

private struct PlayFace<Label: View>: View {
    let size: CGFloat
    let pressed: Bool
    @ViewBuilder let label: () -> Label
    @State private var hovering = false

    var body: some View {
        label()
            .foregroundStyle(Palette.paper)
            .frame(width: size, height: size)
            .background(Circle().fill(Palette.ink.opacity(hovering ? 1 : 0.92)))
            .contentShape(Circle())
            .scaleEffect(pressed ? 0.96 : 1)
            .onHover { hovering = $0 }
            .animation(Motion.quick, value: hovering)
            .animation(Motion.quick, value: pressed)
    }
}

// MARK: - When nothing is playing

private struct StatusMessage: View {
    @ObservedObject var spotify: SpotifyController

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(Typeface.title(15))
                .foregroundStyle(Palette.ink)
                .allowsHitTesting(false)
            Text(detail)
                .font(Typeface.body(12))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
                .allowsHitTesting(false)
            Spacer(minLength: 8)
            Button(actionLabel, action: action)
                .buttonStyle(PillButtonStyle())
        }
    }

    private var title: String {
        switch spotify.status {
        case .connecting: "Connecting to Spotify"
        case .notRunning: "Spotify is closed"
        case .notAuthorized: "Needs access to Spotify"
        default: "Nothing playing"
        }
    }

    private var detail: String {
        switch spotify.status {
        case .connecting: "Click OK if your Mac asks for access"
        case .notRunning: "Open Spotify and the song shows up here"
        case .notAuthorized: "Turn on Spotify under Miniplayer in Automation"
        default: "Start a song in Spotify"
        }
    }

    private var actionLabel: String {
        spotify.status == .notAuthorized ? "Open Automation Settings" : "Open Spotify"
    }

    private func action() {
        if spotify.status == .notAuthorized { spotify.openAutomationSettings() } else { spotify.openSpotify() }
    }
}

private struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PillFace(pressed: configuration.isPressed) { configuration.label }
    }
}

private struct PillFace<Label: View>: View {
    let pressed: Bool
    @ViewBuilder let label: () -> Label
    @State private var hovering = false

    var body: some View {
        label()
            .font(Typeface.body(12).weight(.medium))
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.ink.opacity(pressed ? 0.18 : hovering ? 0.13 : 0.08)))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.ink.opacity(0.09), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onHover { hovering = $0 }
            .animation(Motion.quick, value: hovering)
    }
}

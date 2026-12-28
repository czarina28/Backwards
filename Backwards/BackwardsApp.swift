import SwiftUI
import AVFoundation
import StoreKit

@main
@MainActor
struct BackwardsApp: App {
    @StateObject private var game = Game()
    @StateObject private var history = HistoryStore()
    @StateObject private var subscription = SubscriptionStore()
    @Environment(\.scenePhase) private var scene

    init() { Game.removeAbandonedRecordings() }

    var body: some Scene {
        WindowGroup {
            RootView(game: game, history: history, subscription: subscription)
                .preferredColorScheme(.dark)
                .tint(Palette.lime)
                .task { await subscription.start() }
                .onChange(of: scene) { _, phase in
                    if phase == .active { Task { await subscription.refresh() } }
                    if phase == .background { game.interrupted() }
                }
                .onChange(of: subscription.entitled) { _, entitled in
                    if !entitled { game.reset() }
                }
                .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { note in
                    if let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                       type == AVAudioSession.InterruptionType.began.rawValue { game.interrupted() }
                }
        }
    }
}

enum Palette {
    static let ink = Color(red: 0.075, green: 0.085, blue: 0.10)
    static let panel = Color(red: 0.13, green: 0.15, blue: 0.18)
    static let lime = Color(red: 0.77, green: 1.0, blue: 0.31)
}

struct PrimaryButton: View {
    let title: String
    var icon: String = "arrow.right"
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Image(systemName: icon).font(.headline)
            }
            .padding(18)
            .foregroundStyle(Palette.ink)
            .background(Palette.lime, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isButton)
    }
}

struct Panel<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 20))
    }
}

struct RootView: View {
    @ObservedObject var game: Game
    @ObservedObject var history: HistoryStore
    @ObservedObject var subscription: SubscriptionStore
    @AppStorage("saveRoundHistory") private var saveHistory = false
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack {
                Group {
                    if subscription.entitled {
                        GameView(game: game, audio: game.audio, history: history, saveHistory: saveHistory)
                    } else {
                        Paywall(store: subscription)
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
            }.tabItem { Label("Play", systemImage: "waveform") }.tag(0)
            NavigationStack {
                HistoryView(history: history)
            }.tabItem { Label("History", systemImage: "clock.arrow.circlepath") }.tag(1)
            NavigationStack {
                SettingsView(game: game, history: history, store: subscription, saveHistory: $saveHistory)
            }.tabItem { Label("Settings", systemImage: "gearshape") }.tag(2)
        }
        .onChange(of: tab) { _, value in
            if value != 0 { game.interrupted() }
        }
    }
}

struct GameView: View {
    @ObservedObject var game: Game
    @ObservedObject var audio: AudioEngine
    @ObservedObject var history: HistoryStore
    let saveHistory: Bool
    @State private var confirmReset = false

    private var locked: Bool { audio.recording || game.preparing }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .center) {
                    Text("BACKWARDS").font(.system(.title, design: .monospaced, weight: .black)).foregroundStyle(Palette.lime)
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.left.arrow.right").font(.title2).foregroundStyle(Palette.lime).accessibilityHidden(true)
                }
                Picker("Game mode", selection: Binding(get: { game.mode }, set: { game.selectMode($0) })) {
                    ForEach(GameMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
                }.pickerStyle(.segmented).disabled(locked || game.stage != .original)
                if game.mode == .party { partyPanel }
                if game.mode == .weekly {
                    Panel {
                        Text("THIS WEEK · \(game.challenge.id)").font(.caption.monospaced()).foregroundStyle(Palette.lime)
                        Text(game.challenge.phrase).font(.title2.bold())
                        Text("Read this phrase in your first recording.").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 5) {
                    ForEach(0..<3) { step in
                        Capsule().fill(game.stage.rawValue >= step ? Palette.lime : Palette.panel).frame(height: 4)
                    }
                }.accessibilityLabel("Step \(game.stage.rawValue + 1) of 3")

                switch game.stage {
                case .original:
                    heading("Say something.", "Record a word or short phrase in any language.")
                    microphone
                case .imitate:
                    heading("Listen backwards.", "Hear the reversed sound. Then imitate what you hear, not the spelling.")
                    Panel {
                        playback("Reversed original", clip: "reverse")
                        playback("Slower playback", clip: "reverse", slow: true)
                    }
                    microphone
                case .compare:
                    heading("How close did you get?", "Your imitation has been flipped back. Listen and compare.")
                    Panel {
                        playback("Original recording", clip: "original")
                        playback("Your reversed imitation", clip: "result")
                        playback("Your raw imitation", clip: "attempt")
                    }
                    if !game.roundSaved {
                        Panel {
                            Text("Rate this attempt").font(.headline)
                            Text(game.mode == .party ? "Agree on a rating together." : "Choose how close it sounds to you.").foregroundStyle(.secondary).font(.subheadline)
                            Picker("Your rating", selection: $game.rating) {
                                ForEach(1...5, id: \.self) { Text("\($0)").tag($0) }
                            }.pickerStyle(.segmented)
                            HStack {
                                Text("Not close").font(.caption)
                                Spacer()
                                Text("Very close").font(.caption)
                            }.foregroundStyle(.secondary)
                        }
                        PrimaryButton(title: "Finish round", icon: "checkmark") { game.finish(history: history, save: saveHistory) }
                        Button("Try the same phrase again") { game.retry() }.frame(maxWidth: .infinity)
                    } else {
                        Text("Round complete · \(game.rating)/5").font(.headline).foregroundStyle(Palette.lime)
                        PrimaryButton(title: game.mode == .party ? "Next player" : "Play again") { game.next() }
                    }
                }
                if audio.playing {
                    Button { audio.stopPlayback() } label: { Label("Stop playback", systemImage: "stop.fill") }
                }
                if game.stage != .original || locked {
                    Button("Discard current round", role: .destructive) { confirmReset = true }
                        .frame(maxWidth: .infinity)
                }
            }.padding(20).padding(.bottom, 20)
        }
        .background(Palette.ink.ignoresSafeArea())
        .alert("Audio or game issue", isPresented: Binding(get: { game.error != nil }, set: { if !$0 { game.error = nil } })) {
            Button("OK") { game.error = nil }
        } message: { Text(game.error ?? "") }
        .confirmationDialog("Discard this round and its recordings?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Discard round", role: .destructive) { game.reset() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(.largeTitle, design: .rounded, weight: .heavy))
            Text(detail).foregroundStyle(.secondary).font(.body)
        }
    }

    private var microphone: some View {
        Panel {
            HStack(spacing: 3) {
                ForEach(0..<35) { i in
                    let shape = CGFloat(0.25 + 0.75 * abs(sin(Double(i) * 1.4)))
                    Capsule().fill(Palette.lime.opacity(audio.recording ? 0.9 : 0.3))
                        .frame(height: 5 + shape * CGFloat(audio.recording ? audio.level : 0.13) * 72)
                        .frame(maxWidth: .infinity)
                }
            }.frame(height: 80).accessibilityHidden(true)
            Text(audio.recording ? String(format: "%.1f / 15 s", audio.elapsed) : "Maximum 15 seconds per clip")
                .font(.caption.monospaced()).foregroundStyle(.secondary)
            PrimaryButton(title: audio.recording ? "Stop recording" : game.preparing ? "Preparing microphone…" : game.stage == .original ? "Record phrase" : "Record imitation",
                          icon: audio.recording ? "stop.fill" : "mic.fill") { game.record() }
                .disabled(game.preparing)
        }
    }

    private var partyPanel: some View {
        Panel {
            HStack {
                Text(game.playerName + "'s turn").font(.title3.bold())
                Spacer()
                Picker("Players", selection: Binding(get: { game.playerCount }, set: { game.setPlayers($0) })) {
                    ForEach(2...6, id: \.self) { Text("\($0) players").tag($0) }
                }.disabled(locked || game.stage != .original || game.turns.contains(where: { $0 > 0 }))
            }
            ForEach(game.scores.indices, id: \.self) { i in
                HStack {
                    Text("Player \(i + 1)")
                    Spacer()
                    Text("\(game.scores[i]) points · \(game.turns[i]) rounds").monospacedDigit()
                }.font(.subheadline)
                    .foregroundStyle(i == game.playerIndex ? Palette.lime : Color.secondary)
            }
            if game.stage == .original && !locked {
                Button("Reset party scores") { game.selectMode(.party) }.font(.caption)
            }
        }
    }

    private func playback(_ title: String, clip: String, slow: Bool = false) -> some View {
        Button { game.play(clip, slow: slow) } label: {
            HStack {
                Image(systemName: "play.circle.fill").font(.title)
                Text(title).font(.headline).foregroundStyle(.primary)
                Spacer()
            }.padding(.vertical, 6)
        }.buttonStyle(.plain).foregroundStyle(Palette.lime).disabled(locked)
    }
}

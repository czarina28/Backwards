import SwiftUI
import StoreKit

struct Paywall: View {
    @ObservedObject var store: SubscriptionStore
    @State private var privacy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Image(systemName: "arrow.left.arrow.right").font(.system(size: 45, weight: .bold)).foregroundStyle(Palette.lime)
                Text("BACKWARDS").font(.system(.largeTitle, design: .monospaced, weight: .black)).foregroundStyle(Palette.lime)
                Text("Say it. Flip it.\nSay it again.").font(.system(size: 36, weight: .heavy, design: .rounded))
                Text("Can you imitate speech played backwards? Record a phrase, listen to it reversed, then flip your own attempt to hear how close you came.").foregroundStyle(.secondary)
                Panel {
                    Text("Unlimited").font(.title2.bold())
                    Label("Unlimited rounds and attempts", systemImage: "checkmark.circle")
                    Label("Solo play and local party mode", systemImage: "checkmark.circle")
                    Label("A different challenge every week", systemImage: "checkmark.circle")
                    Label("No ads · recordings stay on your device", systemImage: "checkmark.circle")
                    Divider()
                    if let product = store.product {
                        Text("\(product.displayPrice) / week").font(.title.bold())
                        Text("Auto-renewing subscription. Your Apple Account is charged when you confirm and every week unless you cancel. Manage or cancel in Apple Account subscriptions at least 24 hours before renewal.").font(.footnote).foregroundStyle(.secondary)
                        PrimaryButton(title: "Subscribe for \(product.displayPrice) / week", icon: "arrow.right") {
                            Task { await store.purchase() }
                        }.disabled(store.busy)
                    } else if store.loading {
                        ProgressView("Loading subscription…")
                    } else {
                        Text("Price unavailable").font(.headline)
                        Button("Reload subscription") { Task { await store.loadProduct() } }
                    }
                    if store.busy { ProgressView() }
                    if let message = store.message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                }
                Button("Restore purchases") { Task { await store.restore() } }.disabled(store.busy)
                Button("Privacy policy") { privacy = true }
                Link("Terms of use (Apple standard EULA)", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                Link("Manage subscriptions", destination: URL(string: "https://apps.apple.com/account/subscriptions")!)
            }.padding(24)
        }
        .background(Palette.ink.ignoresSafeArea())
        .sheet(isPresented: $privacy) { PrivacyView() }
    }
}

struct HistoryView: View {
    @ObservedObject var history: HistoryStore
    var body: some View {
        List {
            if let error = history.error { Text(error).foregroundStyle(.orange) }
            if history.rounds.isEmpty {
                ContentUnavailableView("No saved rounds", systemImage: "clock", description: Text("Enable round history in Settings to keep your ratings. Audio is never stored in history."))
            } else {
                ForEach(history.rounds) { round in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(round.mode.rawValue + " · " + round.player).font(.headline)
                            Spacer()
                            Text("\(round.rating)/5").foregroundStyle(Palette.lime).font(.headline)
                        }
                        Text(round.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                        if let challenge = round.challengeID { Text(challenge).font(.caption) }
                    }.swipeActions { Button("Delete", role: .destructive) { history.delete(round) } }
                }
            }
        }.navigationTitle("History")
    }
}

struct SettingsView: View {
    @ObservedObject var game: Game
    @ObservedObject var history: HistoryStore
    @ObservedObject var store: SubscriptionStore
    @Binding var saveHistory: Bool
    @State private var privacy = false
    @State private var confirmClear = false
    var body: some View {
        Form {
            Section("Subscription") {
                LabeledContent("Status", value: store.entitled ? "Active" : "Not active")
                Button("Restore purchases") { Task { await store.restore() } }.disabled(store.busy)
                Link("Manage Apple subscriptions", destination: URL(string: "https://apps.apple.com/account/subscriptions")!)
                if let message = store.message { Text(message).font(.footnote) }
            }
            Section {
                Toggle("Save round history", isOn: $saveHistory)
                Button("Delete all history and current audio", role: .destructive) { confirmClear = true }
                if let error = history.error { Text(error).font(.footnote).foregroundStyle(.orange) }
            } header: { Text("Privacy") } footer: {
                Text("History stores dates, modes and ratings only. Recordings are temporary and deleted when the round is reset, discarded or the app is relaunched. Turning off history does not delete past rounds.")
            }
            Section("About") {
                Button("Privacy policy") { privacy = true }
                Link("Terms of use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                Text("BACKWARDS · 1.0").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Settings")
        .sheet(isPresented: $privacy) { PrivacyView() }
        .confirmationDialog("Delete all saved rounds and current audio?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Delete everything", role: .destructive) {
                game.reset()
                Game.removeAbandonedRecordings()
                history.clear()
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct PrivacyView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Your voice stays yours.").font(.title.bold())
                    Text("BACKWARDS uses the microphone only when you choose to record. Audio is processed on your device and is not uploaded or shared with the developer.")
                    Text("Temporary recordings").font(.headline)
                    Text("The original and imitation recordings are kept in temporary app storage. They are deleted when you discard or reset a round, start a new round, or relaunch the app.")
                    Text("Optional history").font(.headline)
                    Text("If enabled, dates, modes, player numbers, challenge identifiers and self-assessed ratings are stored locally. You can delete individual rounds in History or remove all history and audio in Settings.")
                    Text("Purchases").font(.headline)
                    Text("Apple processes subscriptions. BACKWARDS uses Apple's StoreKit to check access. The app does not collect payment card details.")
                    Text("Controls").font(.headline)
                    Text("You can revoke microphone permission in iOS Settings. No account, advertising SDK or analytics service is required by BACKWARDS.")
                    Link("Apple privacy information", destination: URL(string: "https://www.apple.com/legal/privacy/")!)
                }.padding(24)
            }.navigationTitle("Privacy policy")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

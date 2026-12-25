import SwiftUI

struct GameSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.system.rawValue
    @AppStorage(PlaySettings.soundKey) private var soundEnabled = true
    @AppStorage(PlaySettings.hapticsKey) private var hapticsEnabled = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Appearance", selection: $appearance) {
                        Text("Follow \(GameStyle.deviceName)").tag(AppearancePreference.system.rawValue)
                        Text("Light").tag(AppearancePreference.light.rawValue)
                        Text("Dark").tag(AppearancePreference.dark.rawValue)
                    }
                    .pickerStyle(.inline)
                } header: {
                    Text("Display")
                } footer: {
                    Text("Follow \(GameStyle.deviceName) changes automatically with your device's appearance.")
                }

                Section {
                    Toggle("Sound effects", isOn: $soundEnabled)
                    // iPads have no vibration hardware for these.
                    if !GameStyle.isPad {
                        Toggle("Haptic feedback", isOn: $hapticsEnabled)
                    }
                } header: {
                    Text("Sound & feel")
                } footer: {
                    Text(GameStyle.isPad
                         ? "Short game sounds respect your iPad's silent mode."
                         : "Short game sounds respect your iPhone's silent mode. Haptics use the device's built-in vibration.")
                }

                Section {
                    Label("Game Center sends turn notifications when your opponent moves.", systemImage: "bell")
                        .font(.subheadline)
                } header: {
                    Text("Online turns")
                } footer: {
                    Text("To change delivery, open \(GameStyle.deviceName) Settings → Notifications and check Game Center. Notification delivery depends on your Apple Account and device settings.")
                }

                Section {
                    Link(destination: AppStoreLinks.writeReview) {
                        Label("Rate this app", systemImage: "star")
                    }
                    .accessibilityHint("Opens the App Store")
                    .accessibilityIdentifier("rate-this-app")
                } header: {
                    Text("Enjoying the game?")
                } footer: {
                    Text("Ratings help other players find this game.")
                }

                Section {
                    ForEach(OtherGame.all) { game in
                        Link(destination: game.url) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(game.name)
                                    Text(game.tagline)
                                        .font(.footnote)
                                        .foregroundStyle(GameStyle.muted)
                                }
                            } icon: {
                                Image(systemName: game.symbol)
                            }
                        }
                        .accessibilityHint("Opens the App Store")
                        .accessibilityIdentifier("other-game-\(game.id)")
                    }
                } header: {
                    Text("More games")
                } footer: {
                    Text("From the same developer.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(GameStyle.background.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

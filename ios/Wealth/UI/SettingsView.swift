import SwiftUI
import WidgetKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirming = false
    @State private var watching = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Paired with", value: model.serverName ?? String(localized: "your dashboard"))
                    if let version = model.snapshot?.server?.version {
                        LabeledContent("Dashboard version", value: version)
                    }
                }
                // How the bank connections stand, and the button to sync them.
                Section {
                    NavigationLink("Bank sync") { SyncView() }
                } footer: {
                    Text("How each bank connection stands, and sync them all.")
                }
                // The dashboard's category list, to make and change them here.
                Section {
                    NavigationLink("Categories") { CategoriesView() }
                } footer: {
                    Text("Create and edit the categories.")
                }
                // The separators of every amount, if not the phone's own.
                Section {
                    Picker("Number format", selection: Binding(get: { NumberShape.shared.code },
                                                               set: { NumberShape.shared.set($0); WidgetCenter.shared.reloadAllTimelines() })) {
                        Text("As the phone writes them").tag("")
                        ForEach(Fmt.shapeOrder, id: \.self) { code in
                            Text(verbatim: Fmt.example(code)).tag(code)
                        }
                    }
                } footer: {
                    Text("How amounts and percentages are written in the app and the widget, whatever the phone's language.")
                }
                Section {
                    Toggle("Ask to unlock", isOn: Binding(get: { model.lockEnabled },
                                                          set: { model.setLock($0) }))
                } footer: {
                    Text("Face ID, Touch ID or the passcode before the figures show — the phone's own lock, nothing of the app's.")
                }
                Section {
                    Toggle("Watch in the background", isOn: Binding(get: { watching }, set: { on in
                        watching = on
                        model.setWatch(on)
                        if on { Task { await Round.askToNotify() } }
                    }))
                } footer: {
                    Text("Every few hours, as iOS allows: send what you decided offline, refresh the figures and the widget, and say something when an account is about to run out, a bank link has stopped, or the queue has grown.")
                }
                Section {
                    Button("Forget this dashboard", role: .destructive) { confirming = true }
                } footer: {
                    Text("Removes the address, the token and every figure from this phone. Pairing again costs a new six-digit code.")
                }
                // Which build this is, and what each one brought. The
                // version comes from the tag (see ios.yml); the notes from
                // CHANGELOG.md, the same file TestFlight gets.
                Section {
                    LabeledContent("Version", value: Self.version)
                    NavigationLink("What's new") { WhatsNewView() }
                }
            }
            .navigationTitle("Settings")
            .onAppear { watching = model.watchEnabled }
            .confirmationDialog("Forget this dashboard?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Forget", role: .destructive) { model.forget() }
            }
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let name = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(name) (\(build))"
    }
}

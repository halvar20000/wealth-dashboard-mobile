import SwiftUI

private let amber = Color(hex: "#fbbf24") ?? .orange

/// The bank sync, as the dashboard's own Settings card shows it: a button
/// that syncs every connected account, a bar while it runs, and one line
/// per account. The dashboard does the work; the phone watches.
struct SyncView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var loaded = false

    var body: some View {
        List {
            if let report = model.sync {
                Section {
                    if model.canStartSync {
                        Button {
                            Task { await model.startSync() }
                        } label: {
                            Text("Sync all accounts now").frame(maxWidth: .infinity)
                        }
                        .disabled(report.running || model.syncStarting || (report.connections ?? []).isEmpty)
                    } else {
                        Text("Starting a sync from the phone needs dashboard 0.84.0 or newer.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if model.syncWatched, let run = report.run { progress(run) }
                    if let error = model.syncError {
                        Text(error).font(.footnote).foregroundStyle(Color.loss)
                    }
                } footer: {
                    if let auto = report.auto { Text(autoLine(auto)) }
                }
                Section {
                    if model.syncWatched, let items = report.run?.items, !items.isEmpty {
                        // In the order the run takes them, so no line jumps.
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in runRow(item) }
                    } else if let links = report.connections, !links.isEmpty {
                        ForEach(Array(links.enumerated()), id: \.offset) { _, link in connectionRow(link) }
                    } else {
                        Text("No account is connected to a bank yet.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            } else if let error = model.syncError {
                Text(error).font(.footnote).foregroundStyle(Color.loss)
            }
        }
        .overlay { if !loaded && model.sync == nil { ProgressView() } }
        .navigationTitle("Bank sync")
        .task { await load() }
        .refreshable { await load() }
        // Back from the bank's login in the browser: ask again.
        .onChange(of: phase) { _, now in
            if now == .active { Task { await load() } }
        }
    }

    private func load() async {
        await model.loadSync()
        loaded = true
    }

    @ViewBuilder
    private func progress(_ run: SyncRun) -> some View {
        let total = run.total ?? 0
        let done = run.done ?? 0
        let failed = run.failed ?? 0
        if total > 0 {
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: Double(min(done, total)), total: Double(total))
                    .tint(failed > 0 ? amber : Color.gain)
                Group {
                    if run.running == true {
                        Text("Syncing \(min(done + 1, total)) of \(total)…")
                    } else {
                        Text(String(localized: "Done: \(total - failed) of \(total) accounts synced.")
                             + " " + String(localized: "\(run.inserted ?? 0) new bookings"))
                    }
                }
                .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func runRow(_ item: SyncItem) -> some View {
        let lapsed = item.lapsed == true
        let detail: String
        switch item.status {
        case "running": detail = String(localized: "syncing…")
        case "ok":
            let n = item.inserted ?? 0
            detail = n > 0 ? String(localized: "\(n) new bookings") : String(localized: "up to date")
        case "error":
            detail = lapsed ? String(localized: "The bank consent is over.") : item.error ?? ""
        default: detail = String(localized: "waiting")
        }
        let mark = ["ok": "green", "error": "red", "running": "running"][item.status ?? ""] ?? ""
        return SyncRow(account: item.account ?? "", source: item.source ?? "", mark: mark, detail: detail,
                       reconnect: lapsed ? model.accountPage(item.accountId) : nil)
    }

    private func connectionRow(_ c: Connection) -> some View {
        let last = Fmt.instant(c.lastSyncAt).map { String(localized: "Last sync: \(Fmt.since($0))") }
            ?? String(localized: "Never synced")
        let detail: String
        switch c.hint {
        case "expired": detail = String(localized: "The bank consent is over.") + " " + last
        case "error": detail = [c.error, last].compactMap { $0 }.joined(separator: "\n")
        case "expiring": detail = String(localized: "The bank consent ends in \(c.daysLeft ?? 0) days.") + " " + last
        default: detail = last
        }
        // Soon over counts too: renewing early costs nothing.
        let renew = c.hint == "expired" || c.hint == "expiring"
        return SyncRow(account: c.account ?? "", source: c.provider, mark: c.status ?? "", detail: detail,
                       reconnect: renew ? model.accountPage(c.accountId) : nil)
    }

    /// The dashboard's clock is shown as it reads there: it runs the sync.
    private func autoLine(_ auto: AutoSync) -> String {
        var line = String(localized: "No automatic sync has run yet.")
        if let last = auto.last, last.count >= 16 {
            let time = String(last.dropFirst(11).prefix(5))
            line = String(localized: "Last automatic sync: \(Fmt.day(last)), \(time).")
        }
        let next = auto.enabled == false
            ? String(localized: "Automatic sync is off.")
            : String(localized: "The next one is at \(auto.time ?? "12:00").")
        return line + " " + next
    }
}

/// One account: its mark, its name and bank, what there is to say, and
/// the way to the bank's login where that is what it needs.
private struct SyncRow: View {
    let account: String
    let source: String
    /// green, yellow, red, running, or anything else for waiting.
    let mark: String
    let detail: String
    let reconnect: URL?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            icon.frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(account).fontWeight(.semibold)
                if !source.isEmpty { Text(source).font(.caption).foregroundStyle(.secondary) }
                Text(detail).font(.footnote).foregroundStyle(mark == "red" ? Color.loss : Color.secondary)
                if let reconnect {
                    Link(destination: reconnect) { Text("Connect \(source) again") }
                        .buttonStyle(.bordered)
                        .padding(.top, 4)
                    Text("Opens the account on your dashboard in the browser; the button is there.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch mark {
        case "green":
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.gain)
                .accessibilityLabel("In order")
        case "yellow":
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(amber)
                .accessibilityLabel("Needs a look")
        case "red":
            Image(systemName: "xmark.circle.fill").foregroundStyle(Color.loss)
                .accessibilityLabel("Stopped")
        case "running":
            ProgressView()
        default:
            Image(systemName: "clock").foregroundStyle(.secondary)
                .accessibilityLabel("waiting")
        }
    }
}

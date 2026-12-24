import XCTest
@testable import Wealth

/// The contract, checked where it can be without a dashboard: the JSON
/// shapes, the address rules, the money rule and the error sentences.
final class WealthTests: XCTestCase {

    // CHANGELOG.md: the text before the first heading stays out, each
    // "- " line is one note, newest release first.
    func testChangelogParses() {
        let text = """
        # Was ist neu

        Nur für die, die die Datei pflegen.

        ## 1.2.7
        - Eins
        - Zwei

        ## 1.2.6
        - Drei
        """
        let releases = Release.parse(text)
        XCTAssertEqual(releases.map(\.version), ["1.2.7", "1.2.6"])
        XCTAssertEqual(releases.first?.notes, ["Eins", "Zwei"])
        XCTAssertEqual(releases.last?.notes, ["Drei"])
    }

    // The app carries the repository's changelog, not a copy of it.
    func testChangelogIsBundled() {
        XCTAssertFalse(Release.changelog().isEmpty)
    }

    // An amount typed on the phone, either way round.
    func testAmountParsesBothWays() {
        XCTAssertEqual(parseAmount("-12,50"), -12.5)
        XCTAssertEqual(parseAmount("−12.50"), -12.5)
        XCTAssertEqual(parseAmount("1.234,56"), 1234.56)
        XCTAssertEqual(parseAmount("1,234.56"), 1234.56)
        XCTAssertEqual(parseAmount("1234"), 1234)
        XCTAssertNil(parseAmount("zwölf"))
        XCTAssertNil(parseAmount(""))
    }

    // The category list as the dashboard sends it, with what may be edited.
    func testCategoryDecodesWhatMayBeEdited() throws {
        let json = """
        {"ok": true, "result": [
          {"slug": "income", "label": "Einkommen", "group": "income", "colour": "#34d399",
           "transactions": 12, "rules": 2, "deletable": false, "group_locked": true, "builtin": true},
          {"slug": "tiere", "label": "Tiere", "group": "spending"}]}
        """
        let list = try Api.decoder.decode(ToolReply<[Wealth.Category]>.self, from: Data(json.utf8)).result ?? []
        XCTAssertEqual(list.map(\Wealth.Category.slug), ["income", "tiere"])
        XCTAssertEqual(list[0].groupLocked, true)
        XCTAssertEqual(list[0].deletable, false)
        XCTAssertEqual(list[0].rules, 2)
        XCTAssertNil(list[1].deletable)
    }

    // A card payment is named by its merchant, the bank's text below;
    // a row without a counterparty reads as before.
    func testRowTitlePutsTheMerchantFirst() {
        let card = RowTitle(counterparty: "EDEKA.WIRKNER/LUDWIGSBURG",
                            description: "VISA Debitkartenumsatz vom 12.11.2026", kind: "card", limit: 70)
        XCTAssertEqual(card.title, "EDEKA.WIRKNER/LUDWIGSBURG")
        XCTAssertEqual(card.subtitle, "VISA Debitkartenumsatz vom 12.11.2026")

        let transfer = RowTitle(counterparty: "  ", description: "Miete November", kind: "transfer", limit: 70)
        XCTAssertEqual(transfer.title, "Miete November")
        XCTAssertNil(transfer.subtitle)

        let padded = RowTitle(counterparty: "PayPal Europe S.a.r.l. et Cie S.C.A                  ..",
                              description: "PayPal Europe S.a.r.l. et Cie S.C.A ..", kind: nil, limit: 70)
        XCTAssertEqual(padded.title, "PayPal Europe S.a.r.l. et Cie S.C.A ..")
        XCTAssertNil(padded.subtitle)

        XCTAssertEqual(RowTitle(counterparty: nil, description: nil, kind: "fee", limit: 70).title, "fee")
        XCTAssertEqual(RowTitle(counterparty: String(repeating: "x", count: 100),
                                description: nil, kind: nil, limit: 70).title.count, 70)
    }

    // A correction keeps what update_transaction does not send back.
    func testPatchKeepsTheAccountName() throws {
        let row = Txn(id: 7, accountId: 1, account: "Giro", txnDate: "2026-10-01",
                      description: "REWE 123", counterparty: nil, amount: -12.5, currency: "EUR",
                      kind: "withdrawal", category: nil)
        let json = """
        {"ok": true, "result": {"id": 7, "txn_date": "2026-10-02", "description": "REWE",
          "counterparty": "REWE Markt", "amount": -13.0, "currency": "EUR", "kind": "withdrawal",
          "category": "food", "source": "manual"}}
        """
        let patch = try XCTUnwrap(Api.decoder.decode(ToolReply<TxnPatch>.self, from: Data(json.utf8)).result)
        let now = patch.onto(row)
        XCTAssertEqual(now.account, "Giro")
        XCTAssertEqual(now.txnDate, "2026-10-02")
        XCTAssertEqual(now.amount, -13.0)
        XCTAssertEqual(now.category, "food")
        XCTAssertEqual(now.counterparty, "REWE Markt")
    }

    // Contract rule 5: unknown fields ignored, missing ones survivable.
    func testSnapshotDecodesWithUnknownAndMissingFields() throws {
        let json = """
        {"ok": true, "result": {
          "base_currency": "CHF",
          "net_worth": {"net_worth": 123456.78, "cash": 2000, "prices_as_of": "2026-09-23",
                        "by_class": [{"name": "Equity", "value": 100000}], "brand_new": 1},
          "performance": {"ytd": {"twr": 0.051, "pnl": 4321.5}, "1y": {"twr": -0.02}},
          "accounts": [{"id": 7, "name": "Giro", "balance_base": 1500.5, "as_of": "2026-09-22"}],
          "waiting": {"uncategorised": 12, "unassigned_spending": 3},
          "something_the_client_never_heard_of": {"x": [1, 2, 3]}
        }}
        """
        let reply = try Api.decoder.decode(ToolReply<Snapshot>.self, from: Data(json.utf8))
        let s = try XCTUnwrap(reply.result)
        XCTAssertEqual(s.currency, "CHF")
        XCTAssertEqual(s.netWorth?.total, 123456.78)
        XCTAssertEqual(s.netWorth?.pricesAsOf, "2026-09-23")
        XCTAssertEqual(s.netWorth?.byClass?.first?.name, "Equity")
        XCTAssertEqual(s.performance?["ytd"]?.twr, 0.051)
        XCTAssertEqual(s.performance?["1y"]?.twr, -0.02)
        XCTAssertEqual(s.accounts?.first?.balanceBase, 1500.5)
        XCTAssertEqual(s.accounts?.first?.asOf, "2026-09-22")
        XCTAssertEqual(s.waiting?.unassignedSpending, 3)
        XCTAssertNil(s.upcoming)
        XCTAssertNil(s.sync)
    }

    func testEmptySnapshotStillDecodes() throws {
        let s = try Api.decoder.decode(Snapshot.self, from: Data("{}".utf8))
        XCTAssertEqual(s.currency, "EUR")
        XCTAssertNil(s.netWorth?.total)
    }

    func testTransactionsDecode() throws {
        let json = """
        {"matched": 2, "returned": 1, "transactions": [
          {"id": 1, "account_id": 7, "txn_date": "2026-09-01", "description": "Rent", "amount": -950.0,
           "currency": "EUR", "security_name": null}]}
        """
        let page = try Api.decoder.decode(TransactionPage.self, from: Data(json.utf8))
        XCTAssertEqual(page.matched, 2)
        XCTAssertEqual(page.transactions?.first?.accountId, 7)
        XCTAssertEqual(page.transactions?.first?.txnDate, "2026-09-01")
    }

    // The cache is written in camelCase and read back by the same decoder
    // that reads the dashboard's snake_case.
    func testCacheRoundTrip() throws {
        var s = Snapshot()
        s.baseCurrency = "EUR"
        s.netWorth = NetWorth(netWorth: 42, pricesAsOf: "2026-09-24")
        s.performance = ["ytd": Period(twr: 0.1, pnl: 5)]
        let at = Date(timeIntervalSince1970: 1_790_000_000)
        let data = try JSONEncoder().encode(Store.Cached(at: at, snapshot: s))
        let back = try Api.decoder.decode(Store.Cached.self, from: data)
        XCTAssertEqual(back.at, at)
        XCTAssertEqual(back.snapshot.netWorth?.total, 42)
        XCTAssertEqual(back.snapshot.netWorth?.pricesAsOf, "2026-09-24")
        XCTAssertEqual(back.snapshot.performance?["ytd"]?.pnl, 5)
    }

    func testStoreCachesToDisk() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = Store(service: "test." + UUID().uuidString, directory: dir)
        XCTAssertNil(store.cached())
        var s = Snapshot()
        s.baseCurrency = "USD"
        store.cache(s)
        XCTAssertEqual(store.cached()?.snapshot.currency, "USD")
        store.forget()
        XCTAssertNil(store.cached())
    }

    // One person's figures are never drawn under another's name.
    func testCacheBelongsToWhoseFiguresItHolds() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = Store(service: "test." + UUID().uuidString, directory: dir)
        defer { store.forget() }
        var s = Snapshot()
        s.baseCurrency = "USD"
        store.cache(s)
        XCTAssertNotNil(store.cached())
        store.person = 2
        XCTAssertNil(store.cached())
        store.cache(s)
        XCTAssertEqual(store.cached()?.person, 2)
        store.person = nil
        XCTAssertNil(store.cached())
    }

    // The person goes to the tools that take it, and to no other: a tool
    // without the argument answers 400.
    func testPersonOnlyWhereTheToolTakesIt() async throws {
        let api = Api(baseURL: "https://example.com", token: "t", person: 3, session: StubProtocol.session)
        StubProtocol.reply = (200, #"{"ok": true, "result": {}}"#)
        _ = try await api.snapshot()
        var items = URLComponents(url: try XCTUnwrap(StubProtocol.lastRequest?.url),
                                  resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(items.first { $0.name == "person" }?.value, "3")
        StubProtocol.reply = (200, #"{"ok": true, "result": []}"#)
        _ = try await api.categories()
        items = URLComponents(url: try XCTUnwrap(StubProtocol.lastRequest?.url),
                              resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertNil(items.first { $0.name == "person" })
    }

    // CONTRACT.md → Pairing: both schemes, a path prefix kept.
    func testNormalise() {
        XCTAssertEqual(Api.normalise("  dashboard.example.com/ "), "https://dashboard.example.com")
        XCTAssertEqual(Api.normalise("192.168.1.20:8000"), "http://192.168.1.20:8000")
        XCTAssertEqual(Api.normalise("localhost:8000"), "http://localhost:8000")
        XCTAssertEqual(Api.normalise("http://nas.local:8000/"), "http://nas.local:8000")
        XCTAssertEqual(Api.normalise("https://example.com/wealth/"), "https://example.com/wealth")
        XCTAssertEqual(Api.normalise(""), "")
    }

    // Contract rule 3: money always with two decimals.
    func testMoneyDecimals() {
        let us = Locale(identifier: "en_US")
        XCTAssertEqual(Fmt.money(999.5, "USD", locale: us), "$999.50")
        XCTAssertEqual(Fmt.money(1234.56, "USD", locale: us), "$1,234.56")
        XCTAssertEqual(Fmt.money(3300, "USD", locale: us), "$3,300.00")
        XCTAssertEqual(Fmt.signedMoney(3300, "USD", locale: us), "+$3,300.00")
        XCTAssertEqual(Fmt.money(nil, "USD", locale: us), "—")
        XCTAssertEqual(Fmt.signedMoney(-12.5, "USD", locale: us), "−$12.50")
        XCTAssertEqual(Fmt.percent(0.0512, locale: us), "+5.12 %")
        XCTAssertEqual(Fmt.percent(-0.02, locale: us), "-2.00 %")
    }

    // A number format picked in Settings swaps the separators and keeps
    // the rest of the phone's way: where the symbol goes, the spacing.
    func testPickedNumberFormat() {
        let us = Locale(identifier: "en_US")
        let de = Locale(identifier: "de_DE")
        XCTAssertEqual(Fmt.money(12234.56, "USD", locale: us, shape: "de"), "$12.234,56")
        XCTAssertTrue(Fmt.money(12234.56, "EUR", locale: de, shape: "en").hasPrefix("12,234.56"))
        XCTAssertEqual(Fmt.money(12234.56, "USD", locale: us, shape: ""), "$12,234.56")
        XCTAssertEqual(Fmt.money(12234.56, "USD", locale: us, shape: "nonsense"), "$12,234.56")
        XCTAssertEqual(Fmt.signedMoney(-1234.5, "USD", locale: us, shape: "ch"), "−$1\u{2019}234.50")
        XCTAssertEqual(Fmt.percent(0.1234, locale: de, shape: "en"), "+12.34 %")
        XCTAssertEqual(Fmt.quantity(1061, locale: us, shape: "fr"), "1\u{202F}061")
        XCTAssertEqual(Fmt.example("de"), "1.234,56")
    }

    func testDay() {
        let us = Locale(identifier: "en_US")
        XCTAssertEqual(Fmt.day("2026-09-24", locale: us), "Sep 24, 2026")
        XCTAssertEqual(Fmt.day("2026-09-24T10:00:00Z", locale: us), "Sep 24, 2026")
        XCTAssertEqual(Fmt.day(nil, locale: us), "")
    }

    // The error sentence is the dashboard's own when it gives one.
    func testToolErrorCarriesTheDashboardsSentence() async {
        StubProtocol.reply = (401, #"{"ok": false, "error": "Token revoked."}"#)
        let api = Api(baseURL: "https://example.com", token: "t", session: StubProtocol.session)
        do {
            _ = try await api.snapshot()
            XCTFail("expected a failure")
        } catch let failure as Api.Failure {
            XCTAssertEqual(failure, Api.Failure(status: 401, message: "Token revoked."))
        } catch {
            XCTFail("unexpected \(error)")
        }
    }

    func testToolWithoutWordsGetsOurs() async {
        StubProtocol.reply = (404, "not json")
        let api = Api(baseURL: "https://example.com", token: "t", session: StubProtocol.session)
        do {
            _ = try await api.snapshot()
            XCTFail("expected a failure")
        } catch let failure as Api.Failure {
            XCTAssertEqual(failure.status, 404)
            XCTAssertEqual(failure.message, Api.sentence(for: 404))
        } catch {
            XCTFail("unexpected \(error)")
        }
    }

    func testToolSendsTokenAndArguments() async throws {
        StubProtocol.reply = (200, #"{"ok": true, "result": {"matched": 0, "returned": 0, "transactions": []}}"#)
        let api = Api(baseURL: "https://example.com/wealth", token: "secret", session: StubProtocol.session)
        _ = try await api.transactions(accountId: 7, query: " rent & co ")
        let request = try XCTUnwrap(StubProtocol.lastRequest)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret")
        let parts = try XCTUnwrap(URLComponents(url: try XCTUnwrap(request.url), resolvingAgainstBaseURL: false))
        XCTAssertEqual(parts.path, "/wealth/api/v1/tools/transactions")
        let items = Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(items["account_id"], "7")
        XCTAssertEqual(items["q"], "rent & co")
    }

    func testPairRefusal() async {
        StubProtocol.reply = (400, #"{"ok": false, "error": "That code has expired."}"#)
        do {
            _ = try await Api.pair(baseURL: "example.com", code: "123456", session: StubProtocol.session)
            XCTFail("expected a failure")
        } catch let failure as Api.Failure {
            XCTAssertEqual(failure.message, "That code has expired.")
            XCTAssertEqual(StubProtocol.lastRequest?.url?.absoluteString, "https://example.com/api/v1/pair")
        } catch {
            XCTFail("unexpected \(error)")
        }
    }

    // Contract rule 8: an unticked class leaves the figure; with nothing
    // unticked the dashboard's own total stands, rounding and all.
    func testFigureWithoutChosenClasses() {
        var s = Snapshot()
        s.netWorth = NetWorth(netWorth: 1_000.4, byClass: [
            ClassValue(name: "Cash", value: 200), ClassValue(name: "Equity", value: 300),
            ClassValue(name: "Real estate", value: 500),
        ])
        XCTAssertEqual(s.figure(excluding: []), 1_000.4)
        XCTAssertEqual(s.figure(excluding: ["Something gone"]), 1_000.4)
        XCTAssertEqual(s.figure(excluding: ["Real estate"]), 500)
        XCTAssertEqual(s.figure(excluding: ["Real estate", "Equity"]), 200)
    }

    // `by_class` lists what is owned, not what is owed: the debt goes back
    // in as a line of its own, or one untick drops every mortgage.
    func testFigureCountsTheDebt() {
        var s = Snapshot()
        s.netWorth = NetWorth(netWorth: 1_457_945, debt: 54_368, byClass: [
            ClassValue(name: "Equity", value: 1_012_313), ClassValue(name: "Real estate", value: 500_000),
        ])
        XCTAssertEqual(s.classes.last, ClassValue(name: Snapshot.debtClass, value: -54_368))
        XCTAssertEqual(s.figure(excluding: []), 1_457_945)
        XCTAssertEqual(s.figure(excluding: ["Equity"]), 500_000 - 54_368)
        XCTAssertEqual(s.figure(excluding: ["Equity", Snapshot.debtClass]), 500_000)
        s.netWorth?.debt = 0
        XCTAssertEqual(s.classes.count, 2)
    }

    func testExcludedClassesSurviveAndAreForgotten() throws {
        let suite = "test." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = Store(service: suite, directory: dir, defaults: defaults)
        store.excludedClasses = ["Real estate"]
        XCTAssertEqual(Store(service: suite, directory: dir, defaults: defaults).excludedClasses, ["Real estate"])
        store.forget()
        XCTAssertEqual(store.excludedClasses, [])
        defaults.removePersistentDomain(forName: suite)
    }

    // Contract rule 6: features hide below their floor.
    func testDashboardVersion() {
        XCTAssertTrue(DashboardVersion.isAtLeast("0.73.0", "0.73.0"))
        XCTAssertTrue(DashboardVersion.isAtLeast("0.73.2", "0.73.0"))
        XCTAssertTrue(DashboardVersion.isAtLeast("1.0", "0.73.0"))
        XCTAssertFalse(DashboardVersion.isAtLeast("0.72.7", "0.73.0"))
        XCTAssertFalse(DashboardVersion.isAtLeast("0.9.9", "0.73.0"))
        XCTAssertTrue(DashboardVersion.isAtLeast("0.73.0-dev", "0.73.0"))
    }

    func testCashflowDecodes() throws {
        let json = """
        {"months": [{"month": "2026-08", "income": 5000, "spending": 3200.5, "investment": 500,
                     "net": 1799.5, "categories": {"rent": 1200}}],
         "by_category": [{"category": "rent", "label": "Rent", "colour": "#7c3aed", "total": 14400, "per_month": 1200}],
         "income_by_category": [],
         "total_investment": 6000, "average_income": 5000, "average_spending": 3200.5,
         "months_covered": 12, "base_currency": "EUR",
         "unconverted": [{"currency": "CHF", "amount": 12.5}]}
        """
        let flow = try Api.decoder.decode(Cashflow.self, from: Data(json.utf8))
        XCTAssertEqual(flow.months?.first?.month, "2026-08")
        XCTAssertEqual(flow.byCategory?.first?.perMonth, 1200)
        XCTAssertEqual(flow.byCategory?.first?.title, "Rent")
        XCTAssertEqual(flow.averageNet, 1799.5)
        XCTAssertEqual(flow.averageInvestment, 500)
        XCTAssertEqual(flow.unconverted?.first?.currency, "CHF")
    }

    // Contract rule 9: the cheap refresh is a POST to refresh_market.
    func testRefreshMarketPosts() async throws {
        StubProtocol.reply = (200, #"{"ok": true, "result": {"prices": {"priced": 12, "failed": [{"isin": "IE00B4L5Y983", "error": "no quote"}], "held": 13}, "rates": {"days": 1, "currencies": 30, "latest": "2026-09-23"}, "net_worth": {"base_currency": "EUR", "net_worth": 5}}}"#)
        let api = Api(baseURL: "https://example.com", token: "t", session: StubProtocol.session)
        let market = try await api.refreshMarket()
        XCTAssertEqual(market.prices?.priced, 12)
        XCTAssertEqual(market.netWorth?.total, 5)
        XCTAssertEqual(market.prices?.failed?.first?.isin, "IE00B4L5Y983")
        let request = try XCTUnwrap(StubProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/api/v1/tools/refresh_market")
    }

    // The bank sync: started with a POST, read as run, connections, clock.
    func testSyncStartReadsTheReport() async throws {
        StubProtocol.reply = (200, #"{"ok": true, "result": {"started": true, "run": {"running": true, "total": 2, "done": 1, "failed": 1, "inserted": 0, "items": [{"kind": "bank", "account_id": 4, "account": "Giro", "source": "DKB", "country": "DE", "status": "error", "inserted": 0, "error": "401", "lapsed": true}, {"kind": "broker", "account_id": 5, "account": "Depot", "source": "saxo", "status": "running", "lapsed": false}]}, "connections": [{"account_id": 4, "account": "Giro", "source": "DKB", "status": "red", "hint": "expired", "last_sync_at": "2026-12-20T11:00:00+00:00", "days_left": 12, "error": "401", "kind": "bank", "lapsed": true}], "auto": {"enabled": true, "time": "12:00", "last": "2026-12-20T12:00:05"}}}"#)
        let api = Api(baseURL: "https://example.com", token: "t", session: StubProtocol.session)
        let report = try await api.syncStart()
        XCTAssertTrue(report.running)
        XCTAssertEqual(report.run?.items?.first?.lapsed, true)
        XCTAssertEqual(report.connections?.first?.provider, "DKB")
        XCTAssertEqual(report.connections?.first?.accountId, 4)
        XCTAssertNotNil(Fmt.instant(report.connections?.first?.lastSyncAt))
        XCTAssertEqual(report.auto?.time, "12:00")
        let request = try XCTUnwrap(StubProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/api/v1/tools/sync_start")
    }

    // An older dashboard's connections name the bank under `bank`.
    func testSyncHealthIsABareList() async throws {
        StubProtocol.reply = (200, #"{"ok": true, "result": [{"link_id": 1, "account_id": 4, "account": "Giro", "bank": "DKB", "hours_ago": 3.5, "days_left": null, "status": "green", "hint": "ok"}]}"#)
        let api = Api(baseURL: "https://example.com", token: "t", session: StubProtocol.session)
        let links = try await api.syncHealth()
        XCTAssertEqual(links.first?.provider, "DKB")
        XCTAssertNil(links.first?.daysLeft)
    }

    // A refused quote is named with its reason, beside the figures.
    func testMarketNoteNamesWhatWasNotQuoted() throws {
        let json = #"{"prices": {"priced": 10, "failed": [{"isin": "IE00B4L5Y983", "error": "429 Too Many Requests"}, {"isin": "DE0005190003"}, {"isin": "US0378331005", "error": "x"}]}, "rates": {"error": "ECB down"}}"#
        let market = try Api.decoder.decode(Market.self, from: Data(json.utf8))
        let note = try XCTUnwrap(market.note)
        XCTAssertTrue(note.contains("IE00B4L5Y983: 429 Too Many Requests"), note)
        XCTAssertTrue(note.contains("DE0005190003"), note)
        XCTAssertFalse(note.contains("US0378331005"), note)
        XCTAssertTrue(note.contains("ECB down"), note)
        let clean = try Api.decoder.decode(Market.self, from: Data(#"{"prices": {"priced": 3, "failed": []}}"#.utf8))
        XCTAssertNil(clean.note)
    }

    // A refresh that went through is not an error because a field in its
    // report came back in a shape the phone did not expect.
    func testRefreshMarketToleratesOddShapes() async throws {
        StubProtocol.reply = (200, #"{"ok": true, "result": {"prices": {"priced": "12", "failed": 3}, "rates": {"latest": 20260923, "currencies": ["USD", "CHF"]}, "net_worth": 5}}"#)
        let api = Api(baseURL: "https://example.com", token: "t", session: StubProtocol.session)
        let market = try await api.refreshMarket()
        XCTAssertNil(market.prices?.priced)
        XCTAssertNil(market.rates?.currencies)
        XCTAssertNil(market.netWorth)
    }

    // What cannot be read says which call and which field.
    func testUnreadableAnswerNamesTheField() async throws {
        StubProtocol.reply = (200, #"{"ok": true, "result": {"months": "many"}}"#)
        let api = Api(baseURL: "https://example.com", token: "t", session: StubProtocol.session)
        do {
            _ = try await api.cashflow()
            XCTFail("expected a failure")
        } catch let failure as Api.Failure {
            XCTAssertTrue(failure.message.contains("cashflow"), failure.message)
            XCTAssertTrue(failure.message.contains("months"), failure.message)
        }
    }

    // MARK: The portfolio

    func testHoldingsDecode() throws {
        let json = #"{"base_currency": "EUR", "prices_as_of": "2026-09-23", "holdings": [{"isin": "IE00B4L5Y983", "name": "World", "quantity": 12.5, "net_invested": 1000, "price": 100.5, "price_kind": "market", "value": 1256.25, "value_base": 1256.25, "accounts": ["Depot"], "incomplete_history": false, "last_price": 99}]}"#
        let held = try Api.decoder.decode(Holdings.self, from: Data(json.utf8))
        let h = try XCTUnwrap(held.holdings?.first)
        XCTAssertEqual(h.netInvested, 1000)
        XCTAssertEqual(h.gain, 256.25, accuracy: 0.001)
        XCTAssertEqual(h.id, "IE00B4L5Y983")
    }

    // The decoder turns dictionary keys to camelCase too: `asset_class`
    // must still be found, and ISINs and "1y" must survive untouched.
    func testAllocationAndReturnsKeys() throws {
        let ring = #"{"total": 100, "cash": 10, "dimensions": {"asset_class": {"has_targets": false, "rows": [{"key": "real_estate", "value": 60, "share": 60.0, "target": null, "drift": null, "gap": null}]}, "region": {"rows": []}}}"#
        let allocation = try Api.decoder.decode(Allocation.self, from: Data(ring.utf8))
        XCTAssertEqual(allocation.byClass.first?.key, "real_estate")
        XCTAssertEqual(allocation.byClass.first?.share, 60)

        let perf = #"{"all": {"twr": 0.12, "twr_annual": 0.04, "mwr": 0.05, "days": 900, "since": "2024-01-02"}, "ytd": {"twr": 0.03}, "1y": {"twr": 0.07}, "holdings": {"IE00B4L5Y983": {"name": "World", "twr": 0.2}}}"#
        let returns = try Api.decoder.decode(Returns.self, from: Data(perf.utf8))
        XCTAssertEqual(returns.year?.twr, 0.07)
        XCTAssertEqual(returns.all?.twrAnnual, 0.04)
        XCTAssertEqual(returns.holdings?["IE00B4L5Y983"]?.twr, 0.2)
    }

    func testHistoryLineSkipsEmptyDays() throws {
        let json = #"{"period": "1y", "points": [{"date": "2026-01-01", "net_worth": 1}, {"date": "2026-01-02", "net_worth": null}, {"date": "2026-01-03", "net_worth": 3}], "first_date": "2024-05-01", "start": {"date": "2026-01-01", "net_worth": 1}}"#
        let history = try Api.decoder.decode(History.self, from: Data(json.utf8))
        XCTAssertEqual(history.line, [1, 3])
    }

    // The eight return windows on a history that knows six: a week is
    // cut from the month, three years from everything, and a day keeps
    // both ends of its line even when the last point is the only one in it.
    func testTimeWindowCutsTheHistory() throws {
        XCTAssertEqual(["1d", "1w", "1m", "3m", "ytd", "1y", "3y", "all"].map(TimeWindow.serverPeriod),
                       ["1m", "1m", "1m", "3m", "ytd", "1y", "all", "all"])
        let today = ISO8601DateFormatter().date(from: "2026-11-05T12:00:00Z")!
        XCTAssertEqual(TimeWindow.cutoff("1w", today: today), "2026-10-29")
        XCTAssertNil(TimeWindow.cutoff("1m", today: today))
        let days = (20...31).map { #"{"date": "2026-10-\#($0)", "net_worth": \#($0)}"# }
            + (1...5).map { #"{"date": "2026-11-0\#($0)", "net_worth": \#(31 + $0)}"# }
        let json = #"{"period": "1m", "points": ["# + days.joined(separator: ",") + "]}"
        let month = try Api.decoder.decode(History.self, from: Data(json.utf8))
        let week = TimeWindow.trim(month, to: "1w", today: today)
        XCTAssertEqual(week.lineDates.first, "2026-10-29")
        XCTAssertEqual(week.line.count, 8)
        XCTAssertEqual(week.firstDate, "2026-10-29")
        var sparse = month
        sparse.points = Array(month.points!.prefix(3))   // nothing in the last day
        XCTAssertEqual(TimeWindow.trim(sparse, to: "1d", today: today).line.count, 2)
        XCTAssertEqual(TimeWindow.trim(month, to: "1m", today: today).line.count, 17)
    }

    // A window's figures sit beside the whole-time ones, per holding too.
    func testReturnsOverAWindow() throws {
        let json = #"{"all": {"twr": 0.2}, "period": {"key": "1w", "twr": 0.01, "pnl": 120.5, "since": "2026-10-29"}, "holdings": {"IE00B4L5Y983": {"name": "World", "twr": 0.3, "period": {"twr": -0.02, "pnl": -40}}}}"#
        let r = try Api.decoder.decode(Returns.self, from: Data(json.utf8))
        XCTAssertEqual(r.period?.pnl, 120.5)
        XCTAssertEqual(r.holdings?["IE00B4L5Y983"]?.period?.pnl, -40)
        XCTAssertEqual(r.holdings?["IE00B4L5Y983"]?.twr, 0.3)
    }

    // The portfolio draws the depots alone; a day taken from another
    // app's totals has no split and drops out of that line only.
    func testHistorySecuritiesLine() throws {
        let json = #"{"points": [{"date": "2026-01-01", "net_worth": 900, "securities": null, "recorded": true}, {"date": "2026-01-02", "net_worth": 1000, "cash": 400, "securities": 600}, {"date": "2026-01-03", "net_worth": 1100, "cash": 400, "securities": 700}]}"#
        let history = try Api.decoder.decode(History.self, from: Data(json.utf8))
        XCTAssertEqual(history.line, [900, 1000, 1100])
        XCTAssertEqual(history.securities, [600, 700])
        XCTAssertEqual(history.securitiesDates, ["2026-01-02", "2026-01-03"])
    }

    // MARK: The triage

    func testQueueAndCategoriesDecode() throws {
        let queue = #"{"remaining": 140, "transactions": [{"id": 7, "account_id": 2, "account_name": "Giro", "txn_date": "2026-09-20", "description": "TENMANYA BERLIN", "counterparty": null, "amount": -23.5, "currency": "EUR", "kind": "card", "suggestion": "restaurants", "pattern": "Tenmanya"}]}"#
        let q = try Api.decoder.decode(Queue.self, from: Data(queue.utf8))
        XCTAssertEqual(q.transactions?.first?.pattern, "Tenmanya")
        XCTAssertEqual(q.remaining, 140)

        let list = ##"[{"slug": "restaurants", "label": "Restaurants", "group": "spending", "colour": "#f59e0b", "transactions": 31, "rules": 4, "deletable": true, "group_locked": false}]"##
        let categories = try Api.decoder.decode([Wealth.Category].self, from: Data(list.utf8))
        XCTAssertEqual(categories.first?.title, "Restaurants")
    }

    // `remember` must go as a JSON boolean: the dashboard is Python, and
    // the string "false" is true there.
    func testVerdictGoesAsJSONTypes() async throws {
        StubProtocol.reply = (200, #"{"ok": true, "result": {"txn_id": 7, "category": "other", "rule": null, "applied": 0}}"#)
        let api = Api(baseURL: "https://example.com", token: "t", session: StubProtocol.session)
        try await api.deliver(Verdict(txnId: 7, category: "other", pattern: " Tenmanya ", remember: false))
        XCTAssertEqual(StubProtocol.lastRequest?.url?.path, "/api/v1/tools/set_category")
        let body = try XCTUnwrap(StubProtocol.lastBody)
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(sent["txn_id"] as? Int, 7)
        XCTAssertEqual(sent["pattern"] as? String, "Tenmanya")
        XCTAssertTrue((sent["remember"] as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } ?? false)
        XCTAssertEqual(sent["remember"] as? Bool, false)
    }

    func testPendingVerdictsSurviveInOrder() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = Store(service: "test." + UUID().uuidString, directory: dir)
        store.queue(Verdict(txnId: 1, category: "food"))
        store.queue(Verdict(txnId: 2, owner: "shared"))
        let again = Store(service: "test.other", directory: dir).pending()
        XCTAssertEqual(again.map(\.txnId), [1, 2])
        XCTAssertEqual(again.last?.owner, "shared")
        store.savePending([])
        XCTAssertTrue(store.pending().isEmpty)
    }

    // MARK: The share sheet and the background round

    func testImportSendsMultipartAndReadsTheReport() async throws {
        StubProtocol.reply = (200, #"{"ok": true, "account": {"id": 3, "name": "Giro"}, "result": {"label": "ING CSV", "inserted": 12, "duplicates": 40, "skipped": 0, "parsed": 52, "problems": [], "notes": ["Two rows kept out."], "closing_balance": 10.5, "unrecognised": [], "imports": [1]}}"#)
        let api = Api(baseURL: "https://example.com", token: "t", session: StubProtocol.session)
        let reply = try await api.importFiles(accountId: 3, files: [Api.Upload(name: "a.csv", mime: "text/csv", data: Data("x;y".utf8))])
        XCTAssertEqual(reply.result?.inserted, 12)
        XCTAssertEqual(reply.result?.notes, ["Two rows kept out."])
        XCTAssertEqual(reply.account?.name, "Giro")
        XCTAssertEqual(reply.result?.imports, [1])
        XCTAssertEqual(StubProtocol.lastRequest?.url?.path, "/api/v1/accounts/3/import")
        let body = String(decoding: try XCTUnwrap(StubProtocol.lastBody), as: UTF8.self)
        XCTAssertTrue(body.contains(#"name="file"; filename="a.csv""#), body)
    }

    // The ids go as JSON numbers, and the answer is how many rows went.
    func testUndoImportPostsNumbers() async throws {
        StubProtocol.reply = (200, #"{"ok": true, "result": {"account_id": 3, "import_id": 41, "removed": 12}}"#)
        let api = Api(baseURL: "https://example.com", token: "t", session: StubProtocol.session)
        let removed = try await api.undoImport(accountId: 3, importId: 41)
        XCTAssertEqual(removed, 12)
        XCTAssertEqual(StubProtocol.lastRequest?.httpMethod, "POST")
        XCTAssertEqual(StubProtocol.lastRequest?.url?.path, "/api/v1/tools/undo_import")
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(StubProtocol.lastBody)) as? [String: Any])
        XCTAssertEqual(sent["account_id"] as? Int, 3)
        XCTAssertEqual(sent["import_id"] as? Int, 41)
    }

    // Undo shows only where it would do something, on a dashboard that
    // knows how.
    @MainActor
    func testUndoOfferedOnlyWhenSomethingCame() throws {
        func reply(_ inserted: Int, _ imports: String) throws -> ImportReply {
            try Api.decoder.decode(ImportReply.self, from: Data(#"{"ok": true, "account": {"id": 3}, "result": {"inserted": \#(inserted), "imports": \#(imports)}}"#.utf8))
        }
        let state = ShareState()
        state.serverVersion = "0.74.0"
        state.reply = try reply(12, "[4, 5]")
        XCTAssertEqual(state.undoable?.account, 3)
        XCTAssertEqual(state.undoable?.imports, [4, 5])
        state.reply = try reply(0, "[6]")
        XCTAssertNil(state.undoable)
        state.reply = try reply(12, "[]")
        XCTAssertNil(state.undoable)
        state.reply = try reply(12, "[4]")
        state.serverVersion = "0.73.9"
        XCTAssertNil(state.undoable)
    }

    @MainActor
    func testUndoTakesBackNewestFirst() async throws {
        StubProtocol.reply = (200, #"{"ok": true, "result": {"removed": 2}}"#)
        let state = ShareState()
        state.api = Api(baseURL: "https://example.com", token: "t", session: StubProtocol.session)
        state.serverVersion = "0.74.0"
        state.reply = try Api.decoder.decode(ImportReply.self, from: Data(#"{"ok": true, "account": {"id": 3}, "result": {"inserted": 4, "imports": [4, 5]}}"#.utf8))
        await state.undo()
        XCTAssertEqual(state.undone, 4)
        XCTAssertNil(state.error)
        // The last call was the older import: the newer went first.
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(StubProtocol.lastBody)) as? [String: Any])
        XCTAssertEqual(sent["import_id"] as? Int, 4)
    }

    func testImportRefusalCarriesTheSentence() async {
        StubProtocol.reply = (422, #"{"ok": false, "error": "No reader recognised any of those files.", "files": ["a.pdf"]}"#)
        let api = Api(baseURL: "https://example.com", token: "t", session: StubProtocol.session)
        do {
            _ = try await api.importFiles(accountId: 3, files: [Api.Upload(name: "a.pdf", data: Data([1]))])
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? Api.Failure, Api.Failure(status: 422, message: "No reader recognised any of those files."))
        }
    }

    // Money about to run out outranks a stopped link, which outranks a
    // long queue; a short queue is no news at all.
    func testNoticeOrder() {
        var s = Snapshot()
        s.waiting = Waiting(uncategorised: 4, unassignedSpending: 3)
        XCTAssertNil(Round.pick(s))
        s.waiting = Waiting(uncategorised: 25, unassignedSpending: 0)
        XCTAssertEqual(Round.pick(s)?.key, "queue:2")
        s.sync = SyncHealth(links: 3, red: 1)
        XCTAssertEqual(Round.pick(s)?.key, "red:1")
        s.upcoming = Upcoming(belowZero: Event(date: "2026-10-01", name: "Rent", amount: -900, account: "Giro", running: -120))
        XCTAssertEqual(Round.pick(s)?.key, "below:2026-10-01")
    }
}

/// Answers every request with one canned reply, and remembers the request.
final class StubProtocol: URLProtocol {
    nonisolated(unsafe) static var reply: (Int, String) = (200, "{}")
    nonisolated(unsafe) static var lastRequest: URLRequest?
    /// A request's body arrives here as a stream, not as `httpBody`.
    nonisolated(unsafe) static var lastBody: Data?

    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        return URLSession(configuration: config)
    }()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        StubProtocol.lastRequest = request
        StubProtocol.lastBody = request.httpBody ?? request.httpBodyStream.map { stream in
            stream.open()
            defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                data.append(buffer, count: n)
            }
            return data
        }
        let (status, body) = StubProtocol.reply
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

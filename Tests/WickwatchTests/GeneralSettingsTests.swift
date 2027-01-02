import Foundation
import ServiceManagement
import Testing
@testable import Wickwatch

@MainActor
struct GeneralSettingsTests {
    @Test func themesPersistIndependentlyOfAppearanceAndNotifyOnlyOnChange() throws {
        let domain = "Wickwatch.theme-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let settings = GeneralSettingsModel(prefs: prefs, applyAppearance: { _ in })
        #expect(settings.theme == .classic)
        prefs.set("unavailable", forKey: WickwatchTheme.preference)
        #expect(WickwatchTheme.load(from: prefs) == .classic)
        settings.setAppearance(.dark)
        var changes: [WickwatchTheme] = []
        settings.onThemeChange = { changes.append($0) }
        #expect(WickwatchTheme.allCases.map(\.rawValue) == ["classic", "spongeBob", "titan", "onePiece", "naruto", "bleach"])
        for choice in Array(WickwatchTheme.allCases.dropFirst()) + [.classic] {
            settings.theme = choice
            settings.theme = choice
            let reopened = GeneralSettingsModel(prefs: prefs)
            #expect(reopened.theme == choice && reopened.appearance == .dark)
        }
        #expect(changes == [.spongeBob, .titan, .onePiece, .naruto, .bleach, .classic])
    }

    @Test func interfacePreferencesUseOnlySuppliedDomainAndLanguageChangesAtRelaunch() throws {
        let domain = "Wickwatch.appearance-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        var applied: [InterfaceAppearance] = []
        let model = GeneralSettingsModel(prefs: prefs, version: "1.0.0", applyAppearance: { applied.append($0) })
        model.start()
        #expect(model.language == .system && model.appearance == .system)
        #expect(applied == [.system])
        model.setAppearance(.dark)
        model.setLanguage(.chinese)
        #expect(applied == [.system, .dark])
        #expect(model.launchLanguage == .system && model.language == .chinese)
        let relaunched = GeneralSettingsModel(prefs: prefs, version: "1.0.0", applyAppearance: { applied.append($0) })
        #expect(relaunched.appearance == .dark && relaunched.launchLanguage == .chinese)
        #expect(InterfaceLanguage.chinese.usesChinese(preferred: "en-GB"))
        #expect(!InterfaceLanguage.english.usesChinese(preferred: "zh-Hans"))
        #expect(InterfaceLanguage.system.usesChinese(preferred: "zh-Hant"))
        #expect(!InterfaceLanguage.system.usesChinese(preferred: nil))
        #expect(prefs.persistentDomain(forName: domain)?["AppleLanguages"] == nil)
        model.setAppearance(.system)
        #expect(applied.last == .system)
        model.stop()
    }

    @Test func serviceStateRespectsExistingAgentLocationAndApproval() {
        let installed = URL(fileURLWithPath: "/Applications/Wickwatch.app")
        let downloads = URL(fileURLWithPath: "/Users/example/Downloads/Wickwatch.app")
        let translocated = URL(fileURLWithPath: "/private/var/folders/example/AppTranslocation/example/d/Wickwatch.app")
        #expect(LoginSetting.resolve(app: installed, legacyAgentExists: true, service: .notRegistered) == .externalAgent)
        #expect(LoginSetting.resolve(app: installed, legacyAgentExists: true, service: .enabled) == .externalAgent)
        #expect(LoginSetting.resolve(app: installed, legacyAgentExists: false, service: .notRegistered) == .off)
        #expect(LoginSetting.resolve(app: installed, legacyAgentExists: false, service: .enabled) == .on)
        #expect(LoginSetting.resolve(app: installed, legacyAgentExists: false, service: .requiresApproval) == .needsApproval)
        #expect(LoginSetting.resolve(app: installed, legacyAgentExists: false, service: .notFound) == .unavailable)
        for app in [downloads, translocated, URL(fileURLWithPath: "/Applications-copy/Wickwatch.app")] {
            #expect(LoginSetting.resolve(app: app, legacyAgentExists: false, service: .notRegistered) == .moveToApplications)
        }
    }

    @Test func comparesSemanticReleaseVersionsAndBuildMetadata() throws {
        let sorted = ["1.0.0-alpha", "1.0.0-alpha.1", "1.0.0-alpha.beta", "1.0.0-beta", "1.0.0-beta.2",
                      "1.0.0-beta.11", "1.0.0-rc.1", "1.0.0", "1.0.2", "1.0.10", "1.10.0", "2.0.0",
                      "10000000000000000000000000000000000000.0.0"]
        let versions = try sorted.map { text in try #require(ReleaseVersion(text)) }
        #expect(versions.sorted() == versions)
        for (a, b) in zip(versions, versions.dropFirst()) { #expect(a < b) }
        #expect(ReleaseVersion("v1.2.3+sha.001") == ReleaseVersion("1.2.3+other"))
        for invalid in ["", "v", "+build", "1", "1.0", "01.0.0", "1.00.1", "1.2.3.4", "1.2.3-", "1.2.3+",
                        "1.0.0-01", "1.0.0+a..b", "1.2.3/extra", " 1.2.3", "1.2.3-é", "v1.2.3?x=1"] {
            #expect(ReleaseVersion(invalid) == nil)
            #expect(ReleaseLookup.page(for: invalid) == nil)
        }
    }

    @Test func acceptsOnlyThisProjectsPublishedCanonicalTagPage() throws {
        let tag = "v1.12.3"
        let url = try #require(ReleaseLookup.page(for: tag)).absoluteString
        func metadata(_ tag: String, page: String, draft: Bool = false, pre: Bool = false) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["tag_name": tag, "html_url": page, "draft": draft, "prerelease": pre])
        }
        #expect(try ReleaseLookup.decode(metadata(tag, page: url)) == tag)
        for invalid in [url + "?auth=1", url + "#here", url.replacingOccurrences(of: "github.com", with: "github.com.example.org"),
                        url.replacingOccurrences(of: "https:", with: "http:"), url.replacingOccurrences(of: "/wickwatch/", with: "/other/"),
                        url.replacingOccurrences(of: "github.com/", with: "github.com:443/"),
                        url.replacingOccurrences(of: "github.com/", with: "person@github.com/"),
                        url.replacingOccurrences(of: tag, with: "v1.12.4")] {
            #expect(throws: (any Error).self) { try ReleaseLookup.decode(metadata(tag, page: invalid)) }
        }
        #expect(throws: (any Error).self) { try ReleaseLookup.decode(metadata(tag, page: url, draft: true)) }
        #expect(throws: (any Error).self) { try ReleaseLookup.decode(metadata(tag, page: url, pre: true)) }
        #expect(throws: (any Error).self) { try ReleaseLookup.decode(metadata(tag + "-beta.1", page: url + "-beta.1")) }
        #expect(throws: (any Error).self) { try ReleaseLookup.decode(Data(repeating: 32, count: 512 * 1024 + 1)) }
    }

    private actor Source {
        typealias PendingReply = CheckedContinuation<String, Never>
        enum Answer { case tag(String), offline, delayed(AsyncStream<PendingReply>.Continuation) }
        private var answers: [Answer]
        private(set) var calls = 0
        init(_ answers: [Answer]) { self.answers = answers }
        func fetch() async throws -> String {
            calls += 1
            guard !answers.isEmpty else { throw URLError(.resourceUnavailable) }
            switch answers.removeFirst() {
            case let .tag(tag): return tag
            case .offline: throw URLError(.notConnectedToInternet)
            case let .delayed(pending):
                return await withCheckedContinuation { reply in _ = pending.yield(reply) }
            }
        }
    }

    @Test func dailyChecksThrottleFailuresAcrossLaunchAndManualRetryReplacesOutcome() async throws {
        let domain = "Wickwatch.update-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        var time = Date(timeIntervalSince1970: 1_800_000_000)
        let source = Source([.tag("v1.10.0"), .offline, .tag("v1.10.1")])
        func make() -> GeneralSettingsModel {
            GeneralSettingsModel(prefs: prefs, version: "1.2.0", now: { time }, applyAppearance: { _ in }, lookup: { try await source.fetch() })
        }
        let first = make()
        first.start()
        #expect(!first.automatic && !first.hasScheduledCheck && !first.checking)
        first.setAutomatic(true)
        first.checkNow()
        let automatic = try #require(first.request)
        await automatic.value
        #expect(await source.calls == 1)
        #expect(first.availableTag == "v1.10.0" && first.checkedAt == time)
        #expect(first.hasScheduledCheck)
        first.stop()

        time = time.addingTimeInterval(GeneralSettingsModel.interval - 1)
        let beforeDeadline = make()
        beforeDeadline.start()
        #expect(beforeDeadline.hasScheduledCheck && !beforeDeadline.checking)
        beforeDeadline.stop()

        time = time.addingTimeInterval(1)
        let expired = make()
        expired.start()
        let offline = try #require(expired.request)
        await offline.value
        #expect(await source.calls == 2)
        #expect(expired.failed && expired.availableTag == "v1.10.0")
        expired.stop()
        let restored = make()
        restored.start()
        #expect(restored.failed && restored.checkedAt == time && restored.hasScheduledCheck)
        restored.checkNow()
        let retry = try #require(restored.request)
        await retry.value
        #expect(await source.calls == 3)
        #expect(!restored.failed && restored.availableTag == "v1.10.1")
        restored.setAutomatic(false)
        #expect(!restored.hasScheduledCheck)
        restored.stop()
    }

    @Test func explicitCancellationAndOptOutDoNotPublishOrOverwriteCurrentResult() async throws {
        let domain = "Wickwatch.update-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let (pending, replies) = AsyncStream<Source.PendingReply>.makeStream()
        defer { replies.finish() }
        var requests = pending.makeAsyncIterator()
        let source = Source([.delayed(replies), .tag("v1.0.0"), .delayed(replies)])
        let model = GeneralSettingsModel(prefs: prefs, version: "1.0.0", applyAppearance: { _ in }, lookup: { try await source.fetch() })
        model.start()
        model.setAutomatic(true)
        let automatic = try #require(model.request)
        let firstReply = await requests.next()
        let cancelledAutomatic = try #require(firstReply)
        model.setAutomatic(false)
        #expect(automatic.isCancelled && !model.checking && !model.hasScheduledCheck && model.checkedAt == nil)
        model.checkNow()
        let replacement = try #require(model.request)
        await replacement.value
        // A transport can still deliver a response after cancellation.
        cancelledAutomatic.resume(returning: "v99.0.0")
        await automatic.value
        #expect(model.availableTag == nil && model.latestTag == "v1.0.0")
        let verifiedAt = try #require(model.checkedAt)
        model.checkNow()
        let manual = try #require(model.request)
        let lastReply = await requests.next()
        let cancelledManual = try #require(lastReply)
        model.cancelAndReschedule()
        cancelledManual.resume(returning: "v99.0.0")
        await manual.value
        #expect(manual.isCancelled && !model.checking && model.checkedAt == verifiedAt && !model.failed)
        #expect(model.latestTag == "v1.0.0")
        #expect(await source.calls == 3)
        model.stop()
    }
}

import Foundation
import SwiftUI
import AppKit
import WebKit

func patchTracksBothSidesAndHunkOffsets() {
    let lines = PatchParser.parse("@@ -18,2 +18,3 @@\n context\n-removed\n+added\n+another\n@@ -50 +80 @@\n-final\n+replacement\n\\ No newline at end of file")
    precondition(lines.count == 8)
    precondition(lines[0].old == nil && lines[0].new == nil)
    precondition(lines[1].old == 18 && lines[1].new == 18)
    precondition(lines[2].old == 19 && lines[2].new == nil)
    precondition(lines[3].old == nil && lines[3].new == 19)
    precondition(lines[4].new == 20)
    precondition(lines[6].old == 50 && lines[7].new == 80)
}
func emptyAndHeaderlessPatchesAreNotCommentable() {
    precondition(PatchParser.parse("").isEmpty)
    precondition(PatchParser.parse("+not a valid hunk").isEmpty)
}
func samePRNumberInDifferentRepositoriesHasDifferentIdentity() {
    let a = PullRequest(number: 1, repository: "a/repo", title: "A", author: "a", requested: false, files: [])
    let b = PullRequest(number: 1, repository: "b/repo", title: "B", author: "b", requested: false, files: [])
    precondition(a.id != b.id)
}
func draftPersistenceRetainsAccountCommitAndSide() throws {
    let draft = ReviewComment(pr: "owner/repo#1", account: "reviewer", commit: "sha", file: "File.swift", line: 17, side: "LEFT", body: "Keep this", posted: false)
    let restored = try JSONDecoder().decode(ReviewComment.self, from: JSONEncoder().encode(draft))
    precondition(restored.id == draft.id)
    precondition(restored.account == "reviewer" && restored.commit == "sha")
    precondition(restored.side == "LEFT" && restored.line == 17 && !restored.posted)
}

@main enum Verification {
    static func main() async throws {
        await stackPrefetchDoesNotCreateFontsWhileDiffDraws()
        try await privateDescriptionAttachmentsUseSignedURLs()
        try await stackPreloadingRollsWithoutBlockingAndRejectsLateResults()
        try indentationDetectionEditingAndPreferences()
        suggestionHighlightingPreservesSelectionAndCharacters()
        settingsPersistAndKeepRepositoryDefaultsScoped()
        descriptionDocumentEscapesUntrustedContent()
        try await ciLogsPreserveOutputGroupingAndCacheLifetime()
        try await postedCommentMutationsRespectOwnershipAndConfirmation()
        headerReviewDecisionOnlyShowsDecisions()
        fileFiltersCombinePathsAndExtensions()
        viewHistoryPreservesBackForwardAndBranches()
        await backgroundSyntaxMatchesSynchronousRendering()
        await repositoryRefreshCoordinatesCadenceAndScopes()
        try await repositoryBranchCacheRetainsAndRefreshes()
        try await latestDirectoryRefreshWins()
        connectionResetEvictsEveryDetailDomain()
        try await managementRejectsOldCommitAndAttemptResponses()
        try await managementRequiresConfirmedChangesAndExclusiveSubmission()
        await myPRDirectorySurvivesViewRecreation()
        syntaxRevisionPreservesSemanticsAndInvalidatesCopies()
        largeFileTreeRetainsOrderingAndCollapse()
        nativeRendererInvalidatesReplacedSource()
        try await commandsCancelTheirSubprocesses()
        try await boundedPagesNeverReportPartialSuccess()
        try await sessionRetentionClearsDetailsAndLocalWork()
        patchTracksBothSidesAndHunkOffsets()
        emptyAndHeaderlessPatchesAreNotCommentable()
        samePRNumberInDifferentRepositoriesHasDifferentIdentity()
        try draftPersistenceRetainsAccountCommitAndSide()
        try await validatesGitHubRequestsAndDecodesResponse()
        await translatesAuthenticationFailureWithoutLeakingToken()
        try recognizesGitHubRemotes()
        try await repositoryLocationsArePortable()
        try editorThemesLoadFromConfiguredFiles()
        try intelliJImportsConfiguredSchemeAndInheritance()
        try packagedResourcesResolveWithoutBuildDirectory()
        updaterDetectsUnfinishedWork()
        mermaidDetectsDiagramsAndEscapesRepositoryText()
        try browserSetupPreparesBothBrowsers()
        try await commandRunnerHandlesInputAndFailure()
        try await paginatesThreadsAndReplies()
        try graphErrorsRejectPartialSuccess()
        try await repliesAndResolutionUseConfirmedServerResults()
        await deniesResolutionWithoutPermission()
        try await paginatesSearchInFiftyResultRequests()
        try await searchChangesResetPageAndIncompleteResultsFail()
        inlineThreadsRespectDiffSidesAndOutdatedLocations()
        markdownPreservesCodeAndNestedDetails()
        markdownTablesPreserveEscapedPipesAndAlignment()
        markdownFormatsInlineTextAndRestrictsLinks()
        markdownHTMLImagesRenderSafely()
        markdownEmojiAliases()
        inlineCodeHasLargerFontAndBackground()
        markdownHandlesListsQuotesAndUnclosedFences()
        navigationHandlesBoundariesAndMissingSelection()
        try filtersNormalizeSetsAndRejectQueryInjection()
        filtersCombinePeopleAndStatuses()
        try filtersPersistPerRepositoryAndAccount()
        reviewerCompletionExcludesSelectedAndDuplicateUsers()
        try await reviewerSearchUsesRepositoryAndName()
        try await preloadsAllPeopleAndTeams()
        localDirectoryMatchesNamesAndTeamSlugs()
        authorSelectionReplacesWhileReviewersAccumulate()
        try await mixedReviewerSearchUnionsAndDeduplicates()
        try fileReviewProgressIsRevisionAndAccountScoped()
        fileTreeCollapsesDescendantsAndSortsFoldersFirst()
        try multilineCommentRangesPersistAndEncode()
        previewHighlightPreservesSourceAndMarkdownBlocks()
        editableBlocksRetainGitHubMarkdown()
        try ciModelsAndDescriptionDecode()
        try metricsPreserveCountsAndDayOnlyAges()
        try await metricsPaginationAndBatchDecoding()
        try await myPRsScopeAndPagination()
        try await managementMutationsRespectHeadAndBranches()
        try await managementCICachesAndReruns()
        await managementFailureRestoresInteraction()
        stackDescriptionsRequireExplicitMembership()
        graphiteCommentsRequireExplicitMembership()
        branchStacksRequireUnambiguousBranchRelationships()
        try stackBadgesAndHourlyAges()
        await stackDiscoveryPreservesNativeAndDescribedOrder()
        await ciCacheSurvivesTabRecreation()
        try await prRevisitsAndThreadTabsUseCaches()
        try await filteredListSearchAvoidsNetwork()
        prLinksRouteOnlyValidGitHubPullRequests()
        savedFilterMatchingIgnoresCaseAndOrder()
        descriptionInlineTextUsesAvailableWidth()
        fullFileHighlightContext()
        diagnosticRedaction()
        nativeDiffRecyclesRowsAndPreservesSelection()
        annotationHeightSurvivesReloadAndModeSwitch()
        commentNavigationHasBoundariesAndCrossesFiles()
        testFilesToggleAsAGroup()
        authorNamesAreSearchable()
        savedFiltersPersistEditsAndDeletion()
        await sourceContentsAreNotRetainedAcrossPRLoads()
        agentCommentsCopyOriginalMarkdown()
        outdatedThreadsUseUniqueSurvivingContext()
        try await cachedSidebarSearchWorksWithoutNetwork()
        let cached = CachedPR(number: 1234, title: "Fix meeting calendar", author: "Alice")
        precondition(CachedPR.matches(cached, text: "#1234"))
        precondition(CachedPR.matches(cached, text: "calendar FIX", authors: ["alice"]))
        precondition(CachedPR.matches(cached, text: "123"))
        precondition(CachedPR.matches(cached, text: "#23"))
        precondition(CachedPR.matches(cached, text: "meet"))
        precondition(CachedPR.matches(cached, text: ""))
        precondition(!CachedPR.matches(cached, text: "999"))
        precondition(!CachedPR.matches(cached, text: "Fix", authors: ["bob"]))
        print("PASS: 96 checks — patch mapping, unavailable patches, PR identity, draft persistence, API request/decoding, authentication errors, remote parsing, command input/failure, thread/reply pagination, GraphQL errors, reply/resolve mutations, permission denial, 50-result pages, search reset/error handling, inline thread anchoring, Markdown code/details/tables/links/lists, navigation boundaries, filter validation/query/persistence, reviewer completion/search, directory pagination/local matching, selection modes, user-team union")
    }
}

final class StubGitHub: URLProtocol {
    private static let failureLock = NSLock()
    nonisolated(unsafe) private static var blocked = false
    static var offline: Bool {
        get { failureLock.withLock { blocked } }
        set { failureLock.withLock { blocked = newValue } }
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        if Self.offline { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return }
        precondition(request.url?.host == "api.github.com")
        precondition(request.value(forHTTPHeaderField: "Authorization") == "Bearer fake-test-token")
        precondition(request.value(forHTTPHeaderField: "X-GitHub-Api-Version") == "2026-03-10")
        if request.url?.path.hasPrefix("/repos/lifecycle/repo/pulls/") == true {
            let body = request.url!.path.hasSuffix("/1") ? "{\"merged_at\":\"2026-11-30T10:00:00Z\"}" : "{\"merged_at\":null}"
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8)); client?.urlProtocolDidFinishLoading(self); return
        }
        if request.url?.path.hasPrefix("/repos/verification/loading/") == true {
            let body = request.url!.path.hasSuffix("/files") ? "[]" : request.url!.path.contains("/compare/") ? "{}" : #"{"number":7,"title":"Cached PR","user":{"login":"reviewer"},"head":{"sha":"head","ref":"branch"},"base":{"sha":"base","ref":"main"},"state":"open"}"#
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8)); client?.urlProtocolDidFinishLoading(self); return
        }
        let rejected = request.url?.path == "/reject"
        if request.url?.path == "/search/issues" {
            let parts = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!.queryItems!
            func value(_ name: String) -> String { parts.first { $0.name == name }!.value! }
            if value("q").contains("in:body") {
                let body = value("q").contains("101") ? "{\"items\":[{\"number\":102,\"body\":\"Stack: #101 (1/2), #102 (2/2)\"},{\"number\":7,\"body\":\"Related #101\"}]}" : "{\"items\":[]}"
                let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(body.utf8)); client?.urlProtocolDidFinishLoading(self); return
            }
            precondition(value("per_page") == "50" && value("sort") == "updated" && value("order") == "desc")
            let number = Int(value("page"))!
            let term = value("q")
            if term.hasPrefix("union-") {
                let id = term == "union-users" ? 2 : 3
                let items: [[String: Any]] = [["number": 1, "title": "Shared", "user": ["login": "alice"], "repository_url": "https://api.github.com/repos/owner/repo", "updated_at": "2026-11-22"], ["number": id, "title": "Unique", "user": ["login": "alice"], "repository_url": "https://api.github.com/repos/owner/repo", "updated_at": id == 2 ? "2026-11-23" : "2026-11-24"]]
                let data = try! JSONSerialization.data(withJSONObject: ["total_count": 2, "incomplete_results": false, "items": items])
                let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed); client?.urlProtocol(self, didLoad: data); client?.urlProtocolDidFinishLoading(self); return
            }
            let payload: [String: Any] = ["total_count": term.contains("author:") ? 1 : 590, "incomplete_results": term.contains("incomplete"), "items": [["number": number, "title": "Page \(number)", "user": ["login": "reviewer"], "repository_url": "https://api.github.com/repos/owner/repo"]]]
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: payload))
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        if request.url?.path.contains("/check-runs") == true || request.url?.path.hasSuffix("/statuses") == true {
            let body = request.url!.path.hasSuffix("/statuses") ? "[]" : "{\"total_count\":0,\"check_runs\":[]}"
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8)); client?.urlProtocolDidFinishLoading(self); return
        }
        if request.httpMethod == "GET" && (request.url?.path == "/repos/owner/repo" || request.url?.path == "/repos/owner/repo/pulls" || request.url?.path.hasPrefix("/repos/owner/repo/pulls/") == true && Int(request.url?.lastPathComponent ?? "") != nil) {
            let nodes = branchStackFixture()
            let data: Data
            if request.url?.path == "/repos/owner/repo" { data = Data(#"{"default_branch":"main"}"#.utf8) }
            else if request.url?.path == "/repos/owner/repo/pulls" {
                let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!.queryItems ?? []
                let head = query.first { $0.name == "head" }?.value?.replacingOccurrences(of: "owner:", with: "")
                let base = query.first { $0.name == "base" }?.value
                data = try! JSONEncoder().encode(nodes.filter { head == $0.head.ref || base == $0.base.ref })
            } else {
                let number = Int(request.url!.lastPathComponent)!
                data = try! JSONEncoder().encode(nodes.first { $0.number == number } ?? BranchFixture(number: number, head: .init(ref: "single", repo: .init(full_name: "owner/repo")), base: .init(ref: "main", repo: .init(full_name: "owner/repo"))))
            }
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data); client?.urlProtocolDidFinishLoading(self); return
        }
        if request.url?.path.hasPrefix("/repos/owner/repo/issues/") == true && request.url?.path.hasSuffix("/comments") == true {
            let comments: [[String: Any]] = request.url!.path.contains("/302/") ? [["body": graphiteFixture(), "updated_at": "2026-12-01T10:00:00Z"]] : []
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: comments)); client?.urlProtocolDidFinishLoading(self); return
        }
        if request.url?.path.hasSuffix("/stacks") == true {
            let native = request.url!.query?.contains("pull_request=101") == true
            let body = native ? "[{\"number\":42,\"pull_requests\":[{\"number\":101},{\"number\":102}]}]" : "[]"
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8)); client?.urlProtocolDidFinishLoading(self); return
        }
        if request.url?.path == "/graphql" {
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: graphResponse(request))
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        if request.url?.path == "/repos/verification/memory/contents/source.ex" {
            let payload: [String: String] = ["content": Data("def hello(), do: :world".utf8).base64EncodedString(), "encoding": "base64"]
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: payload))
            client?.urlProtocolDidFinishLoading(self); return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: rejected ? 401 : 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data((rejected ? "{}" : "{\"login\":\"reviewer\"}").utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
func stubClient() -> GitHubClient {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubGitHub.self]
    return GitHubClient(token: "fake-test-token", session: URLSession(configuration: configuration))
}
func validatesGitHubRequestsAndDecodesResponse() async throws {
    let api = stubClient()
    defer { api.session.invalidateAndCancel() }
    let user: APIUser = try await api.request("/user")
    precondition(user.login == "reviewer")
}
func translatesAuthenticationFailureWithoutLeakingToken() async {
    let api = stubClient()
    defer { api.session.invalidateAndCancel() }
    do {
        let _: APIUser = try await api.request("/reject")
        preconditionFailure("401 should fail")
    } catch {
        precondition(error.localizedDescription.contains("401"))
        precondition(!error.localizedDescription.contains("fake-test-token"))
    }
}

func recognizesGitHubRemotes() throws {
    let ssh = try LocalRepository.repositoryName("git@github.com:example/project.git")
    precondition(ssh == "example/project")
    let https = try LocalRepository.repositoryName("https://github.com/owner/repo.git")
    precondition(https == "owner/repo")
    let url = try LocalRepository.repositoryName("ssh://git@github.com/owner/repo.git")
    precondition(url == "owner/repo")
    do {
        _ = try LocalRepository.repositoryName("git@untrusted.example:owner/repo.git")
        preconditionFailure("Unsupported remote should fail")
    } catch {}
}
func commandRunnerHandlesInputAndFailure() async throws {
    let body = Data("draft with $() and newlines\nsecond line".utf8)
    let output = try await Commands.run("/bin/cat", [], input: body)
    precondition(output == body)
    do {
        _ = try await Commands.run("/usr/bin/git", ["rev-parse", "--verify", "refs/heads/does-not-exist"], directory: FileManager.default.temporaryDirectory.path)
        preconditionFailure("Invalid command should fail")
    } catch {}
}

func graphResponse(_ request: URLRequest) -> Data {
    var body = request.httpBody ?? Data()
    if body.isEmpty, let stream = request.httpBodyStream {
        stream.open(); defer { stream.close() }
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            body.append(contentsOf: buffer.prefix(count))
        }
    }
    let payload = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
    let query = payload["query"] as! String
    let variables = payload["variables"] as! [String: Any]
    let comment: [String: Any] = ["id": "comment", "author": NSNull(), "body": "A reply", "createdAt": "2026-11-24T12:00:00Z", "url": "https://github.com/owner/repo/pull/1#discussion", "diffHunk": "@@ -1 +1 @@\n-old\n+new"]
    func page(_ nodes: [[String: Any]], next: Bool) -> [String: Any] { ["nodes": nodes, "pageInfo": ["hasNextPage": next, "endCursor": next ? "cursor" as Any : NSNull()]] }
    let data: [String: Any]
    if query.contains("search(query:$query,type:ISSUE") {
        precondition(variables["query"] as? String == "repo:owner/repo is:pr is:open author:reviewer sort:updated-desc")
        let next = variables["after"] as? String == "cursor"
        let member: [String: Any] = [
            "number": next ? 12 : 11, "title": next ? "Draft PR" : "Ready PR", "state": "OPEN", "isDraft": next,
            "reviewDecision": next ? "REVIEW_REQUIRED" : "APPROVED", "headRefOid": "head",
            "comments": ["totalCount": 2], "reviewThreads": ["totalCount": 1, "nodes": [["isResolved": false]]],
            "commits": ["nodes": [["commit": ["statusCheckRollup": ["state": next ? "FAILURE" : "SUCCESS"]]]]]
        ]
        data = ["search": page([member], next: !next)]
    } else if query.contains("additions deletions createdAt") && variables["owner"] as? String == "metrics" {
        func record(_ number: Int) -> [String: Any] {
            ["number": number, "title": "PR \(number)", "author": ["login": "alice"], "additions": number * 100, "deletions": number * 10, "createdAt": "2026-11-01T12:00:00Z", "closedAt": NSNull()]
        }
        if query.contains("pullRequests(first:") {
            let next = variables["after"] is String
            data = ["repository": ["pullRequests": ["nodes": [record(next ? 2 : 1)], "pageInfo": ["hasNextPage": !next, "endCursor": next ? NSNull() : "next" as Any]]]]
        } else { data = ["repository": ["pr1": record(1), "pr2": record(2)]] }
    } else if query.contains("headRefOid") && query.contains("pr101:") || query.contains("headRefOid") && query.contains("pr201:") || query.contains("headRefOid") && query.contains("pr301:") || query.contains("headRefOid") && query.contains("pr401:") {
        let regex = try! NSRegularExpression(pattern: "pr([0-9]+):")
        let ns = query as NSString
        var members: [String: Any] = [:]
        for match in regex.matches(in: query, range: NSRange(location: 0, length: ns.length)) {
            let number = Int(ns.substring(with: match.range(at: 1)))!
            members["pr\(number)"] = ["number": number, "title": "Part \(number)", "state": "OPEN", "isDraft": number % 2 == 0, "reviewDecision": "APPROVED", "headRefOid": "sha-\(number)", "comments": ["totalCount": 2], "reviewThreads": ["totalCount": 1, "nodes": [["isResolved": false]]], "commits": ["nodes": [["commit": ["statusCheckRollup": ["state": "SUCCESS"]]]]]]
        }
        data = ["repository": members]
    } else if query.contains("assignableUsers") && variables["query"] == nil {
        let next = variables["after"] is String
        data = ["repository": ["assignableUsers": ["nodes": [["login": next ? "bob" : "alice", "name": next ? "Bob" : "Alice Example"]], "pageInfo": ["hasNextPage": !next, "endCursor": next ? NSNull() : "next" as Any]]]]
    } else if query.contains("organization: repositoryOwner(login:") {
        if variables["owner"] as? String == "personal-user" { return Data(#"{"data":{"organization":{}}}"#.utf8) }
        let next = variables["after"] is String
        data = ["organization": ["teams": ["nodes": [["slug": next ? "platform" : "engineers", "name": next ? "Platform" : "Engineers"]], "pageInfo": ["hasNextPage": !next, "endCursor": next ? NSNull() : "next" as Any]]]]
    } else if query.contains("assignableUsers") {
        precondition(variables["owner"] as? String == "owner" && variables["name"] as? String == "repo")
        precondition(variables["query"] as? String == "ali")
        data = ["repository": ["assignableUsers": ["nodes": [["login": "alice", "name": "Alice Example"], ["login": "alicia", "name": NSNull()]]]]]
    } else if query.contains("addPullRequestReviewThreadReply") {
        precondition(variables["id"] as? String == "thread")
        precondition(variables["body"] as? String == "Reply with \"quotes\"\nnext line")
        data = ["addPullRequestReviewThreadReply": ["comment": ["id": "posted-reply"]]]
    } else if query.contains("mutation") && query.contains("unresolveReviewThread") {
        precondition(variables["id"] as? String == "thread")
        data = ["unresolveReviewThread": ["thread": ["id": "thread", "isResolved": false]]]
    } else if query.contains("mutation") && query.contains("resolveReviewThread") {
        precondition(variables["id"] as? String == "thread", "Permission denial must prevent this mutation")
        data = ["resolveReviewThread": ["thread": ["id": "thread", "isResolved": true]]]
    } else if query.contains("viewerCanResolve") && !query.contains("reviewThreads") {
        let allowed = variables["id"] as? String != "forbidden"
        data = ["node": ["viewerCanReply": allowed, "viewerCanResolve": allowed, "viewerCanUnresolve": allowed, "pullRequest": ["number": 1, "repository": ["nameWithOwner": "owner/repo"]]]]
    } else if query.contains("reviewThreads") {
        if variables["after"] is String {
            data = ["repository": ["pullRequest": ["reviewThreads": page([], next: false)]]]
        } else {
            let thread: [String: Any] = ["id": "thread", "path": "removed.swift", "line": NSNull(), "originalLine": 19, "diffSide": "LEFT", "isResolved": true, "isOutdated": true, "viewerCanReply": false, "viewerCanResolve": false, "viewerCanUnresolve": true, "comments": page([comment], next: true)]
            data = ["repository": ["pullRequest": ["reviewThreads": page([thread], next: true)]]]
        }
    } else { data = ["node": ["comments": page([comment.merging(["id": "reply"]) { _, new in new }], next: false)]] }
    return try! JSONSerialization.data(withJSONObject: ["data": data])
}
@MainActor func paginatesThreadsAndReplies() async throws {
    let api = stubClient()
    defer { api.session.invalidateAndCancel() }
    let threads = try await api.reviewThreads(repository: "owner/repo", number: 1)
    precondition(threads.count == 1)
    precondition(threads[0].comments.nodes.count == 2)
    precondition(threads[0].comments.nodes[1].id == "reply")
    precondition(threads[0].comments.nodes[0].author == nil)
    precondition(threads[0].line == nil && threads[0].originalLine == 19)
    precondition(threads[0].isResolved && threads[0].isOutdated)
    precondition(!threads[0].viewerCanReply && threads[0].viewerCanUnresolve)
}
func graphErrorsRejectPartialSuccess() throws {
    let data = Data("{\"data\":{\"login\":\"reviewer\"},\"errors\":[{\"message\":\"Forbidden\"}]}".utf8)
    let response = try JSONDecoder().decode(GraphEnvelope<APIUser>.self, from: data)
    do { _ = try response.value(); preconditionFailure("Partial GraphQL errors must fail") }
    catch { precondition(error.localizedDescription == "Forbidden") }
}

@MainActor func repliesAndResolutionUseConfirmedServerResults() async throws {
    let api = stubClient()
    defer { api.session.invalidateAndCancel() }
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false); store.demo = false; store.login = "reviewer"
    let pr = PullRequest(number: 1, repository: "owner/repo", title: "Test", author: "author", requested: false, files: [])
    let thread = try await api.reviewThreads(repository: "owner/repo", number: 1)[0]
    try await store.reply("Reply with \"quotes\"\nnext line", thread: thread, pr: pr)
    precondition(store.activity == "Reply posted to GitHub." && !store.posting)
    await store.setResolved(true, thread: thread, pr: pr)
    precondition(store.activity == "Conversation resolved on GitHub." && store.error == nil && !store.posting)
    await store.setResolved(false, thread: thread, pr: pr)
    precondition(store.activity == "Conversation reopened on GitHub." && store.error == nil && !store.posting)
}
@MainActor func deniesResolutionWithoutPermission() async {
    let api = stubClient()
    defer { api.session.invalidateAndCancel() }
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false); store.demo = false; store.login = "reviewer"
    let pr = PullRequest(number: 1, repository: "owner/repo", title: "Test", author: "author", requested: false, files: [])
    let thread = ReviewThread(id: "forbidden", path: "file", line: 1, originalLine: 1, diffSide: "RIGHT", isResolved: false, isOutdated: false, viewerCanReply: false, viewerCanResolve: false, viewerCanUnresolve: false, comments: .init(nodes: [], pageInfo: .init(hasNextPage: false, endCursor: nil)))
    await store.setResolved(true, thread: thread, pr: pr)
    precondition(store.error == "GitHub does not allow this conversation action.")
    precondition(!store.posting)
}

@MainActor func paginatesSearchInFiftyResultRequests() async throws {
    let api = stubClient(); defer { api.session.invalidateAndCancel() }
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false); store.demo = false; store.login = "reviewer"; store.repositories = ["owner/repo"]
    await store.refresh(section: "Repositories", repository: "owner/repo")
    precondition(store.page == 1 && store.totalResults == 590 && store.canNextPage)
    precondition(store.pulls.first?.number == 1)
    await store.refresh(section: "Repositories", repository: "owner/repo", page: 2)
    precondition(store.page == 2 && store.pulls.count == 1 && store.pulls.first?.number == 2)
    do { _ = try await api.search("is:pr", page: 21); preconditionFailure("Page 21 must fail before networking") } catch {}
}
@MainActor func searchChangesResetPageAndIncompleteResultsFail() async throws {
    let api = stubClient(); defer { api.session.invalidateAndCancel() }
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false); store.demo = false; store.login = "reviewer"; store.repositories = ["owner/repo"]
    await store.refresh(section: "Repositories", repository: "owner/repo", page: 2)
    await store.refresh(section: "Repositories", repository: "owner/repo", searchText: "author:reviewer")
    precondition(store.page == 1 && store.totalResults == 1 && !store.canNextPage)
    precondition(store.activeSearchText == "author:reviewer")
    await store.refresh(section: "Repositories", repository: "owner/repo", searchText: "incomplete", page: 2)
    precondition(store.error != nil && store.page == 1 && store.totalResults == 1 && !store.busy)
}

func inlineThreadsRespectDiffSidesAndOutdatedLocations() {
    let file = ChangedFile(id: "File.swift", lines: PatchParser.parse("@@ -10,2 +10,2 @@\n-old\n+new\n context"))
    func thread(side: String, line: Int?, outdated: Bool = false, path: String = "File.swift") -> ReviewThread {
        ReviewThread(id: "thread", path: path, line: line, originalLine: 10, diffSide: side, isResolved: false, isOutdated: outdated, viewerCanReply: true, viewerCanResolve: true, viewerCanUnresolve: false, comments: .init(nodes: [], pageInfo: .init(hasNextPage: false, endCursor: nil)))
    }
    precondition(InlineThreadLayout.anchor(thread(side: "LEFT", line: 10), in: file) == 1)
    precondition(InlineThreadLayout.anchor(thread(side: "RIGHT", line: 10), in: file) == 2)
    precondition(InlineThreadLayout.anchor(thread(side: "RIGHT", line: 11), in: file) == 3)
    precondition(InlineThreadLayout.anchor(thread(side: "RIGHT", line: 10, outdated: true), in: file) == nil)
    precondition(InlineThreadLayout.anchor(thread(side: "RIGHT", line: nil), in: file) == nil)
    precondition(InlineThreadLayout.anchor(thread(side: "RIGHT", line: 10, path: "Other.swift"), in: file) == nil)
    precondition(InlineThreadLayout.anchor(thread(side: "RIGHT", line: 999), in: file) == nil)
}

func markdownPreservesCodeAndNestedDetails() {
    let blocks = CommentMarkdown.parse("<!-- hidden marker -->\n# Heading\n<details><summary>Explanation</summary>\nParagraph\n<details open><summary>Nested</summary>\n```swift\n<details>literal</details>\nlet value = 1\n```\n</details>\n</details>")
    precondition(blocks.count == 2)
    precondition(blocks[0] == .heading(1, "Heading"))
    guard case .details(let title, let children, let open) = blocks[1] else { preconditionFailure("Expected details") }
    precondition(title == "Explanation" && !open && children.count == 2)
    guard case .details(let nestedTitle, let nested, let nestedOpen) = children[1] else { preconditionFailure("Expected nested details") }
    precondition(nestedTitle == "Nested" && nestedOpen)
    precondition(nested == [.code("swift", "<details>literal</details>\nlet value = 1")])
}
func markdownTablesPreserveEscapedPipesAndAlignment() {
    let blocks = CommentMarkdown.parse("| Name | Value |\n| :--- | ---: |\n| a\\|b | `x|y` |")
    guard case .table(let headers, let rows, let alignments) = blocks.first else { preconditionFailure("Expected table") }
    precondition(headers == ["Name", "Value"] && alignments == [":---", "---:"])
    precondition(rows == [["a|b", "`x|y`"]])
}
func markdownFormatsInlineTextAndRestrictsLinks() {
    let text = CommentMarkdown.inline("**Bold** and `code` [safe](https://github.com) [unsafe](file:///private/example)")
    precondition(String(text.characters) == "Bold and code safe unsafe")
    precondition(text.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
    precondition(text.runs.contains { $0.link?.host == "github.com" })
    precondition(!text.runs.contains { $0.link?.scheme == "file" })
}
func markdownHandlesListsQuotesAndUnclosedFences() {
    let blocks = CommentMarkdown.parse("- [x] Done\n- [ ] Pending\n1. First\n> quoted\n> again\n```\nunterminated")
    precondition(blocks == [.item("☑", "Done"), .item("☐", "Pending"), .item("1.", "First"), .quote("quoted\nagain"), .code("", "unterminated")])
}

func navigationHandlesBoundariesAndMissingSelection() {
    let ids = ["first", "middle", "last"]
    precondition(ListNavigation.destination(in: ids, selected: "first", direction: -1) == "first")
    precondition(ListNavigation.destination(in: ids, selected: "last", direction: 1) == "last")
    precondition(ListNavigation.destination(in: ids, selected: "middle", direction: 1) == "last")
    precondition(ListNavigation.destination(in: ids, selected: "middle", direction: -1) == "first")
    precondition(ListNavigation.destination(in: ids, selected: nil, direction: 1) == "first")
    precondition(ListNavigation.destination(in: ids, selected: "removed", direction: -1) == "last")
    precondition(ListNavigation.destination(in: [String](), selected: nil, direction: 1) == nil)
}

func filtersNormalizeSetsAndRejectQueryInjection() throws {
    let names = try PRFilters.usernames("@Alice, bob ALICE;@me", login: "Reviewer", authors: true)
    precondition(names == ["alice", "bob", "reviewer"])
    do { _ = try PRFilters.usernames("bob is:closed", login: "me", authors: true); preconditionFailure("Invalid username must fail") } catch {}
    let bot = try PRFilters.usernames("app/dependabot", login: "me", authors: true)
    precondition(bot == ["app/dependabot"])
}
func filtersCombinePeopleAndStatuses() {
    var filters = PRFilters(); filters.authors = ["alice", "bob"]; filters.reviewers = ["carol", "dave"]
    filters.lifecycle = .merged; filters.draft = .ready; filters.review = .approved; filters.checks = .success
    let query = filters.query(section: "Repositories", repository: "owner/repo", login: "reviewer", text: "fix")
    precondition(query == "is:pr is:merged repo:owner/repo author:alice author:bob review-requested:carol review-requested:dave draft:false review:approved status:success fix")
    precondition(CachedPR.matches(CachedPR(number: 1, title: "A", author: "alice"), text: "", authors: filters.authors))
    precondition(CachedPR.matches(CachedPR(number: 2, title: "B", author: "bob"), text: "", authors: filters.authors))
    precondition(!CachedPR.matches(CachedPR(number: 3, title: "C", author: "carol"), text: "", authors: filters.authors))
    precondition(!query.contains("is:open"))
    let requested = filters.query(section: "Awaiting review", repository: "owner/repo", login: "reviewer", text: "")
    precondition(!requested.contains("review-requested:reviewer"))
    filters.reviewers = []; filters.lifecycle = .closed; filters.review = .changes; filters.checks = .failure
    let closed = filters.query(section: "Awaiting review", repository: "owner/repo", login: "reviewer", text: "")
    precondition(closed.contains("is:closed is:unmerged") && closed.contains("review-requested:reviewer") && closed.contains("review:changes_requested status:failure"))
    filters.lifecycle = .any; filters.draft = .draft; filters.review = .none; filters.checks = .pending
    let any = filters.query(section: "Repositories", repository: "owner/repo", login: "reviewer", text: "")
    precondition(!any.contains("is:open") && !any.contains("is:closed") && any.contains("draft:true review:none status:pending"))
}
func filtersPersistPerRepositoryAndAccount() throws {
    let name = "PRViewer.Verify." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let prefs = FilterPreferences(defaults: defaults)
    var filters = PRFilters(); filters.authors = ["alice", "bob"]; filters.reviewers = ["carol", "dave"]; filters.checks = .failure; filters.lifecycle = .any
    prefs.save(filters, account: "Reviewer", repository: "Owner/Repo")
    precondition(prefs.load(account: "reviewer", repository: "owner/repo") == filters)
    precondition(prefs.load(account: "reviewer", repository: "owner/other") == PRFilters())
    precondition(prefs.load(account: "other", repository: "owner/repo") == PRFilters())
    prefs.saveActiveSetID("team-set", account: "Reviewer", repository: "Owner/Repo")
    precondition(prefs.activeSetID(account: "reviewer", repository: "owner/repo") == "team-set")
    precondition(prefs.activeSetID(account: "other", repository: "owner/repo") == nil)
    prefs.saveActiveSetID(nil, account: "reviewer", repository: "owner/repo")
    precondition(prefs.activeSetID(account: "reviewer", repository: "owner/repo") == nil)
    let decoded = try JSONDecoder().decode(PRFilters.self, from: JSONEncoder().encode(filters))
    precondition(decoded == filters)
}

func reviewerCompletionExcludesSelectedAndDuplicateUsers() {
    let users = [ReviewerSuggestion(login: "Alice", name: "Alice Example"), .init(login: "bob", name: nil), .init(login: "BOB", name: "Bob")]
    let matches = ReviewerCompletion.matches(users, excluding: ["ALICE"])
    precondition(matches.count == 1 && matches[0].login == "bob")
    precondition(ReviewerCompletion.adding("alice", to: ["Alice"]) == ["Alice"])
    precondition(ReviewerCompletion.adding("bob", to: ["alice"]) == ["alice", "bob"])
}
@MainActor func reviewerSearchUsesRepositoryAndName() async throws {
    let api = stubClient(); defer { api.session.invalidateAndCancel() }
    let users = try await api.reviewerSuggestions(repository: "owner/repo", query: "ali")
    precondition(users.map(\.login) == ["alice", "alicia"])
    precondition(users[0].name == "Alice Example" && users[1].name == nil)
}

@MainActor func preloadsAllPeopleAndTeams() async throws {
    let api = stubClient(); defer { api.session.invalidateAndCancel() }
    let people = try await api.allPeople(repository: "owner/repo")
    let teams = try await api.allTeams(owner: "owner")
    precondition(people.map(\.login) == ["alice", "bob"])
    precondition(teams.map(\.login) == ["owner/engineers", "owner/platform"])
    let cached = try JSONDecoder().decode(DirectorySnapshot.self, from: JSONEncoder().encode(DirectorySnapshot(people: people, teams: teams)))
    precondition(cached.people == people && cached.teams == teams)
}
func localDirectoryMatchesNamesAndTeamSlugs() {
    let entries = [ReviewerSuggestion(login: "alice", name: "Alice Example"), .init(login: "owner/platform", name: "Platform")]
    precondition(DirectorySearch.matches(entries, query: "example", selected: [], teams: false).map(\.login) == ["alice"])
    precondition(DirectorySearch.matches(entries, query: "platform", selected: [], teams: true).map(\.login) == ["owner/platform"])
    precondition(DirectorySearch.matches(entries, query: "core", selected: [], teams: false).isEmpty)
    precondition(DirectorySearch.matches(entries, query: "alice", selected: ["ALICE"], teams: true).isEmpty)
}
func authorSelectionReplacesWhileReviewersAccumulate() {
    precondition(ReviewerCompletion.selecting("bob", in: ["alice"], multiple: false) == ["bob"])
    precondition(ReviewerCompletion.selecting("owner/platform", in: ["alice"], multiple: true) == ["alice", "owner/platform"])
}
func mixedReviewerSearchUnionsAndDeduplicates() async throws {
    var filters = PRFilters(); filters.reviewers = ["alice", "owner/platform"]
    let queries = filters.queries(section: "Repositories", repository: "owner/repo", login: "me", text: "")
    precondition(queries.count == 2 && queries[0].contains("review-requested:alice") && !queries[0].contains("team-review-requested"))
    precondition(queries[1].contains("team-review-requested:owner/platform") && !queries[1].contains("review-requested:alice"))
    let api = stubClient(); defer { api.session.invalidateAndCancel() }
    let result = try await api.searchAny(["union-users", "union-teams"], page: 1)
    precondition(result.items.map(\.number) == [3, 2, 1] && result.total_count == 3 && !result.estimated)
}

func fileTreeCollapsesDescendantsAndSortsFoldersFirst() {
    let unsorted = ["src/z.ex", "src/nested/file10.ex", "root.ex", "src/nested/file2.ex", "src/a.ex"]
    let visible = FileTreeEntry.rows(paths: unsorted, collapsed: []).filter { !$0.folder }.map(\.id)
    precondition(visible == ["src/nested/file2.ex", "src/nested/file10.ex", "src/a.ex", "src/z.ex", "root.ex"])
    for pair in zip(visible, visible.dropFirst()) {
        precondition(ListNavigation.destination(in: visible, selected: pair.0, direction: 1) == pair.1)
        precondition(ListNavigation.destination(in: visible, selected: pair.1, direction: -1) == pair.0)
    }
    let collapsed = FileTreeEntry.rows(paths: unsorted, collapsed: ["src/nested"]).filter { !$0.folder }.map(\.id)
    precondition(ListNavigation.destination(in: collapsed, selected: "src/a.ex", direction: -1) == "src/a.ex")

    let paths = ["z.swift", "Sources/B/b.swift", "Sources/a.swift", "Tests/test.swift"]
    let rows = FileTreeEntry.rows(paths: paths, collapsed: ["Sources/B"])
    precondition(rows.map(\.id) == ["Sources", "Sources/B", "Sources/a.swift", "Tests", "Tests/test.swift", "z.swift"])
    precondition(rows[1].folder && rows[1].depth == 1)
    precondition(FileTreeEntry.rows(paths: paths, collapsed: ["Sources"]).map(\.id) == ["Sources", "Tests", "Tests/test.swift", "z.swift"])
    precondition(FileTreeEntry.rows(paths: [], collapsed: []).isEmpty)
}
func fileReviewProgressIsRevisionAndAccountScoped() throws {
    var progress = FileReviewProgress()
    var pr = fixtures[0]
    let key = FileReviewProgress.key(account: "alice", pr: pr)
    progress.set("Sources/a.swift", reviewed: true, key: key)
    let restored = try JSONDecoder().decode(FileReviewProgress.self, from: JSONEncoder().encode(progress))
    precondition(restored.contains("Sources/a.swift", key: key))
    precondition(!restored.contains("Sources/a.swift", key: FileReviewProgress.key(account: "bob", pr: pr)))
    pr.head = "new-commit"
    precondition(!restored.contains("Sources/a.swift", key: FileReviewProgress.key(account: "alice", pr: pr)))
    progress.set("Sources/a.swift", reviewed: false, key: key)
    precondition(!progress.contains("Sources/a.swift", key: key))
}

func multilineCommentRangesPersistAndEncode() throws {
    let file = ChangedFile(id: "file.swift", lines: [
        DiffLine(id: 0, old: nil, new: nil, text: "@@", kind: .header),
        DiffLine(id: 1, old: 10, new: 10, text: "a", kind: .context),
        DiffLine(id: 2, old: nil, new: 11, text: "b", kind: .added),
        DiffLine(id: 3, old: 11, new: 12, text: "c", kind: .context),
        DiffLine(id: 4, old: nil, new: nil, text: "@@", kind: .header),
        DiffLine(id: 5, old: 20, new: 21, text: "d", kind: .context)])
    precondition(LineRange.selection(file: file, from: 3, to: 1, side: "RIGHT") == LineRange(start: 10, end: 12))
    precondition(LineRange.selection(file: file, from: 1, to: 3, side: "LEFT") == LineRange(start: 10, end: 11))
    precondition(LineRange.selection(file: file, from: 1, to: 5, side: "RIGHT") == nil)
    let draft = ReviewComment(pr: "a/b#1", account: "me", commit: "sha", file: "file.swift", line: 12, startLine: 10, side: "RIGHT", body: "range", posted: false)
    let restored = try JSONDecoder().decode(ReviewComment.self, from: JSONEncoder().encode(draft))
    precondition(restored.startLine == 10 && restored.apiPayload["start_line"] as? Int == 10 && restored.apiPayload["start_side"] as? String == "RIGHT")
    var single = draft; single.startLine = nil
    precondition(single.apiPayload["start_line"] == nil)
}

@MainActor func previewHighlightPreservesSourceAndMarkdownBlocks() {
    let source = "let answer = 42\n// comment\nlet name = \"hello\""
    let result = CodeGem.code(source, language: "swift")
    precondition(String(result.characters) == source)
    precondition(result.runs.count > 3)
    let blocks = CommentMarkdown.parse("**bold** and _italic_\n\n> quoted text\n\n```swift\n" + source + "\n```")
    precondition(blocks.contains { if case .quote(let text) = $0 { return text == "quoted text" }; return false })
    precondition(blocks.contains { if case .code(let language, let text) = $0 { return language == "swift" && text == source }; return false })
}

func editableBlocksRetainGitHubMarkdown() {
    let source = "**Bold**\n\n```swift\nlet a = 1\nlet b = 2\n```\nAfter"
    let blocks = CommentDocument.parse(source)
    precondition(blocks.count == 3 && blocks[1].language == "swift")
    precondition(blocks[1].text == "let a = 1\nlet b = 2")
    precondition(CommentDocument.markdown(blocks) == source)
    let unfinished = CommentDocument.parse("```")
    precondition(unfinished.first?.language == "" && unfinished.last?.language == nil)
    let suggestion = CommentDocument.parse("```suggestion\nreplacement\n```")
    precondition(suggestion.first?.language == "suggestion" && suggestion.first?.text == "replacement")
}

func ciModelsAndDescriptionDecode() throws {
    let json = #"{"number":1,"title":"PR","body":"**Description**","user":{"login":"alice"},"head":{"sha":"sha","ref":"feature"},"base":{"sha":"base","ref":"main"},"state":"open"}"#
    let pr = try JSONDecoder().decode(APIPull.self, from: Data(json.utf8))
    precondition(pr.body == "**Description**")
    let statuses = [
        APICommitStatus(id: 1, context: "build", state: "pending", description: nil, target_url: nil, updated_at: "2026-01-01"),
        APICommitStatus(id: 2, context: "build", state: "success", description: "done", target_url: "https://github.com/owner/repo/actions/runs/1", updated_at: "2026-01-02")]
    let latest = CICheck.statuses(statuses)
    precondition(latest.count == 1 && latest[0].passed && !latest[0].pending)
    let run = APICheckRun(id: 3, name: "test", status: "completed", conclusion: "failure", html_url: "https://github.com/owner/repo/actions/runs/2", details_url: nil, started_at: nil, completed_at: nil, app: .init(name: "GitHub Actions", slug: "github-actions"), output: .init(title: "Failed", summary: "summary", text: "details"))
    let check = CICheck.run(run)
    precondition(check.failed && !check.passed && check.provider == "GitHub Actions")
    precondition(check.summary == "Failed\n\nsummary" && check.details == "details" && check.url == run.html_url)
}

@MainActor func fullFileHighlightContext() {
    let source = "defmodule Prompt do\n  @prompt \"\"\"\nOnly use source_ids when facts return true\nmore prose\n  \"\"\"\n  def run(), do: true\nend"
    let prose = "Only use source_ids when facts return true"
    let file = ChangedFile(id: "prompt.ex", lines: [
        DiffLine(id: 10, old: 3, new: nil, text: prose, kind: .removed),
        DiffLine(id: 20, old: nil, new: 3, text: prose, kind: .added),
        DiffLine(id: 30, old: 6, new: 6, text: "  def run(), do: true", kind: .context)], oldSource: source, newSource: source)
    for side in ["LEFT", "RIGHT"] {
        let result = CodeGem.highlighted(file, side: side)
        let row = result[side == "LEFT" ? 10 : 20]!
        precondition(String(row.characters) == prose && row.runs.count == 1)
        precondition(result[30]!.runs.count > 1)
    }
}

func diagnosticRedaction() {
    let result = Diagnostics.redact("Authorization: Bearer abc123 ghp_private123 github_pat_private123 access_token=secret123 " + NSHomeDirectory() + "/repo")
    precondition(!result.contains("abc123") && !result.contains("private123") && !result.contains("secret123"))
    precondition(!result.contains(NSHomeDirectory()) && result.contains("~/repo"))
}

@MainActor func cachedSidebarSearchWorksWithoutNetwork() async throws {
    let api = stubClient()
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false)
    store.demo = false; store.login = "cache-verification"
    let repo = "verification/cache-search"
    let key = "quickPRs.v1." + store.account.lowercased() + ":" + repo
    let items = (33000...33060).map { CachedPR(number: $0, title: "Partial calendar title", author: "alice") }
    UserDefaults.standard.set(try JSONEncoder().encode(items), forKey: key)
    defer { UserDefaults.standard.removeObject(forKey: key) }
    // The stub cannot return a PR list: persisted results must remain usable on failure.
    await store.preloadPRs(repo)
    api.session.invalidateAndCancel()
    precondition(store.applyCachedSearch(section: "Repositories", repository: repo, text: "33"))
    precondition(store.totalResults == 61 && store.pulls.count == 50)
    precondition(store.applyCachedSearch(section: "Repositories", repository: repo, text: "#3306"))
    precondition(store.totalResults == 1 && store.pulls[0].number == 33060)
    precondition(store.applyCachedSearch(section: "Repositories", repository: repo, text: "calend"))
    precondition(store.totalResults == 61)
    precondition(store.applyCachedSearch(section: "Repositories", repository: repo, text: "", requestedPage: 2))
    precondition(store.page == 2 && store.pulls.count == 11)
    store.localRepository = LocalRepository(path: "/tmp/verification", name: repo)
    precondition(store.applyCachedSearch(section: "All pull requests", repository: repo, text: "calend"))
    precondition(store.totalResults == 61)
    store.filters.reviewers = ["bob"]
    precondition(!store.applyCachedSearch(section: "Repositories", repository: repo, text: "33"))
}

func agentCommentsCopyOriginalMarkdown() {
    func comment(_ login: String?) -> ThreadComment {
        ThreadComment(id: "comment", author: login.map { APIUser(login: $0) }, body: "**Fix this**\n```suggestion\nupdated()\n```", createdAt: "", url: "https://github.com/a/b/pull/1#discussion_r1", diffHunk: "")
    }
    for login in ["claude[bot]", "claude", "claude-code[bot]", "coderabbitai", "coderabbitai[bot]", "example-workflow-bot", "example-workflow-bot[bot]", "build-helper[bot]"] {
        let value = comment(login)
        precondition(value.isAgentComment)
        let report = value.agentCopy(repository: "a/b", number: 1, location: "file.ex • modified line 9")
        precondition(report.contains(value.body) && report.contains(value.url) && report.contains("file.ex") && report.contains("a/b#1"))
    }
    precondition(!comment("alice").isAgentComment && !comment("claude-fan").isAgentComment && !comment(nil).isAgentComment)
}

func outdatedThreadsUseUniqueSurvivingContext() {
    let comment = ThreadComment(id: "c", author: nil, body: "old comment", createdAt: "", url: "", diffHunk: "@@ -0,0 +1,4 @@\n+panel unique\n+stable context\n+old value\n+old target")
    let thread = ReviewThread(id: "t", path: "file.json", line: nil, originalLine: 4, diffSide: "RIGHT", isResolved: false, isOutdated: true, viewerCanReply: false, viewerCanResolve: false, viewerCanUnresolve: false, comments: .init(nodes: [comment], pageInfo: .init(hasNextPage: false, endCursor: nil)))
    let source = "new prefix\npanel unique\nstable context\nnew value\nnew target"
    let lines = source.components(separatedBy: "\n").enumerated().map { DiffLine(id: $0.offset, old: nil, new: $0.offset + 1, text: $0.element, kind: .added) }
    let file = ChangedFile(id: "file.json", lines: lines, newSource: source)
    precondition(InlineThreadLayout.anchor(thread, in: file) == 2)
    let ambiguous = ChangedFile(id: "file.json", lines: lines, newSource: source + "\npanel unique\nstable context")
    precondition(InlineThreadLayout.anchor(thread, in: ambiguous) == nil)
}

@MainActor func nativeDiffRecyclesRowsAndPreservesSelection() {
    _ = NSApplication.shared
    let text = String(repeating: "x", count: 240)
    let lines = (1...2200).map { DiffLine(id: $0, old: $0, new: $0, text: text, kind: .context) }
    let file = ChangedFile(id: "benchmark.json", lines: lines)
    let owner = VirtualDiffView.Coordinator(), container = DiffScrollContainer()
    container.frame = NSRect(x: 0, y: 0, width: 1200, height: 800)
    owner.container = container; container.table.owner = owner
    container.table.delegate = owner; container.table.dataSource = owner
    var target: CommentTarget?
    func view(_ unified: Bool, head: String = "head") -> VirtualDiffView {
        VirtualDiffView(file: file, unified: unified, annotations: [:], outside: nil, fileRevision: head, revision: "same", comment: { target = $0 })
    }
    owner.update(view(false)); container.layoutSubtreeIfNeeded()
    var visible = 0
    container.table.enumerateAvailableRowViews { _, _ in visible += 1 }
    precondition(owner.rows.count == 2200 && visible > 0 && visible < 100)
    owner.scroll(side: 1, value: 120)
    precondition(owner.offsets[1] == 120)
    owner.update(view(true)); owner.scroll(side: 0, value: 75)
    owner.update(view(false)); precondition(owner.offsets[1] == 120)
    owner.update(view(true)); precondition(owner.offsets[0] == 75)
    owner.range = LineRange(start: 2, end: 5); owner.didDrag = false; owner.clickedAdd = false
    owner.end(); precondition(target == nil)
    owner.range = LineRange(start: 2, end: 5); owner.didDrag = true; owner.dragSide = "RIGHT"
    owner.end(); precondition(target?.line == 5 && target?.startLine == 2)
    owner.update(view(false, head: "new-head")); precondition(owner.offsets == [0, 0])
    let cell = NativeCodeCell(); cell.owner = owner; cell.line = lines[8]
    precondition(cell.accessibilityPerformPress() && target?.line == 9)
    owner.update(VirtualDiffView(file: file, unified: true, annotations: [100: AnyView(Text("Earlier comment")), 900: AnyView(Text("Target comment"))], outside: nil, fileRevision: "new-head", revision: "navigation", navigationID: "jump", navigationRow: 900, navigationStartRow: 898, comment: { _ in }))
    container.layoutSubtreeIfNeeded()
    owner.alignNavigationToTop()
    guard let topRow = owner.navigationTopRow, case .code(let topLine) = owner.rows[topRow] else { preconditionFailure("Expected code-line target") }
    precondition(topLine.id == 898)
    precondition(abs(container.table.visibleRect.minY - container.table.rect(ofRow: topRow).minY) < 1)
    owner.measured(700, row: 100)
    precondition(abs(container.table.visibleRect.minY - container.table.rect(ofRow: topRow).minY) < 1)

}
func sourceContentsAreNotRetainedAcrossPRLoads() async {
    let api = stubClient()
    let first = await api.source(repository: "verification/memory", commit: "immutable-sha", path: "source.ex", local: nil)
    precondition(first == "def hello(), do: :world")
    api.session.invalidateAndCancel()
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [OfflineProtocol.self]
    let offline = GitHubClient(token: "fake-test-token", session: URLSession(configuration: configuration))
    defer { offline.session.invalidateAndCancel() }
    let cached = await offline.source(repository: "verification/memory", commit: "immutable-sha", path: "source.ex", local: nil)
    precondition(cached == nil)
    let other = await offline.source(repository: "verification/memory", commit: "different-sha", path: "source.ex", local: nil)
    precondition(other == nil)
}

final class OfflineProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
    override func stopLoading() {}
}

func markdownHTMLImagesRenderSafely() {
    let input = #"<picture><source srcset="other.svg"><img src="https://storage.googleapis.com/coderabbit_public_assets/review-comment-icons-v1/amber-16.svg" width="16" height="16" align="absmiddle" alt="Severity"></picture> **Minor** · Data Integrity"#
    let parsed = CommentMarkdown.htmlImages(input)
    precondition(parsed.images.count == 1)
    precondition(parsed.images[0].width == 16 && parsed.images[0].height == 16)
    precondition(parsed.images[0].alt == "Severity")
    precondition(parsed.text == "**Minor** · Data Integrity")
    precondition(CommentMarkdown.htmlImages("**<img src=\"https://example.com/a.svg\"> Minor**").text == "**Minor**")
    precondition(CommentMarkdown.htmlImages("<img src='file:///etc/passwd'><img src='javascript:alert(1)'>").images.isEmpty)
    let unquoted = CommentMarkdown.htmlImages("<IMG SRC=https://example.com/a.png WIDTH=9000 HEIGHT=6000>")
    precondition(unquoted.images.first?.width == 600 && unquoted.images.first?.height == 400)
    precondition(CommentMarkdown.parse("```html\n" + input + "\n```") == [.code("html", input)])
}

func markdownEmojiAliases() {
    precondition(CommentEmoji.expand(":owl: :+1: :tada:") == "🦉 👍 🎉")
    precondition(CommentEmoji.expand("`:owl:` ``:tada:`` :unknown_emoji:") == "`:owl:` ``:tada:`` :unknown_emoji:")
    precondition(CommentEmoji.expand("[owl :owl:](https://example.com/:owl:)") == "[owl 🦉](https://example.com/:owl:)")
    precondition(CommentMarkdown.parse("```text\n:owl:\n```") == [.code("text", ":owl:")])
}

@MainActor func inlineCodeHasLargerFontAndBackground() {
    let text = CommentInlineText.attributed("Plain `code` **bold** [link](https://github.com)")
    let ns = text.string as NSString
    let code = text.attributes(at: ns.range(of: "code").location, effectiveRange: nil)
    precondition((code[.font] as? NSFont)?.pointSize == 15)
    precondition(code[NSAttributedString.Key("PRViewerInlineCode")] as? Bool == true)
    let plain = text.attributes(at: 0, effectiveRange: nil)
    precondition((plain[.font] as? NSFont)?.pointSize == 13)
    precondition(plain[NSAttributedString.Key("PRViewerInlineCode")] == nil)
    precondition(text.attribute(.link, at: ns.range(of: "link").location, effectiveRange: nil) != nil)
}

@MainActor func annotationHeightSurvivesReloadAndModeSwitch() {
    let owner = VirtualDiffView.Coordinator(), container = DiffScrollContainer()
    owner.container = container
    container.table.dataSource = owner; container.table.delegate = owner
    let file = ChangedFile(id: "comments.json", lines: [DiffLine(id: 1, old: nil, new: 1, text: "{}", kind: .added)])
    func value(_ unified: Bool, _ revision: String) -> VirtualDiffView {
        VirtualDiffView(file: file, unified: unified, annotations: [1: AnyView(Text("Comment"))], outside: nil, revision: revision, comment: { _ in })
    }
    owner.update(value(true, "one")); owner.measured(900, row: 1)
    owner.update(value(true, "two"))
    precondition(owner.tableView(container.table, heightOfRow: 1) == 900)
    owner.update(value(false, "two")); owner.measured(650, row: 1)
    owner.update(value(true, "two"))
    precondition(owner.tableView(container.table, heightOfRow: 1) == 900)
    let row = owner.tableView(container.table, rowViewForRow: 1)
    precondition(row?.layer?.masksToBounds == true)
    let host = owner.tableView(container.table, viewFor: nil, row: 1) as? NativeAnnotationCell
    precondition(host?.host.sizingOptions == [] && host?.layer?.masksToBounds == true)
    host?.frame = NSRect(x: 0, y: 0, width: 1200, height: 900)
    host?.layoutSubtreeIfNeeded()
    precondition(host?.host.frame.height == 900)
    host?.frame.size.height = 500
    host?.layoutSubtreeIfNeeded()
    precondition(host?.host.frame.height == 500)
}

@MainActor func commentNavigationHasBoundariesAndCrossesFiles() {
    let store = ReviewStore(client: stubClient(), automaticallyPreloadDirectory: false)
    let pr = PullRequest(number: 1, repository: "owner/repo", title: "Test", author: "author", requested: false, files: [ChangedFile(id: "a", lines: []), ChangedFile(id: "b", lines: [])])
    func thread(_ id: String, _ path: String) -> ReviewThread {
        ReviewThread(id: id, path: path, line: 1, originalLine: 1, diffSide: "RIGHT", isResolved: false, isOutdated: false, viewerCanReply: true, viewerCanResolve: true, viewerCanUnresolve: false, comments: .init(nodes: [], pageInfo: .init(hasNextPage: false, endCursor: nil)))
    }
    let first = thread("first", "a"), last = thread("last", "b")
    store.threads[pr.id] = [last, first]
    let card = ReviewThreadCard(store: store, pr: pr, thread: first)
    precondition(card.neighbor(-1) == nil && card.neighbor(1)?.id == last.id)
    card.moveComment(1)
    precondition(store.commentNavigation?.file == "b" && store.commentNavigation?.thread == last.id)
    precondition(store.threadExpansion[store.account + "|" + pr.id + "|" + last.id] == true)
    let filtered = ReviewThreadCard(store: store, pr: pr, thread: first, navigationThreads: [first])
    precondition(filtered.neighbor(-1) == nil && filtered.neighbor(1) == nil)
    let end = ReviewThreadCard(store: store, pr: pr, thread: last)
    precondition(end.neighbor(1) == nil && end.neighbor(-1)?.id == first.id)
}


func savedFiltersPersistEditsAndDeletion() {
    let suite = "PRViewer.SavedFilters.Verify." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let prefs = SavedFilterPreferences(defaults: defaults)
    var filters = PRFilters(); filters.authors = ["alice", "bob"]; filters.reviewers = ["org/team"]
    var saved = SavedFilterSet(name: "My team", filters: filters)
    prefs.save([saved], account: "Me", repository: "Owner/Repo")
    precondition(prefs.load(account: "me", repository: "owner/repo") == [saved])
    precondition(prefs.load(account: "me", repository: "owner/other").isEmpty)
    precondition(prefs.load(account: "other", repository: "owner/repo").isEmpty)
    let id = saved.id; saved.name = "Renamed"; saved.filters.checks = .failure
    prefs.save([saved], account: "me", repository: "owner/repo")
    let restored = prefs.load(account: "me", repository: "owner/repo")
    precondition(restored == [saved] && restored[0].id == id)
    prefs.save([], account: "me", repository: "owner/repo")
    precondition(prefs.load(account: "me", repository: "owner/repo").isEmpty)
}

@MainActor func authorNamesAreSearchable() {
    let pr = CachedPR(number: 123, title: "Fix calendar", author: "some-user")
    precondition(CachedPR.matches(pr, text: "Quinn", authorName: "Quinn Barret"))
    precondition(CachedPR.matches(pr, text: "barret fix", authorName: "Quinn Barret"))
    precondition(CachedPR.matches(pr, text: "@some-user"))
    precondition(!CachedPR.matches(pr, text: "Quinn", authors: ["other"], authorName: "Quinn Barret"))
    let store = ReviewStore(automaticallyPreloadDirectory: false)
    store.directoryEntries = [.init(login: "Some-User", name: "Quinn Barret"), .init(login: "blank", name: " ")]
    precondition(store.authorLabel("some-user") == "Quinn Barret (@some-user)")
    precondition(store.authorLabel("blank") == "@blank")
    precondition(store.authorLabel("unknown") == "@unknown")
}

func testFilesToggleAsAGroup() {
    let paths = ["test/a_test.exs", "lib/b_test.ex", "lib/not_test.ex.txt", "lib/source.ex"]
    var progress = FileReviewProgress()
    progress.set("lib/source.ex", reviewed: true, key: "pr")
    progress.set(paths[0], reviewed: true, key: "pr")
    progress.toggleTests(in: paths, key: "pr")
    precondition(progress.contains(paths[0], key: "pr") && progress.contains(paths[1], key: "pr"))
    precondition(!progress.contains(paths[2], key: "pr") && progress.contains(paths[3], key: "pr"))
    progress.toggleTests(in: paths, key: "pr")
    precondition(!progress.contains(paths[0], key: "pr") && !progress.contains(paths[1], key: "pr"))
    precondition(progress.contains(paths[3], key: "pr"))
    progress.toggleTests(in: paths, key: "pr")
    precondition(progress.contains(paths[0], key: "pr") && progress.contains(paths[1], key: "pr"))
    progress.toggleTests(in: ["lib/source.ex"], key: "pr")
    precondition(progress.contains(paths[3], key: "pr"))
}

@MainActor func ciCacheSurvivesTabRecreation() async {
    let api = stubClient(); defer { api.session.invalidateAndCancel() }
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false)
    let pr = PullRequest(number: 12, repository: "owner/repo", title: "PR", author: "alice", requested: false, files: [], head: "abc")
    async let first = store.loadCI(pr)
    async let second = store.loadCI(pr)
    let (a, b) = await (first, second)
    precondition(a.warning.isEmpty && a.loadedAt == b.loadedAt)
    let cached = await store.loadCI(pr)
    precondition(cached.loadedAt == a.loadedAt)
    let refreshed = await store.loadCI(pr, force: true)
    precondition(refreshed.loadedAt > cached.loadedAt)
    let originalKey = store.ciKey(pr); var changed = pr; changed.head = "def"
    precondition(store.ciKey(changed) != originalKey && store.ciCache[store.ciKey(changed)] == nil)
    precondition(!a.isFresh(at: a.loadedAt.addingTimeInterval(301)))
}
func savedFilterMatchingIgnoresCaseAndOrder() {
    var a = PRFilters(), b = PRFilters()
    a.authors = ["Alice", "BOB"]; b.authors = ["bob", "alice"]
    a.reviewers = ["Org/Team", "CAROL"]; b.reviewers = ["carol", "org/team"]
    precondition(a.matches(b))
    b.checks = .failure; precondition(!a.matches(b))
}
@MainActor func descriptionInlineTextUsesAvailableWidth() {
    var pr = PullRequest(number: 1, repository: "owner/repo", title: "PR", author: "alice", requested: false, files: [])
    pr.descriptionText = "A long paragraph with `inline code` and enough words to verify that its text container uses the entire description width.\n\nAnother paragraph."
    let host = NSHostingView(rootView: PRDescriptionView(client: GitHubClient(token: ""), pr: pr))
    host.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
    host.layoutSubtreeIfNeeded()
    func texts(_ view: NSView) -> [WKWebView] { (view as? WKWebView).map { [$0] } ?? view.subviews.flatMap(texts) }
    let views = texts(host)
    precondition(!views.isEmpty)
    for view in views {
        precondition(view.frame.width > 500)
        precondition(view.frame.height > 500)
    }
}

func stackDescriptionsRequireExplicitMembership() {
    let reviews = try! JSONDecoder().decode([MyReview].self, from: Data("[{\"id\":1,\"state\":\"APPROVED\",\"user\":{\"login\":\"alice\"}},{\"id\":2,\"state\":\"COMMENTED\",\"user\":{\"login\":\"alice\"}}]".utf8))
    precondition(MyReview.state(in: reviews, login: "Alice") == "APPROVED")
    precondition(MyReview.state(in: reviews, login: "bob") == nil)

    var progress = FileReviewProgress()
    let paths = ["z.ex", "a/b.ex", "a/a.ex"]
    progress.set("a/a.ex", reviewed: true, key: "test")
    precondition(progress.nextUnreviewed(after: "a/a.ex", paths: paths, key: "test") == "a/b.ex")
    progress.set("a/b.ex", reviewed: true, key: "test")
    precondition(progress.nextUnreviewed(after: "a/a.ex", paths: paths, key: "test") == "z.ex")
    progress.set("a/a.ex", reviewed: false, key: "test")
    precondition(progress.nextUnreviewed(after: "z.ex", paths: paths, key: "test") == "a/a.ex")
    for path in paths { progress.set(path, reviewed: true, key: "test") }
    precondition(progress.nextUnreviewed(after: "z.ex", paths: paths, key: "test") == nil)

    precondition(StackDetection.describedNumbers("Related #101 and #102", including: 101).isEmpty)
    precondition(StackDetection.describedNumbers("- Stack: #101 (1/2), #102 (2/2), #101", including: 101) == [101, 102])
    precondition(StackDetection.describedNumbers("Stack: #101, #102", including: 999).isEmpty)
    precondition(StackDetection.describedNumbers("Stack: https://github.com/owner/repo/pull/101, #102", including: 102) == [101, 102])
}
@MainActor func stackDiscoveryPreservesNativeAndDescribedOrder() async {
    let api = stubClient(); defer { api.session.invalidateAndCancel() }
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false)
    store.demo = false; store.login = "reviewer"
    let native = PullRequest(number: 101, repository: "owner/repo", title: "Part", author: "alice", requested: false, files: [], head: "abc")
    await store.loadStack(native)
    guard let stack = store.stack(native) else { preconditionFailure("Native stack missing") }
    precondition(stack.members.map(\.number) == [101, 102] && stack.source == "GitHub stack #42")
    precondition(stack.neighbor(of: 101, offset: 1)?.number == 102)
    precondition(stack.neighbor(of: 101, offset: -1) == nil && stack.neighbor(of: 102, offset: 1) == nil)
    precondition(stack.members[0].reviewLabel == "Approved" && stack.members[0].ci == "SUCCESS")
    precondition(stack.members[1].publication == "Draft" && stack.members[0].publication == "Published")
    precondition(store.stack(stack.members[1].pull(repository: native.repository))?.members.count == 2)
    var described = native; described = PullRequest(number: 201, repository: "owner/repo", title: "Part", author: "alice", requested: false, files: [], head: "def", descriptionText: "Stack: #201 (1/2), #202 (2/2)")
    await store.loadStack(described)
    precondition(store.stack(described)?.members.map(\.number) == [201, 202])
    precondition(store.stack(described)?.source == "Description stack")
    let reverse = try! await api.referencedStack(repository: "owner/repo", number: 101)
    precondition(reverse == [101, 102])
    let graphite = PullRequest(number: 302, repository: "owner/repo", title: "Part", author: "alice", requested: false, files: [], head: "graphite")
    await store.loadStack(graphite)
    precondition(store.stack(graphite)?.members.map(\.number) == [301, 302, 303])
    precondition(store.stack(graphite)?.source == "Graphite stack")
    precondition(store.stackPosition(graphite)?.label == "2/3")
    let branch = PullRequest(number: 401, repository: "owner/repo", title: "Bottom", author: "alice", requested: false, files: [], head: "branch")
    await store.loadStack(branch)
    precondition(store.stack(branch)?.members.map(\.number) == [401, 402, 403])
    precondition(store.stack(branch)?.source == "Branch stack")
    let absent = PullRequest(number: 999, repository: "owner/repo", title: "Single", author: "alice", requested: false, files: [], head: "xyz")
    await store.loadStack(absent); precondition(store.stack(absent)?.members.isEmpty == true)
}

@MainActor func metricsPreserveCountsAndDayOnlyAges() throws {
    let old = try JSONDecoder().decode(CachedPR.self, from: Data("{\"number\":1,\"title\":\"Old cache\",\"author\":\"alice\"}".utf8))
    precondition(old.additions == nil && old.createdAt == nil)
    let now = ISO8601DateFormatter().date(from: "2026-11-19T12:00:00Z")!
    precondition(PRAge.label(createdAt: "2026-11-01T12:00:00Z", now: now) == "18d")
    precondition(PRAge.label(createdAt: "2026-11-19T11:00:00Z", now: now) == "1h")
    precondition(PRAge.label(createdAt: "2026-11-20T12:00:00Z", now: now) == "0h")
    precondition(PRAge.label(createdAt: "2026-11-01T12:00:00.000Z", closedAt: "2026-11-03T12:00:00Z", now: now) == "2d")
    precondition(PRAge.label(createdAt: "invalid", now: now) == nil)
    let file = ChangedFile(id: "large.json", lines: [], additions: 4000, deletions: 2000)
    precondition(file.addedLines == 4000 && file.removedLines == 2000)
    let pr = CachedPR(number: 1, title: "Metrics", author: "alice", additions: 4000, deletions: 2000, createdAt: "2026-11-01T12:00:00Z").pull(repository: "owner/repo")
    precondition(pr.additions == 4000 && pr.deletions == 2000 && pr.createdAt != nil)
}
@MainActor func metricsPaginationAndBatchDecoding() async throws {
    let api = stubClient(); defer { api.session.invalidateAndCancel() }
    let all = try await api.openPRMetadata(repository: "metrics/repo")
    precondition(all.map(\.number) == [1, 2])
    precondition(all[1].additions == 200 && all[1].deletions == 20)
    let batch = try await api.prMetadata(repository: "metrics/repo", numbers: [2, 1])
    precondition(batch.map(\.number) == [2, 1] && batch[1].createdAt == "2026-11-01T12:00:00Z")
}

@MainActor func stackBadgesAndHourlyAges() throws {
    let data = Data("[{\"number\":7,\"open\":true,\"pull_requests\":[{\"number\":1},{\"number\":2},{\"number\":3}]},{\"number\":8,\"open\":false,\"pull_requests\":[{\"number\":4},{\"number\":5}]}]".utf8)
    let positions = StackPosition.positions(in: try JSONDecoder().decode([APIStack].self, from: data))
    precondition(positions[1]?.label == "1/3" && positions[2]?.label == "2/3" && positions[3]?.label == "3/3")
    precondition(positions[4] == nil)
    let store = ReviewStore(automaticallyPreloadDirectory: false)
    let pr = PullRequest(number: 2, repository: "owner/repo", title: "PR", author: "alice", requested: false, files: [])
    store.stackPositions[store.stackKey(pr)] = positions[2]
    precondition(store.stackPosition(pr)?.label == "2/3")
    let now = ISO8601DateFormatter().date(from: "2026-11-19T12:00:00Z")!
    precondition(PRAge.label(createdAt: "2026-11-19T11:59:00Z", now: now) == "0h")
    precondition(PRAge.label(createdAt: "2026-11-18T12:01:00Z", now: now) == "23h")
    precondition(PRAge.label(createdAt: "2026-11-18T12:00:00Z", now: now) == "1d")
}

@MainActor func prRevisitsAndThreadTabsUseCaches() async throws {
    let oldRepositories = PRLinkScope.repositories.filter { $0 != "verification/loading" }
    defer { PRLinkScope.preferences.set(oldRepositories, forKey: "repositories") }
    let api = stubClient()
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false)
    store.demo = false; store.login = "reviewer"
    let reference = try store.referenceForURL("https://github.com/verification/loading/pull/7")
    let sameRepoLink = try QuickPRLink.url(" https://github.com/VERIFICATION/loading/pull/7/files#diff-example ", repository: "verification/loading")
    precondition(sameRepoLink?.absoluteString == "https://github.com/VERIFICATION/loading/pull/7")
    let ordinarySearch = try QuickPRLink.url("Cached PR", repository: "verification/loading")
    precondition(ordinarySearch == nil)
    do {
        _ = try QuickPRLink.url("https://github.com/another/repository/pull/7", repository: "verification/loading")
        preconditionFailure("Reject another repository even when its PR number matches")
    } catch {
        precondition(error.localizedDescription.contains("current repository is verification/loading"))
    }
    let linked = try store.referenceForURL(" https://github.com/another/repository/pull/42/files#diff-example ")
    precondition(linked.repository == "another/repository" && linked.number == 42)
    let checksLink = try store.referenceForURL("https://github.com/verification/loading/pull/7/checks?check_run_id=123")
    precondition(checksLink.id == reference.id)
    store.prepareToOpen(reference)
    precondition(store.openedPR?.id == reference.id && store.loadingPRs[reference.id] != nil)
    await store.select(reference.id)
    precondition(store.openedPR?.title == "Cached PR" && store.loadingPRs.isEmpty && store.error == nil)
    let threadPR = PullRequest(number: 1, repository: "owner/repo", title: "Threads", author: "author", requested: false, files: [])
    await store.loadThreads(threadPR)
    precondition(store.threads[threadPR.id]?.count == 1 && store.loadingThreads.isEmpty)
    StubGitHub.offline = true
    defer { StubGitHub.offline = false; api.session.invalidateAndCancel() }
    store.prepareToOpen(reference)
    await store.select(reference.id)
    precondition(store.openedPR?.title == "Cached PR" && store.loadingPRs.isEmpty && store.error == nil)
    await store.loadThreads(threadPR)
    precondition(store.threadErrors[threadPR.id] == nil)
    await store.loadThreads(threadPR, force: true)
    precondition(store.threadErrors[threadPR.id] != nil && store.threads[threadPR.id]?.count == 1 && store.loadingThreads.isEmpty)
    await store.select(reference.id, force: true)
    precondition(store.error != nil && store.loadingPRs.isEmpty && store.openedPR?.title == "Cached PR")
    do { _ = try store.referenceForURL("https://example.com/owner/repo/pull/7"); preconditionFailure("Reject non-GitHub URL") } catch {}
}

@MainActor func filteredListSearchAvoidsNetwork() async throws {
    let api = stubClient(); defer { api.session.invalidateAndCancel(); StubGitHub.offline = false }
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false)
    store.demo = false; store.login = "filtered-cache-verification"
    let repo = "owner/repo"
    store.repositories = [repo]
    store.restoreFilters(repository: repo)
    store.filters.authors = ["reviewer"]; store.filters.review = .none; store.filters.checks = .success
    await store.refresh(section: "Repositories", repository: repo)
    precondition(store.totalResults == 1 && store.pulls.count == 1 && store.error == nil)
    StubGitHub.offline = true
    precondition(store.applyCachedSearch(section: "Repositories", repository: repo, text: "pag"))
    precondition(store.pulls.count == 1)
    precondition(store.applyCachedSearch(section: "Repositories", repository: repo, text: "missing"))
    precondition(store.pulls.isEmpty)
    store.filters.checks = .failure
    precondition(!store.canSearchCache(section: "Repositories", repository: repo, text: "pag"))
}

func prLinksRouteOnlyValidGitHubPullRequests() {
    let jump = URL(string: "https://github.com/example/project/pull/1")!
    precondition(PRLink.isAllowed(jump, repositories: ["example/project"]))
    precondition(!PRLink.isAllowed(jump, repositories: ["other/repo"]))
    let browser = PRLink.browserURL(URL(string: "https://github.com/example/project/pull/1?x=y&prviewer_open=1#discussion_r1")!)
    precondition(browser.query!.contains("prviewer_browser=1") && !browser.query!.contains("prviewer_open") && browser.fragment == "discussion_r1")

    for link in ["https://github.com/example/project/pull/123", "https://github.com/example/project/pull/123/files#diff-abc", "prviewer://github.com/example/project/pull/123"] {
        let parsed = PRLink.githubURL(URL(string: link)!)
        precondition(parsed?.absoluteString == "https://github.com/example/project/pull/123")
        precondition(PRLink.appURL(URL(string: link)!)?.scheme == "prviewer")
    }
    for link in ["https://github.com/example/project/issues/1", "https://github.com/example/project/pull/0", "https://github.com/example/project/pull/NaN", "https://github.com.evil.test/example/project/pull/1", "https://user@github.com/example/project/pull/1", "https://github.com:8443/example/project/pull/1", "file:///example/project/pull/1", "https://example.com"] {
        precondition(PRLink.githubURL(URL(string: link)!) == nil)
    }
}

@MainActor func sessionRetentionClearsDetailsAndLocalWork() async throws {
    let defaults = UserDefaults.standard
    let saved = defaults.dictionaryRepresentation().filter { ["fileReviewProgress", "localComments.v2"].contains($0.key) || $0.key.hasPrefix("reviewSummary.") }
    defer { LocalReviewSession.clearAll(); for (key, value) in saved { defaults.set(value, forKey: key) } }
    LocalReviewSession.clearAll()
    let api = stubClient(); defer { api.session.invalidateAndCancel() }
    let store = ReviewStore(client: api, automaticallyPreloadDirectory: false)
    let pr = PullRequest(number: 1, repository: "lifecycle/repo", title: "PR", author: "author", requested: false, files: [.init(id: "a.ex", lines: [])], head: "sha")
    store.activeDetailID = pr.id; store.openedPR = pr
    store.comments = [ReviewComment(pr: pr.id, account: store.account, commit: pr.head, file: "a.ex", line: 1, side: "RIGHT", body: "draft", posted: false)]
    store.comments.append(ReviewComment(pr: pr.id, account: store.account, commit: pr.head, file: "a.ex", line: 2, side: "RIGHT", body: "posted copy", posted: true))
    defaults.set("summary", forKey: store.summaryKey(prID: pr.id))
    var progress = FileReviewProgress(); progress.set("a.ex", reviewed: true, key: FileReviewProgress.key(account: store.account, pr: pr)); progress.save()
    store.myReviews[store.stackKey(pr)] = "APPROVED"
    let epoch = store.detailEpoch
    precondition(!store.transitionDetail(to: "lifecycle/repo#2", draftChoice: .alertThirdButtonReturn))
    precondition(store.openedPR?.id == pr.id && store.detailEpoch == epoch)
    precondition(store.transitionDetail(to: "lifecycle/repo#2", draftChoice: .alertFirstButtonReturn))
    precondition(store.openedPR == nil && store.myReviews.isEmpty && store.detailEpoch != epoch)
    precondition(store.hasLocalDrafts(prID: pr.id) && !store.comments.contains(where: { $0.posted }))
    precondition(FileReviewProgress.load().contains("a.ex", key: FileReviewProgress.key(account: store.account, pr: pr)))
    store.activeDetailID = pr.id
    precondition(store.transitionDetail(to: nil, draftChoice: .alertSecondButtonReturn))
    precondition(!store.hasLocalDrafts(prID: pr.id))
    precondition(FileReviewProgress.load().contains("a.ex", key: FileReviewProgress.key(account: store.account, pr: pr)))
    // A successful approval clears session work, replacing the former mark-all behavior.
    try await store.send(pr: pr, event: "APPROVE", summary: "", selected: [])
    precondition(!FileReviewProgress.load().contains("a.ex", key: FileReviewProgress.key(account: store.account, pr: pr)))
    store.demo = false; store.login = "reviewer"
    let second = PullRequest(number: 2, repository: "lifecycle/repo", title: "Unmerged", author: "author", requested: false, files: [], head: "sha2")
    progress = FileReviewProgress()
    for item in [pr, second] {
        progress.set("a.ex", reviewed: true, key: FileReviewProgress.key(account: store.account, pr: item))
        store.comments.append(ReviewComment(pr: item.id, account: store.account, commit: item.head, file: "a.ex", line: 1, side: "RIGHT", body: "preserved", posted: false))
        defaults.set("summary", forKey: store.summaryKey(prID: item.id))
    }
    progress.save()
    do { try await store.send(pr: second, event: "APPROVE", summary: "", selected: []); preconditionFailure("Malformed server response must fail") } catch {}
    precondition(store.hasLocalDrafts(prID: second.id))
    precondition(FileReviewProgress.load().contains("a.ex", key: FileReviewProgress.key(account: store.account, pr: second)))
    await store.clearMergedLocalReviews(repository: "lifecycle/repo")
    precondition(!store.hasLocalDrafts(prID: pr.id))
    precondition(!FileReviewProgress.load().contains("a.ex", key: FileReviewProgress.key(account: store.account, pr: pr)))
    precondition(store.hasLocalDrafts(prID: second.id))
    precondition(FileReviewProgress.load().contains("a.ex", key: FileReviewProgress.key(account: store.account, pr: second)))
    LocalReviewSession.clearAll()
    precondition(FileReviewProgress.load().revisions.isEmpty)
    precondition(defaults.object(forKey: "localComments.v2") == nil && defaults.object(forKey: store.summaryKey(prID: pr.id)) == nil)
}

@MainActor func repositoryLocationsArePortable() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    for (name, remote, expected) in [("Personal Checkout", "https://github.com/personal-user/project.git", "personal-user/project"), ("Organization Checkout", "git@github.com:another-org/another-project.git", "another-org/another-project")] {
        let checkout = folder.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: checkout, withIntermediateDirectories: true)
        _ = try await Commands.run("/usr/bin/git", ["init", "--quiet"], directory: checkout.path)
        _ = try await Commands.run("/usr/bin/git", ["remote", "add", "origin", remote], directory: checkout.path)
        let found = try await LocalRepository.open(checkout.path)
        precondition(found.name == expected)
        let origin = try await Commands.run("/usr/bin/git", ["remote", "get-url", "origin"], directory: found.path)
        let parsedOrigin = try LocalRepository.repositoryName(String(decoding: origin, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
        precondition(parsedOrigin == expected)
    }
    let executable = folder.appendingPathComponent("gh")
    try Data("#!/bin/sh\nexit 0\n".utf8).write(to: executable)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
    let discovered = try Commands.ghPath(searchPath: folder.path)
    precondition(discovered == executable.path)
    let api = stubClient(); defer { api.session.invalidateAndCancel() }
    let teams = try await api.allTeams(owner: "personal-user")
    precondition(teams.isEmpty)
}

func editorThemesLoadFromConfiguredFiles() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: home) }
    func write(_ path: String, _ text: String) throws {
        let file = home.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }
    try write(".config/zed/settings.json", ##"{"theme":{"mode":"dark","dark":"Fixture","light":"Other"}, /* comment */}"##)
    try write(".config/zed/themes/fixture.json", ##"{"themes":[{"name":"Fixture","style":{"editor.background":"#123456","syntax":{"string":{"color":"#abcdef"}}}}]}"##)
    let zed = try JSONSerialization.jsonObject(with: EditorThemeImport.load("Zed", dark: false, home: home)) as! [String: Any]
    precondition(zed["name"] as? String == "Zed: Fixture")
    precondition((zed["style"] as? [String: Any])?["editor.background"] as? String == "#123456")
    try write("Library/Application Support/Code/User/settings.json", ##"{"workbench.colorTheme":"Fixture","editor.tokenColorCustomizations":{"strings":"#fedcba"}}"##)
    try write(".vscode/extensions/fixture/package.json", ##"{"contributes":{"themes":[{"id":"Fixture","path":"theme.json"}]}}"##)
    try write(".vscode/extensions/fixture/base.json", ##"{"colors":{"editor.background":"#112233"},"tokenColors":[{"scope":"comment","settings":{"foreground":"#778899"}}]}"##)
    try write(".vscode/extensions/fixture/theme.json", ##"{"include":"base.json","tokenColors":[{"scope":["string"],"settings":{"foreground":"#abcdef"}}]}"##)
    let vscode = try JSONSerialization.jsonObject(with: EditorThemeImport.load("VS Code", dark: true, home: home)) as! [String: Any]
    let style = vscode["style"] as! [String: Any]; let syntax = style["syntax"] as! [String: [String: Any]]
    precondition(style["editor.background"] as? String == "#112233")
    precondition(syntax["string"]?["color"] as? String == "#fedcba")
    precondition(syntax["comment"]?["color"] as? String == "#778899")
    try write(".vscode/extensions/fixture/base.json", ##"{"include":"theme.json"}"##)
    do { _ = try EditorThemeImport.load("VS Code", dark: true, home: home); preconditionFailure("Circular includes must fail") }
    catch is EditorThemeImport.Failure {}
}

func packagedResourcesResolveWithoutBuildDirectory() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let resources = root.appendingPathComponent("Portable.app/Contents/Resources")
    try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier":"test.portable", "CFBundlePackageType":"APPL"], format: .xml, options: 0).write(to: resources.deletingLastPathComponent().appendingPathComponent("Info.plist"))
    let bundle = Bundle(url: root.appendingPathComponent("Portable.app"))!
    precondition(AppResources.url("absent", extension: "json", bundle: bundle) == nil)
    let file = resources.appendingPathComponent("code-gem.json")
    try Data("{}".utf8).write(to: file)
    precondition(AppResources.url("code-gem", extension: "json", bundle: bundle)?.standardizedFileURL == file.standardizedFileURL)
}

@MainActor func updaterDetectsUnfinishedWork() {
    let suite = "PRViewerUpdaterTests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    precondition(!AppUpdateSafety.hasDrafts(defaults: defaults))
    defaults.set("  ", forKey: "reviewSummary.account.repo#1")
    precondition(!AppUpdateSafety.hasDrafts(defaults: defaults))
    defaults.set("Unfinished summary", forKey: "reviewSummary.account.repo#1")
    precondition(AppUpdateSafety.hasDrafts(defaults: defaults))
    defaults.removeObject(forKey: "reviewSummary.account.repo#1")
    let draft = ReviewComment(pr: "example/project#1", account: "other-account", commit: "abc", file: "test.swift", line: 1, side: "RIGHT", body: "Draft", posted: false)
    defaults.set(try! JSONEncoder().encode([draft]), forKey: "localComments.v2")
    precondition(AppUpdateSafety.hasDrafts(defaults: defaults))
    var posted = draft; posted.posted = true
    defaults.set(try! JSONEncoder().encode([posted]), forKey: "localComments.v2")
    precondition(!AppUpdateSafety.hasDrafts(defaults: defaults))
    defaults.set(Data("invalid".utf8), forKey: "localComments.v2")
    precondition(AppUpdateSafety.hasDrafts(defaults: defaults))
    let oldStore = AppUpdateSafety.store; let oldEditor = AppUpdateSafety.editorOpen
    defer { AppUpdateSafety.store = oldStore; AppUpdateSafety.editorOpen = oldEditor }
    let store = ReviewStore(); AppUpdateSafety.store = store
    AppUpdateSafety.editorOpen = true; precondition(AppUpdateSafety.busy)
    AppUpdateSafety.editorOpen = false; store.posting = true; precondition(AppUpdateSafety.busy)
    store.posting = false; store.busy = true; precondition(AppUpdateSafety.busy)
    store.busy = false; store.replyEditorCount = 1; precondition(AppUpdateSafety.busy)
    store.replyEditorCount = 0; precondition(!AppUpdateSafety.busy)
}

func browserSetupPreparesBothBrowsers() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    let app = home.appendingPathComponent("Apps With Spaces/PR Viewer.app")
    let host = app.appendingPathComponent("Contents/Helpers/PR Viewer Firefox Host")
    try FileManager.default.createDirectory(at: host.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("#!/bin/sh\nexit 0\n".utf8).write(to: host)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: host.path)
    let resources = home.appendingPathComponent("Bundled Extensions")
    for browser in BrowserExtensionInstaller.Browser.allCases {
        let folder = resources.appendingPathComponent(browser.title)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if browser == .chrome {
            for name in BrowserExtensionInstaller.runtimeFiles {
                let data = name == "manifest.json" ? Data(#"{"key":"aGVsbG8="}"#.utf8) : Data("fixture".utf8)
                try data.write(to: folder.appendingPathComponent(name))
            }
        } else { try Data("signed fixture, byte-for-byte".utf8).write(to: folder.appendingPathComponent("PR-Viewer-Firefox-0.1.1.xpi")) }
        let prepared = try BrowserExtensionInstaller.prepare(browser, app: app, resources: resources, home: home)
        precondition(FileManager.default.fileExists(atPath: prepared.path))
        precondition(BrowserExtensionInstaller.bridgeReady(browser, app: app, home: home))
        let manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: BrowserExtensionInstaller.registration(browser, home: home))) as! [String: Any]
        precondition(manifest["path"] as? String == host.resolvingSymlinksInPath().path)
        if browser == .chrome {
            // SHA-256 of "hello", first 16 bytes translated to Chrome's a-p alphabet.
            let id = try BrowserExtensionInstaller.chromeID(manifest: Data(#"{"key":"aGVsbG8="}"#.utf8))
            precondition(id == "cmpcenlkfplakdaocgoidlckmfljocjo")
            precondition(manifest["allowed_origins"] as? [String] == ["chrome-extension://" + id + "/"])
        } else {
            let copied = try Data(contentsOf: prepared)
            precondition(copied == Data("signed fixture, byte-for-byte".utf8))
            precondition(manifest["allowed_extensions"] as? [String] == ["prviewer@local.reviewdesk"])
        }
        _ = try BrowserExtensionInstaller.prepare(browser, app: app, resources: resources, home: home)
    }
    do { _ = try BrowserExtensionInstaller.chromeID(manifest: Data("{}".utf8)); preconditionFailure("Missing stable key must fail") }
    catch is GitHubFailure {}
}

func mermaidDetectsDiagramsAndEscapesRepositoryText() {
    let markdown = "# Diagram\n```mermaid\nflowchart TD\nA-->B\n```\n```swift\nlet x = 1\n```"
    precondition(MermaidDocument.diagrams(source: markdown, path: "README.MD") == ["flowchart TD\nA-->B"])
    precondition(MermaidDocument.diagrams(source: "graph LR; A-->B", path: "diagram.mmd") == ["graph LR; A-->B"])
    precondition(MermaidDocument.diagrams(source: nil, path: "diagram.mmd").isEmpty)
    precondition(MermaidDocument.diagrams(source: markdown, path: "source.swift").isEmpty)
    let malicious = "</script><script>alert('repository text')</script>"
    let html = MermaidDocument.html(malicious, dark: true)
    precondition(!html.contains(malicious))
    precondition(html.contains("securityLevel:'strict'") && html.contains("connect-src 'none'") && html.contains("theme:'dark'"))
}

func intelliJImportsConfiguredSchemeAndInheritance() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    let config = home.appendingPathComponent("Library/Application Support/JetBrains/IntelliJIdea2026.3")
    func write(_ path: String, _ source: String) throws {
        let file = config.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(source.utf8).write(to: file)
    }
    try write("options/colors.scheme.xml", #"<application><component name="EditorColorsManagerImpl"><global_color_scheme name="_@user_Custom"/></component></application>"#)
    try write("colors/Base.icls", #"<scheme name="Base"><colors><option name="LINE_NUMBERS_COLOR" value="123456"/></colors><attributes><option name="TEXT"><value><option name="FOREGROUND" value="0"/><option name="BACKGROUND" value="FAFAFA"/></value></option><option name="DEFAULT_STRING"><value><option name="FOREGROUND" value="112233"/></value></option><option name="DEFAULT_KEYWORD"><value><option name="FOREGROUND" value="FF00FF"/><option name="FONT_TYPE" value="3"/></value></option></attributes></scheme>"#)
    try write("colors/Custom.icls", #"<scheme name="_@user_Custom" parent_scheme="Base"><attributes><option name="DEFAULT_STRING" baseAttributes="DEFAULT_KEYWORD"/></attributes></scheme>"#)
    let imported = try IntelliJSyntaxTheme.load(home: home, applicationRoots: [])
    precondition(imported.name == "Custom")
    precondition(imported.style["editor.foreground"] as? String == "#000000")
    precondition(imported.style["editor.background"] as? String == "#FAFAFA")
    let syntax = imported.style["syntax"] as! [String: [String: Any]]
    precondition(syntax["string"]?["color"] as? String == "#FF00FF")
    precondition(syntax["string"]?["font_style"] as? String == "italic")
    try write("colors/Base.icls", #"<scheme name="Base" parent_scheme="_@user_Custom"/>"#)
    do { _ = try IntelliJSyntaxTheme.load(home: home, applicationRoots: []); preconditionFailure("Cycles must fail") } catch is EditorThemeImport.Failure {}
    // Exercise actual JAR extraction and the built-in Default scheme container.
    let app = home.appendingPathComponent("IntelliJ IDEA.app")
    let library = app.appendingPathComponent("Contents/lib")
    try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
    let resource = home.appendingPathComponent("DefaultColorSchemesManager.xml")
    try Data(#"<component name="DefaultColorSchemesManager"><scheme name="Default"><attributes><option name="DEFAULT_STRING"><value><option name="FOREGROUND" value="008000"/></value></option></attributes></scheme></component>"#.utf8).write(to: resource)
    let zip = Process(); zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
    zip.arguments = ["-q", "-j", library.appendingPathComponent("resources.jar").path, resource.path]
    try zip.run(); zip.waitUntilExit(); precondition(zip.terminationStatus == 0)
    try write("colors/Custom.icls", #"<scheme name="_@user_Custom" parent_scheme="Default"/>"#)
    let bundled = try IntelliJSyntaxTheme.load(home: home, applicationRoots: [app])
    precondition(bundled.style["editor.background"] as? String == "#FFFFFF")
    precondition((bundled.style["syntax"] as? [String: [String: Any]])?["string"]?["color"] as? String == "#008000")
    do { _ = try IntelliJSyntaxTheme.scheme(Data(#"<!DOCTYPE scheme SYSTEM "file:///etc/passwd"><scheme name="Bad"/>"#.utf8)); preconditionFailure("External entities must fail") } catch is EditorThemeImport.Failure {}
}

func graphiteFixture() -> String {
    """
    > This pull request has downstack dependencies.
    * **#303** <a href="https://app.graphite.com/github/pr/owner/repo/303?utm_source=stack-comment-icon">Graphite</a>
    * **#302** <a href="https://app.graphite.com/github/pr/owner/repo/302?utm_source=stack-comment-icon">Graphite</a> 👈
    * **#301** <a href="https://app.graphite.com/github/pr/owner/repo/301?utm_source=stack-comment-icon">Graphite</a>
    * `main`
    This stack of pull requests is managed by <a href="https://graphite.dev">Graphite</a>.
    <!-- Current dependencies on/for this PR: -->
    """
}
func graphiteCommentsRequireExplicitMembership() {
    let body = graphiteFixture()
    for number in [301, 302, 303] { precondition(StackDetection.graphiteNumbers(body, repository: "owner/repo", including: number) == [301, 302, 303]) }
    precondition(StackDetection.graphiteNumbers(body, repository: "another/repo", including: 302).isEmpty)
    precondition(StackDetection.graphiteNumbers(body, repository: "owner/repo", including: 999).isEmpty)
    precondition(StackDetection.graphiteNumbers("Related #301 #302", repository: "owner/repo", including: 302).isEmpty)
    precondition(StackDetection.graphiteNumbers(body.replacingOccurrences(of: "/303?", with: "/999?"), repository: "owner/repo", including: 302).isEmpty)
    precondition(StackDetection.graphiteNumbers(body.replacingOccurrences(of: "app.graphite.com", with: "app.graphite.dev"), repository: "owner/repo", including: 302) == [301, 302, 303])
}

struct BranchFixture: Codable {
    struct Ref: Codable { struct Repository: Codable { let full_name: String }; let ref: String; let repo: Repository? }
    let number: Int; var state = "open"; let head: Ref; let base: Ref
}
func branchStackFixture() -> [BranchFixture] {
    (401...403).map { number in
        BranchFixture(number: number, head: .init(ref: "topic/\(number)", repo: .init(full_name: "owner/repo")), base: .init(ref: number == 401 ? "main" : "topic/\(number - 1)", repo: .init(full_name: "owner/repo")))
    }
}
func branchStacksRequireUnambiguousBranchRelationships() {
    var data = branchStackFixture()
    func decode(_ values: [BranchFixture]) -> [StackBranchPR] { try! JSONDecoder().decode([StackBranchPR].self, from: JSONEncoder().encode(values)) }
    for number in 401...403 { precondition(StackDetection.branchNumbers(decode(data), including: number, defaultBranch: "main") == [401, 402, 403]) }
    precondition(StackDetection.branchNumbers(decode([data[1], data[2]]), including: 402, defaultBranch: "main").isEmpty)
    precondition(StackDetection.branchNumbers(decode([data[0]]), including: 401, defaultBranch: "main").isEmpty)
    data.append(BranchFixture(number: 404, head: .init(ref: "unrelated", repo: .init(full_name: "owner/repo")), base: data[1].base))
    for number in 401...403 { precondition(StackDetection.branchNumbers(decode(data), including: number, defaultBranch: "main").isEmpty) }
}

@MainActor func myPRsScopeAndPagination() async throws {
    let api = stubClient(); defer { api.session.invalidateAndCancel(); StubGitHub.offline = false }
    let items = try await api.authoredPullRequests(repository: "owner/repo", login: "reviewer")
    precondition(items.map(\.number) == [11, 12])
    precondition(items[0].ci == "SUCCESS" && items[0].reviewLabel == "Approved")
    precondition(items[1].isDraft && items[1].ci == "FAILURE")
    precondition(items[0].reviewThreads.totalCount == 1 && items[0].comments.totalCount == 2)
    StubGitHub.offline = true
    do {
        _ = try await api.authoredPullRequests(repository: "owner/repo", login: "reviewer")
        preconditionFailure("Network errors must be surfaced to My PRs")
    } catch { precondition(!error.localizedDescription.contains("fake-test-token")) }
}

final class ManagementStub: URLProtocol {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var calls: [String] = []
    nonisolated(unsafe) private static var useFork = false
    nonisolated(unsafe) private static var rejectMerge = false
    static func reset(fork: Bool = false, rejection: Bool = false) { lock.withLock { calls = []; useFork = fork; rejectMerge = rejection } }
    static var requests: [String] { lock.withLock { calls } }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let path = request.url!.path, method = request.httpMethod ?? "GET"
        Self.lock.withLock { Self.calls.append(method + " " + path) }
        var data = request.httpBody
        if data == nil, let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }; var value = Data(), buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable { let count = stream.read(&buffer, maxLength: buffer.count); if count <= 0 { break }; value.append(contentsOf: buffer.prefix(count)) }
            data = value
        }
        let body = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        var payload: Any = [:], code = 200
        let fork = Self.lock.withLock { Self.useFork }
        switch (method, path) {
        case ("GET", "/repos/owner/repo/pulls/10"):
            payload = ["number": 10, "node_id": "PR_test", "state": "open", "draft": false, "merged": false,
                       "mergeable": true, "mergeable_state": "clean", "labels": [["name": "bug", "color": "ff0000"]],
                       "head": ["ref": "topic/feature", "sha": "fresh-head", "repo": ["full_name": fork ? "fork/repo" : "owner/repo"]],
                       "base": ["ref": "main", "sha": "old-default", "repo": ["full_name": "owner/repo"]]]
        case ("GET", "/repos/owner/repo"):
            payload = ["default_branch": "main", "allow_merge_commit": true, "allow_squash_merge": true, "allow_rebase_merge": false, "allow_auto_merge": true, "permissions": ["push": true]]
        case ("GET", "/repos/owner/repo/labels"): payload = [["name": "bug", "color": "ff0000"]]
        case ("GET", "/repos/owner/repo/branches"):
            payload = [["name": "topic/parent"], ["name": "topic/feature"]]
        case ("GET", "/repos/owner/repo/branches/main"): payload = ["commit": ["sha": "latest-default"]]
        case ("GET", "/repos/owner/repo/compare/main...fresh-head"): payload = ["behind_by": 7]
        case ("POST", "/repos/owner/repo/merges"):
            precondition(body["base"] as? String == "topic/feature" && body["head"] as? String == "latest-default")
            precondition(!body.keys.contains("rebase")); code = Self.lock.withLock { Self.rejectMerge } ? 409 : 204
        case ("PUT", "/repos/owner/repo/pulls/10/merge"):
            precondition(body["sha"] as? String == "fresh-head" && body["merge_method"] as? String == "squash")
            payload = ["merged": !Self.lock.withLock { Self.rejectMerge }, "message": "Merge requirements not met"]
        case ("PATCH", "/repos/owner/repo/pulls/10"):
            precondition(body["base"] as? String == "topic/parent"); payload = [:]
        case ("POST", "/repos/owner/repo/issues/10/labels"):
            precondition(body["labels"] as? [String] == ["needs review/QA"]); payload = [["name": "needs review/QA", "color": "aaaaaa"]]
        case ("DELETE", _):
            precondition(request.url!.absoluteString.contains("needs%20review%2FQA")); code = 204
        case ("POST", "/repos/owner/repo/stacks"):
            precondition(body["pull_requests"] as? [Int] == [10, 11]); payload = ["number": 1, "open": true, "pull_requests": [["number": 10], ["number": 11]]]
        case ("POST", "/graphql"):
            let query = body["query"] as! String, variables = body["variables"] as! [String: Any]
            precondition(variables["id"] as? String == "PR_test")
            if query.contains("enablePullRequestAutoMerge") { precondition(variables["sha"] as? String == "fresh-head" && variables["method"] as? String == "SQUASH") }
            else { precondition(query.contains("convertPullRequestToDraft") || query.contains("markPullRequestReadyForReview") || query.contains("disablePullRequestAutoMerge")) }
            var updated: [String: Any] = ["id": "PR_test", "isDraft": query.contains("convertPullRequestToDraft")]
            if query.contains("enablePullRequestAutoMerge") { updated["autoMergeRequest"] = ["enabledAt": "2026-12-01T00:00:00Z"] }
            payload = ["data": ["change": ["pullRequest": updated]]]
        case ("GET", "/repos/owner/repo/actions/runs"):
            precondition(request.url!.query!.contains("head_sha=head"))
            payload = ["total_count": 1, "workflow_runs": [["id": 12, "name": "Tests", "status": "completed", "conclusion": "failure", "html_url": "https://github.com/owner/repo/actions/runs/12", "run_number": 20, "head_sha": "head"]]]
        case ("GET", "/repos/owner/repo/actions/runs/12/jobs"):
            payload = ["total_count": 1, "jobs": [["id": 13, "name": "Unit", "status": "completed", "conclusion": "failure", "check_run_url": "https://api.github.com/repos/owner/repo/check-runs/14", "steps": [["number": 1, "name": "Run tests", "status": "completed", "conclusion": "failure"]]]]]
        case ("HEAD", "/repos/owner/repo/actions/jobs/13/logs"): code = 410
        case ("GET", "/repos/owner/repo/check-runs/14/annotations"):
            payload = [["path": "test/example.exs", "start_line": 4, "annotation_level": "failure", "message": "Expected true"]]
        case ("POST", _):
            precondition(["/repos/owner/repo/actions/runs/12/rerun", "/repos/owner/repo/actions/runs/12/rerun-failed-jobs", "/repos/owner/repo/actions/jobs/13/rerun"].contains(path)); code = 201
        default: preconditionFailure("Unexpected management request: \(method) \(path)")
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let bytes = (code == 204 || (code == 201 && path.contains("/actions/"))) ? Data() : try! JSONSerialization.data(withJSONObject: payload)
        client?.urlProtocol(self, didLoad: bytes); client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
func managementClient() -> GitHubClient {
    let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ManagementStub.self]
    return GitHubClient(token: "fake-test-token", session: URLSession(configuration: config))
}
@MainActor func managementMutationsRespectHeadAndBranches() async throws {
    ManagementStub.reset(); let api = managementClient(); defer { api.session.invalidateAndCancel() }
    let pull: ManagedPull = try await api.request("/repos/owner/repo/pulls/10")
    try await api.setDraft(true, pull: pull); try await api.setDraft(false, pull: pull)
    try await api.setAutoMerge(true, pull: pull, method: "squash"); try await api.setAutoMerge(false, pull: pull, method: "squash")
    try await api.mergeManagedPull(repository: "owner/repo", pull: pull, method: "squash")
    try await api.mergeDefaultIntoPull(repository: "owner/repo", number: 10)
    try await api.retargetManagedPull(repository: "owner/repo", number: 10, branch: "topic/parent")
    try await api.setManagedLabel(repository: "owner/repo", number: 10, label: "needs review/QA", selected: true)
    try await api.setManagedLabel(repository: "owner/repo", number: 10, label: "needs review/QA", selected: false)
    try await api.createManagedStack(repository: "owner/repo", numbers: [10, 11])
    precondition(ManagementStub.requests.contains("POST /repos/owner/repo/merges"))
    ManagementStub.reset(fork: true)
    do { try await api.mergeDefaultIntoPull(repository: "owner/repo", number: 10); preconditionFailure("Fork merge must fail") } catch { precondition(error.localizedDescription.contains("fork")) }
    precondition(!ManagementStub.requests.contains { $0.hasPrefix("POST") })
    ManagementStub.reset(rejection: true)
    do { try await api.mergeManagedPull(repository: "owner/repo", pull: pull, method: "squash"); preconditionFailure("Rejected merge must fail") } catch { precondition(error.localizedDescription == "Merge requirements not met") }
    do { try await api.mergeDefaultIntoPull(repository: "owner/repo", number: 10); preconditionFailure("Conflicting merge must abort") } catch { precondition(error.localizedDescription.contains("Merge aborted") && error.localizedDescription.contains("Git tool")) }
    do { try await api.createManagedStack(repository: "owner/repo", numbers: [10, 10]); preconditionFailure("Repeated PRs must fail") } catch {}
}
@MainActor func managementCICachesAndReruns() async throws {
    ManagementStub.reset(); let api = managementClient(); defer { api.session.invalidateAndCancel() }
    let pr = PullRequest(number: 10, repository: "owner/repo", title: "Test", author: "author", requested: false, files: [], head: "head")
    let model = PRManagement(); model.reset(pr.id)
    await model.load(pr, client: api)
    precondition(model.behind == 7 && model.info?.mergeMethods == ["merge", "squash"])
    await model.loadSettings(pr, client: api); await model.loadSettings(pr, client: api)
    precondition(model.labels.map(\.name) == ["bug"])
    precondition(ManagementStub.requests.filter { $0 == "GET /repos/owner/repo/labels" }.count == 1)
    await model.findBranches("topic", pr: pr, client: api); await model.findBranches("topic", pr: pr, client: api)
    precondition(model.branches == ["topic/parent"])
    precondition(ManagementStub.requests.filter { $0 == "GET /repos/owner/repo/branches" }.count == 1)
    await model.loadCI(pr, client: api); await model.loadCI(pr, client: api)
    precondition(model.runs.count == 1 && model.runs[0].failed)
    precondition(ManagementStub.requests.filter { $0 == "GET /repos/owner/repo/actions/runs" }.count == 1)
    await model.loadJobs(12, pr: pr, client: api); await model.loadJobs(12, pr: pr, client: api)
    precondition(model.jobs[12]?[0].steps?.first?.conclusion == "failure")
    await model.loadAnnotations(model.jobs[12]![0], pr: pr, client: api)
    precondition(model.annotations[13]?[0].message == "Expected true")
    try await api.rerunManagedCI(repository: pr.repository, run: 12)
    try await api.rerunManagedCI(repository: pr.repository, run: 12, failedOnly: true)
    try await api.rerunManagedCI(repository: pr.repository, job: 13)
    var changed = pr; changed.head = "head-new"
    await model.loadCI(changed, client: api)
    precondition(ManagementStub.requests.filter { $0 == "GET /repos/owner/repo/actions/runs" }.count == 2)
    precondition(model.jobs.isEmpty && model.annotations.isEmpty)
    model.reset("owner/repo#11")
    precondition(model.runs.isEmpty && model.jobs.isEmpty && model.annotations.isEmpty && model.pull == nil && model.labels.isEmpty && model.behind == nil)
}
@MainActor func managementFailureRestoresInteraction() async {
    let model = PRManagement(), store = ReviewStore(client: managementClient(), automaticallyPreloadDirectory: false)
    store.demo = false; store.login = "reviewer"
    let pr = PullRequest(number: 10, repository: "owner/repo", title: "Test", author: "author", requested: false, files: [], head: "head")
    model.reset(pr.id)
    let succeeded = await model.perform("Test mutation", pr: pr, store: store) { throw GitHubFailure(message: "Permission denied") }
    precondition(!succeeded && model.error == "Permission denied" && !store.posting && model.working.isEmpty)
    let ignored = await model.perform("Wrong PR", pr: PullRequest(number: 11, repository: "owner/repo", title: "Other", author: "author", requested: false, files: []), store: store) { preconditionFailure("Wrong PR mutation must not run") }
    precondition(!ignored)
}

@MainActor func descriptionDocumentEscapesUntrustedContent() {
    let html = DescriptionDocument.html("# Heading\n\nFirst paragraph\n\n- second block\n\n```text\n</code><script>alert(1)</script>\n```", dark: false)
    precondition(html.contains("<main id=\"formatted\"><h1>Heading</h1><p>First paragraph</p>"))
    precondition(html.contains("second block"))
    precondition(!html.contains("</code><script>alert(1)</script>"))
    precondition(html.contains("&lt;/code&gt;"))
    precondition(!DescriptionDocument.inline("[bad](javascript:alert)").contains("href="))
    let image = DescriptionDocument.inline("Before ![Screenshot](https://example.com/image.png) after")
    precondition(image.contains("<img loading=\"lazy\"") && image.contains("alt=\"Screenshot\""))
    precondition(image.contains("Before ") && image.contains(" after"))
    for source in ["https://example.com/demo.mp4", "[Watch demo](https://example.com/demo.webm)"] {
        let video = DescriptionDocument.inline(source)
        precondition(video.contains("<video controls playsinline preload=\"metadata\""))
        precondition(video.contains("Open media in browser"))
    }
    precondition(DescriptionDocument.inline("https://github.com/user-attachments/assets/abc").contains("data-video-fallback"))
    precondition(!DescriptionDocument.inline("`https://example.com/demo.mp4`").contains("<video"))
    precondition(!DescriptionDocument.inline("![Bad](file:///tmp/private.png)").contains("<img"))
    precondition(DescriptionDocument.inline("**before https://example.com/demo.mp4 after**").contains("<strong>"))
    precondition(DescriptionDocument.html("https://example.com/demo.mp4", dark: true).contains("media-src https: http:"))
}

@MainActor func settingsPersistAndKeepRepositoryDefaultsScoped() {
    let suite = "prviewer.settings.tests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = AppPreferences(defaults: defaults)
    precondition(preferences.value.style(.description).size == 15)
    precondition(preferences.value.validReviewDecision == "APPROVE" && !preferences.value.commentImmediately)
    preferences.setStyle(TextStyle(size: 19, family: "Menlo"), area: .diff)
    preferences.value.reviewDecision = "COMMENT"; preferences.value.commentImmediately = true
    let loaded = AppPreferences(defaults: defaults)
    precondition(loaded.value.style(.diff) == TextStyle(size: 19, family: "Menlo"))
    precondition(loaded.value.validReviewDecision == "COMMENT" && loaded.value.commentImmediately)
    loaded.value.reviewDecision = "unexpected"
    precondition(loaded.value.validReviewDecision == "APPROVE")
    loaded.setStyle(TextStyle(size: 200), area: .tree)
    precondition(loaded.value.style(.tree).size == 26)
    loaded.reset()
    precondition(AppPreferences(defaults: defaults).value == AppSettingsValue())
    var filters = PRFilters(); filters.authors = ["alice"]
    let saved = SavedFilterSet(id: "saved", name: "Alice", filters: filters)
    SavedFilterPreferences(defaults: defaults).save([saved], account: "reviewer", repository: "owner/repo")
    let selection = DefaultFilterPreferences(defaults: defaults)
    selection.save(saved.id, account: "reviewer", repository: "owner/repo")
    let resolved = selection.resolve(account: "reviewer", repository: "owner/repo")
    precondition(resolved.0 == filters && resolved.1 == saved.id)
    precondition(selection.resolve(account: "other", repository: "owner/repo").0.isDefault)
    precondition(selection.resolve(account: "reviewer", repository: "other/repo").0.isDefault)
    selection.save("none", account: "reviewer", repository: "owner/repo")
    precondition(selection.resolve(account: "reviewer", repository: "owner/repo").0.isDefault)
    FilterPreferences(defaults: defaults).save(filters, account: "reviewer", repository: "owner/repo")
    selection.save("deleted", account: "reviewer", repository: "owner/repo")
    precondition(selection.resolve(account: "reviewer", repository: "owner/repo").0 == filters)
}

@MainActor func suggestionHighlightingPreservesSelectionAndCharacters() {
    let source = "def example(value) do\n  value + 1\nend"
    let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 200))
    editor.string = source
    let input = MarkdownTextInput(text: .constant(source), selection: .constant(NSRange(location: 0, length: 0)), disabled: false, codeLanguage: "ex", plainCode: true)
    for range in [NSRange(location: 0, length: 0), NSRange(location: 4, length: 7), NSRange(location: 24, length: 0)] {
        editor.setSelectedRange(range)
        input.styleCode(editor)
        precondition(editor.string == source)
        precondition(editor.selectedRange() == range)
    }
    editor.setSelectedRange(NSRange(location: 4, length: 0))
    editor.moveRight(nil); input.styleCode(editor)
    precondition(editor.selectedRange() == NSRange(location: 5, length: 0))
    editor.insertText("changed_", replacementRange: editor.selectedRange())
    input.styleCode(editor)
    precondition(editor.string.hasPrefix("def echanged_xample"))
    precondition(editor.selectedRange().location == 13)
}

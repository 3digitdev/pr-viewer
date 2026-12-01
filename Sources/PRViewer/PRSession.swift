import SwiftUI

// Local review work is session-only, including recovery from an unclean shutdown.
enum LocalReviewSession {
    static func clearAll() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "fileReviewProgress")
        defaults.removeObject(forKey: "localComments.v2")
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("reviewSummary.") {
            defaults.removeObject(forKey: key)
        }
    }
}
extension ReviewStore {
    func summaryKey(prID: String) -> String { "reviewSummary.\(account).\(prID)" }
    func hasLocalDrafts(prID: String) -> Bool {
        comments.contains { $0.account == account && $0.pr == prID && !$0.posted }
            || !(UserDefaults.standard.string(forKey: summaryKey(prID: prID)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    func clearDrafts(prID: String) {
        comments.removeAll { $0.account == account && $0.pr == prID && !$0.posted }
        UserDefaults.standard.removeObject(forKey: summaryKey(prID: prID))
    }
    func clearLocalReview(prID: String) {
        clearDrafts(prID: prID)
        var progress = FileReviewProgress.load()
        let prefix = account + "|" + prID + "|"
        progress.revisions = progress.revisions.filter { !$0.key.hasPrefix(prefix) }
        progress.save()
        localReviewVersion += 1
    }
    func clearMergedLocalReviews(repository: String?) async {
        let accountScope = account
        let prefix = account + "|"
        var ids = Set(comments.filter { $0.account == account && !$0.posted }.map(\.pr))
        for key in FileReviewProgress.load().revisions.keys where key.hasPrefix(prefix) {
            if let id = key.dropFirst(prefix.count).split(separator: "|").first { ids.insert(String(id)) }
        }
        let summaryPrefix = "reviewSummary.\(account)."
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix(summaryPrefix) {
            ids.insert(String(key.dropFirst(summaryPrefix.count)))
        }
        struct MergeStatus: Decodable, Sendable { let merged_at: String? }
        for id in ids {
            let parts = id.split(separator: "#")
            guard parts.count == 2, Int(parts[1]) != nil else { continue }
            let repo = String(parts[0])
            if let repository, repo.caseInsensitiveCompare(repository) != .orderedSame { continue }
            do {
                let status: MergeStatus = try await client.request("/repos/\(repo)/pulls/\(parts[1])")
                guard account == accountScope, !Task.isCancelled else { return }
                // Absence from a filtered/page-limited list is never proof of a merge.
                if status.merged_at != nil { clearLocalReview(prID: id) }
            } catch { Diagnostics.shared.record("Merge cleanup: " + error.localizedDescription) }
        }
    }
}

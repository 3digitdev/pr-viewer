import SwiftUI

struct MyReview: Decodable, Sendable {
    let id: Int
    let state: String
    let user: APIUser
    static func state(in reviews: [Self], login: String) -> String? {
        let mine = reviews.filter { $0.user.login.caseInsensitiveCompare(login) == .orderedSame && $0.state != "PENDING" }.sorted { $0.id < $1.id }
        let decision = mine.last { ["APPROVED", "CHANGES_REQUESTED", "DISMISSED"].contains($0.state) }
        return decision?.state == "DISMISSED" ? nil : decision?.state ?? mine.last?.state
    }
}
extension ReviewStore {
    func myReview(_ pr: PullRequest) -> String? { myReviews[stackKey(pr)] }
    func myReviewLabel(_ pr: PullRequest) -> String? {
        switch myReview(pr) {
        case "APPROVED": return "You approved this PR"
        case "CHANGES_REQUESTED": return "You requested changes"
        case "COMMENTED": return "You submitted a review"
        default: return nil
        }
    }
    func loadMyReview(_ pr: PullRequest) async {
        guard !demo, pr.number > 0, pr.head != "demo" else { return }
        let key = stackKey(pr), started = Date(), epoch = detailEpoch
        if let date = myReviewDates[key], started.timeIntervalSince(date) < 60 { return }
        do {
            let reviews: [MyReview] = try await client.all("/repos/\(pr.repository)/pulls/\(pr.number)/reviews")
            guard epoch == detailEpoch, stackKey(pr) == key, (myReviewDates[key] ?? .distantPast) < started else { return }
            myReviews[key] = MyReview.state(in: reviews, login: login)
            myReviewDates[key] = Date()
        } catch { Diagnostics.shared.record("Your review status: " + error.localizedDescription) }
    }
}

struct PRReviewDecision: Decodable, Sendable {
    struct Repo: Decodable, Sendable {
        struct Pull: Decodable, Sendable { let reviewDecision: String? }
        let pullRequest: Pull?
    }
    let repository: Repo?
    static func label(_ value: String?) -> String? {
        switch value {
        case "APPROVED": return "Approved"
        case "CHANGES_REQUESTED": return "Changes requested"
        default: return nil
        }
    }
}
extension ReviewStore {
    func loadReviewDecision(_ pr: PullRequest) async {
        guard !demo, pr.number > 0, pr.head != "demo" else { return }
        let key = stackKey(pr), epoch = detailEpoch
        let parts = pr.repository.split(separator: "/")
        guard parts.count == 2 else { return }
        do {
            let result: PRReviewDecision = try await client.graph("query($owner:String!,$name:String!,$number:Int!) { repository(owner:$owner,name:$name) { pullRequest(number:$number) { reviewDecision } } }", variables: ["owner": String(parts[0]), "name": String(parts[1]), "number": pr.number])
            guard epoch == detailEpoch, !Task.isCancelled else { return }
            reviewDecisions[key] = result.repository?.pullRequest?.reviewDecision
        } catch { Diagnostics.shared.record("PR review status: " + error.localizedDescription) }
    }
}

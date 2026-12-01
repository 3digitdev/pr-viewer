import Foundation

struct StackBranchPR: Decodable, Sendable {
    struct Ref: Decodable, Sendable {
        struct Repository: Decodable, Sendable { let full_name: String }
        let ref: String
        let repo: Repository?
    }
    let number: Int
    let state: String
    let head: Ref
    let base: Ref
    func belongs(to repository: String) -> Bool {
        head.repo?.full_name.lowercased() == repository.lowercased() && base.repo?.full_name.lowercased() == repository.lowercased()
    }
}
extension StackDetection {
    static func branchNumbers(_ pulls: [StackBranchPR], including number: Int, defaultBranch: String) -> [Int] {
        let grouped = Dictionary(grouping: pulls, by: \.number)
        guard grouped.values.allSatisfy({ $0.count == 1 }), let seed = grouped[number]?.first else { return [] }
        let heads = Dictionary(grouping: pulls, by: { $0.head.ref })
        let bases = Dictionary(grouping: pulls, by: { $0.base.ref })
        var chain = [seed.number], visited: Set<Int> = [seed.number], current = seed
        while current.base.ref != defaultBranch {
            guard let parents = heads[current.base.ref], parents.count == 1, let parent = parents.first,
                  visited.insert(parent.number).inserted else { return [] }
            chain.insert(parent.number, at: 0); current = parent
        }
        current = seed
        while let children = bases[current.head.ref], !children.isEmpty {
            guard children.count == 1, let child = children.first, visited.insert(child.number).inserted else { return [] }
            chain.append(child.number); current = child
        }
        guard chain.allSatisfy({ id in
            guard let node = grouped[id]?.first else { return false }
            return (bases[node.head.ref]?.count ?? 0) <= 1
        }) else { return [] }
        return chain.count > 1 ? chain : []
    }
}
extension GitHubClient {
    func branchStack(repository: String, number: Int) async throws -> [Int] {
        struct Repository: Decodable, Sendable { let default_branch: String }
        async let info: Repository = request("/repos/\(repository)")
        async let seed: StackBranchPR = request("/repos/\(repository)/pulls/\(number)")
        let (metadata, first) = try await (info, seed)
        guard first.state == "open", first.belongs(to: repository), first.head.ref != metadata.default_branch else { return [] }
        func matches(_ parameter: String, branch: String) async throws -> [StackBranchPR] {
            var components = URLComponents()
            let value = parameter == "head" ? String(repository.split(separator: "/")[0]) + ":" + branch : branch
            components.queryItems = [URLQueryItem(name: "state", value: "open"), URLQueryItem(name: parameter, value: value)]
            let found: [StackBranchPR] = try await all("/repos/\(repository)/pulls?" + (components.percentEncodedQuery ?? ""))
            return found.filter { $0.state == "open" && $0.belongs(to: repository) && ($0.head.ref == branch && parameter == "head" || $0.base.ref == branch && parameter == "base") }
        }
        var nodes = [first], seen: Set<Int> = [first.number], current = first
        while current.base.ref != metadata.default_branch {
            let parents = try await matches("head", branch: current.base.ref)
            guard parents.count == 1, let parent = parents.first, seen.insert(parent.number).inserted, seen.count <= 50 else { return [] }
            nodes.append(parent); current = parent
        }
        // Walk down from the root too, so a sibling below the selected PR
        // cannot silently produce a different stack depending on which PR was opened.
        var downSeen: Set<Int> = [current.number]
        while true {
            let children = try await matches("base", branch: current.head.ref)
            if children.isEmpty { break }
            guard children.count == 1, let child = children.first, downSeen.insert(child.number).inserted else { return [] }
            if seen.insert(child.number).inserted { nodes.append(child) }
            guard seen.count <= 50 else { return [] }
            current = child
        }
        return StackDetection.branchNumbers(nodes, including: number, defaultBranch: metadata.default_branch)
    }
}

import Foundation

/// Resolve private GitHub attachments without forwarding the token to storage.
final class AttachmentRedirect: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
extension GitHubClient {
    static func isAttachment(_ url: URL) -> Bool {
        url.scheme == "https" && url.host?.lowercased() == "github.com" && url.path.hasPrefix("/user-attachments/assets/") && url.user == nil && url.password == nil
    }
    func attachmentCredential() async throws -> String {
        if let directory = cliDirectory {
            let data = try await Commands.run(try Commands.ghPath(), ["auth", "token", "--hostname", "github.com"], directory: directory)
            return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return token
    }
    static func attachmentURL(_ url: URL, credential: String, session: URLSession) async throws -> URL {
        guard isAttachment(url) else { throw GitHubFailure(message: "Invalid attachment URL.") }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("Bearer " + credential, forHTTPHeaderField: "Authorization")
        let (_, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse, [301, 302, 303, 307, 308].contains(response.statusCode),
              let location = response.value(forHTTPHeaderField: "Location"), let signed = URL(string: location), signed.scheme == "https" else {
            throw GitHubFailure(message: "Attachment preview unavailable. Open it in your browser.")
        }
        return signed
    }
}

import Foundation

private final class AttachmentProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        precondition(request.url?.host == "github.com", "The GitHub credential must never reach media storage")
        precondition(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-only")
        let response = HTTPURLResponse(url: request.url!, statusCode: 302, httpVersion: nil, headerFields: ["Location": "https://private-user-images.githubusercontent.com/fixture.png?signature=fixture"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
@MainActor func privateDescriptionAttachmentsUseSignedURLs() async throws {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [AttachmentProtocol.self]
    let session = URLSession(configuration: config, delegate: AttachmentRedirect(), delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    let url = URL(string: "https://github.com/user-attachments/assets/fixture")!
    let signed = try await GitHubClient.attachmentURL(url, credential: "test-only", session: session)
    precondition(signed.host == "private-user-images.githubusercontent.com")
    for value in ["http://github.com/user-attachments/assets/fixture", "https://github.com.evil.test/user-attachments/assets/fixture", "https://example.com/image.png"] {
        precondition(!GitHubClient.isAttachment(URL(string: value)!))
    }
    let html = DescriptionDocument.inline("![Private screenshot](\(url.absoluteString))")
    precondition(html.contains("data-private-src=") && !html.contains(" src=\"https://github.com/user-attachments"))
    precondition(!html.contains("test-only"))
}

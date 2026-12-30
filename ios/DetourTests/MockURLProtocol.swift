import Foundation
@testable import Detour

final class MockURLProtocol: URLProtocol {
    struct Stub {
        var status: Int
        var headers: [String: String]
        var body: Data
        var error: Error?
    }

    private static let lock = NSLock()
    private static var stubs: [String: Stub] = [:]
    private(set) static var requests: [URLRequest] = []

    static func reset() {
        lock.lock()
        stubs = [:]
        requests = []
        lock.unlock()
    }

    static func stub(_ method: String, _ path: String, status: Int, json: String, headers: [String: String] = [:]) {
        lock.lock()
        stubs[key(method, path)] = Stub(status: status, headers: headers, body: Data(json.utf8), error: nil)
        lock.unlock()
    }

    static func stubFailure(_ method: String, _ path: String, error: Error) {
        lock.lock()
        stubs[key(method, path)] = Stub(status: 0, headers: [:], body: Data(), error: error)
        lock.unlock()
    }

    static func recordedRequests() -> [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return requests
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let method = request.httpMethod ?? "GET"
        let path = request.url?.path.replacingOccurrences(of: "/v1", with: "") ?? ""
        var recorded = request
        if recorded.httpBody == nil, let stream = request.httpBodyStream {
            recorded.httpBody = Self.read(stream)
        }
        Self.lock.lock()
        Self.requests.append(recorded)
        let stub = Self.stubs[Self.key(method, path)]
        Self.lock.unlock()

        if let error = stub?.error {
            client?.urlProtocol(self, didFailWithError: error)
            return
        }
        guard let stub else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "http://127.0.0.1")!,
            statusCode: stub.status,
            httpVersion: "HTTP/1.1",
            headerFields: stub.headers
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: stub.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func key(_ method: String, _ path: String) -> String {
        "\(method.uppercased()) \(path)"
    }

    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: bufferSize)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }
}

enum TestSupport {
    static func makeClient() -> APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        return APIClient(baseURL: URL(string: "http://127.0.0.1:8787/v1")!, session: session)
    }

    static let profileJSON = """
    {"handle":"alex","interests":["outdoors","culture","creative"],"origin":"campus","minutes":60,"budgetCents":1500,"radiusM":2000,"stepFree":false}
    """

    static let meReadyJSON = """
    {"id":"11111111-1111-4111-8111-111111111111","profile":\(profileJSON)}
    """

    static let meNewJSON = """
    {"id":"11111111-1111-4111-8111-111111111111","profile":null}
    """

    static let loginJSON = """
    {"token":"tok_alex","expiresAt":"2027-01-16T18:00:00.000Z","me":\(meNewJSON)}
    """

    static let loginReadyJSON = """
    {"token":"tok_alex","expiresAt":"2027-01-16T18:00:00.000Z","me":\(meReadyJSON)}
    """
}

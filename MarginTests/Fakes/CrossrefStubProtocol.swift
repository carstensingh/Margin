// URLProtocol stubs that record the Crossref request and serve a scripted reply per subclass.
import Foundation

enum CrossrefStubReply {
    case http(status: Int, headers: [String: String], body: String)
    case failure(URLError.Code)
    case nothing
}

class CrossrefStubProtocol: URLProtocol {
    class var reply: CrossrefStubReply { .http(status: 200, headers: [:], body: "{}") }
    class var recorder: AsyncStream<URLRequest>.Continuation? { nil }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        type(of: self).recorder?.yield(request)
        switch type(of: self).reply {
        case .http(let status, let headers, let body):
            guard let url = request.url,
                  let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)
            else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        case .failure(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case .nothing:
            break
        }
    }

    override func stopLoading() {}
}

final class CrossrefOKStub: CrossrefStubProtocol {
    static let recorded = AsyncStream<URLRequest>.makeStream()
    static let body = """
    {"status":"ok","message":{"title":["Seed dispersal by carnivores"],"author":[{"given":"Ana","family":"Ruiz"}],\
    "container-title":["Ecology and Evolution"],"issued":{"date-parts":[[2021,3,1]]}}}
    """

    override class var reply: CrossrefStubReply { .http(status: 200, headers: [:], body: body) }
    override class var recorder: AsyncStream<URLRequest>.Continuation? { recorded.continuation }
}

final class CrossrefSilentStub: CrossrefStubProtocol {
    override class var reply: CrossrefStubReply { .nothing }
}

final class CrossrefNotFoundStub: CrossrefStubProtocol {
    override class var reply: CrossrefStubReply { .http(status: 404, headers: [:], body: "Resource not found.") }
}

final class CrossrefRateLimitedStub: CrossrefStubProtocol {
    override class var reply: CrossrefStubReply { .http(status: 429, headers: ["Retry-After": "120"], body: "") }
}

final class CrossrefServerErrorStub: CrossrefStubProtocol {
    override class var reply: CrossrefStubReply { .http(status: 503, headers: [:], body: "") }
}

final class CrossrefForbiddenStub: CrossrefStubProtocol {
    override class var reply: CrossrefStubReply { .http(status: 403, headers: [:], body: "") }
}

final class CrossrefBadJSONStub: CrossrefStubProtocol {
    override class var reply: CrossrefStubReply { .http(status: 200, headers: [:], body: "<html>busy</html>") }
}

final class CrossrefOfflineStub: CrossrefStubProtocol {
    override class var reply: CrossrefStubReply { .failure(.notConnectedToInternet) }
}

final class CrossrefTimeoutStub: CrossrefStubProtocol {
    override class var reply: CrossrefStubReply { .failure(.timedOut) }
}

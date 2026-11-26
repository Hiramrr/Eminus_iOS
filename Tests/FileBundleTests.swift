import XCTest
@testable import Eminus

/// Responde con el nombre del archivo como contenido; `falla` devuelve 404.
private final class FileHTTP: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    private static var requests: [URLRequest] = []
    static var seen: [URLRequest] { lock.lock(); defer { lock.unlock() }; return requests }
    static func reset() { lock.lock(); requests = []; lock.unlock() }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.lock(); Self.requests.append(request); Self.lock.unlock()
        let url = request.url!
        let status = url.lastPathComponent == "falla" ? 404 : 200
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/pdf"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(("contenido de " + url.lastPathComponent).utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@MainActor
final class FileBundleTests: XCTestCase {
    private func file(_ name: String, _ path: String) -> CampusFile {
        CampusFile(name: name, url: URL(string: "https://eminus.uv.mx/eminusapi/api/contenido/" + path)!)
    }

    func testSafeNamesStayInsideTheArchive() {
        XCTAssertEqual(FileBundle.safeName("../../etc/passwd"), "-..-etc-passwd")
        XCTAssertEqual(FileBundle.safeName("Tarea: 1/2.pdf"), "Tarea- 1-2.pdf")
        XCTAssertEqual(FileBundle.safeName("  ..  "), "archivo")
        XCTAssertEqual(FileBundle.safeName("línea\nnueva.docx"), "línea-nueva.docx")
        let long = FileBundle.safeName(String(repeating: "a", count: 300) + ".pdf")
        XCTAssertEqual(long.count, 120)
        XCTAssertTrue(long.hasSuffix(".pdf"))
    }

    func testRepeatedNamesGetANumber() {
        let entries = [
            FileBundle.Entry(file: file("Tarea.pdf", "1")),
            FileBundle.Entry(file: file("tarea.PDF", "2")),
            FileBundle.Entry(file: file("Tarea.pdf", "3")),
            FileBundle.Entry(file: file("Tarea.pdf", "4"), folder: "Unidad 1"),
            FileBundle.Entry(file: file("Notas", "5")),
            FileBundle.Entry(file: file("Notas", "6")),
        ]
        XCTAssertEqual(FileBundle.paths(for: entries),
                       ["Tarea.pdf", "tarea (2).PDF", "Tarea (3).pdf", "Unidad 1/Tarea.pdf", "Notas", "Notas (2)"])
    }

    func testNetworkQoSFollowsTaskPriority() {
        XCTAssertEqual(URLRequest.serviceType(for: .userInitiated), .responsiveData)
        XCTAssertEqual(URLRequest.serviceType(for: .high), .responsiveData)
        XCTAssertEqual(URLRequest.serviceType(for: .medium), .default)
        XCTAssertEqual(URLRequest.serviceType(for: .utility), .default)
        XCTAssertEqual(URLRequest.serviceType(for: .background), .background)
    }

    func testArchiveKeepsGoingWhenOneFileFails() async throws {
        FileHTTP.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FileHTTP.self]
        let api = EminusAPI(session: URLSession(configuration: config))
        let entries = [file("Guía.pdf", "1"), file("Guía.pdf", "2"), file("Rota.pdf", "falla"), file("Lectura.pdf", "3")]
            .map { FileBundle.Entry(file: $0) }
        var reported: [Int] = []
        let archive = try await FileBundle.archive(entries, title: "Redes: Unidad 1", token: "token", api: api) { reported.append($0) }

        XCTAssertEqual(archive.saved, 3)
        XCTAssertEqual(archive.failed, ["Rota.pdf"])
        XCTAssertEqual(reported, [1, 2, 3, 4])
        XCTAssertEqual(archive.url.lastPathComponent, "Redes- Unidad 1.zip")
        let bytes = try Data(contentsOf: archive.url)
        XCTAssertEqual(Array(bytes.prefix(2)), [0x50, 0x4B], "debe ser un ZIP")
        XCTAssertTrue(FileHTTP.seen.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer token" })
        XCTAssertTrue(FileHTTP.seen.allSatisfy { $0.networkServiceType == .responsiveData })
        try? FileManager.default.removeItem(at: archive.url.deletingLastPathComponent())
    }

    func testArchiveFailsWhenNothingDownloads() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FileHTTP.self]
        let api = EminusAPI(session: URLSession(configuration: config))
        do {
            _ = try await FileBundle.archive([FileBundle.Entry(file: file("Rota.pdf", "falla"))], title: "x", token: "token", api: api) { _ in }
            XCTFail("sin archivos no hay ZIP")
        } catch {
            XCTAssertEqual(error.localizedDescription, FileBundleError.nothingSaved.localizedDescription)
        }
    }
}

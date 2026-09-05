import Foundation
import MoCore
import XCTest

final class MoLocalSocketTests: XCTestCase {
    nonisolated func testListenerCanRestartImmediately() throws {
        let directory = makeDirectory()
        let socketPath = directory.appendingPathComponent("mo.sock").path
        defer { try? FileManager.default.removeItem(at: directory) }
        let server = makeServer(path: socketPath)
        defer { server.stop() }

        for _ in 0..<20 {
            try server.start()
            try server.start()
            let request = MoCompanionRequest(command: .status)
            XCTAssertEqual(try MoLocalSocketClient.send(request, path: socketPath).requestID, request.id)
            server.stop()
            server.stop()
            XCTAssertFalse(FileManager.default.fileExists(atPath: socketPath))
        }
    }

    nonisolated func testIdleListenerDoesNotRetainServer() throws {
        let directory = makeDirectory()
        let socketPath = directory.appendingPathComponent("mo.sock").path
        defer { try? FileManager.default.removeItem(at: directory) }
        var server: MoLocalSocketServer? = makeServer(path: socketPath)
        weak var releasedServer = server
        try server?.start()
        _ = try MoLocalSocketClient.send(MoCompanionRequest(command: .status), path: socketPath)

        server = nil
        // Allow the final event callback to return before checking deallocation.
        let deadline = Date().addingTimeInterval(1)
        while releasedServer != nil, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.005)
        }

        XCTAssertNil(releasedServer)
        XCTAssertFalse(FileManager.default.fileExists(atPath: socketPath))
        releasedServer?.stop()
    }

    nonisolated func testConcurrentClientsReceiveMatchingResponses() throws {
        let directory = makeDirectory()
        let socketPath = directory.appendingPathComponent("mo.sock").path
        defer { try? FileManager.default.removeItem(at: directory) }
        let server = makeServer(path: socketPath)
        try server.start()
        defer { server.stop() }

        DispatchQueue.concurrentPerform(iterations: 4) { _ in
            for _ in 0..<10 {
                let request = MoCompanionRequest(command: .status)
                do {
                    let response = try MoLocalSocketClient.send(request, path: socketPath)
                    XCTAssertTrue(response.success)
                    XCTAssertEqual(response.requestID, request.id)
                } catch {
                    XCTFail("Concurrent request failed: \(error)")
                }
            }
        }
    }

    nonisolated private func makeDirectory() -> URL {
        // Keep the Unix socket path below sockaddr_un's 104-byte limit.
        URL(fileURLWithPath: "/tmp").appendingPathComponent("MoTests.\(UUID().uuidString)")
    }

    nonisolated private func makeServer(path: String) -> MoLocalSocketServer {
        MoLocalSocketServer(path: path) { request in
            MoCompanionResponse(requestID: request.id, success: true, message: "ok")
        }
    }
}

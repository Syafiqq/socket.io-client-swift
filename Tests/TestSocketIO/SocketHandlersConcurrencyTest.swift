import Foundation
import XCTest
@testable import SocketIO

// on/off are reached from Rx subscriber threads while the handle queue dispatches events; the handler
// array must stay consistent and no registration may be lost.
class SocketHandlersConcurrencyTest: XCTestCase {
    private let n = 20_000

    // GBSocket.on(eventName:) registers a listener per Rx subscription, from Rx subscriber threads.
    func testConcurrentOnRegistersEveryHandler() {
        let socket = SocketManager(socketURL: URL(string: "http://localhost/")!).defaultSocket
        DispatchQueue.concurrentPerform(iterations: n) { i in
            socket.on("event-\(i)") { _, _ in }
        }
        XCTAssertEqual(socket.handlers.count, n, "a lost update means a listener that never fires")
    }

    // on/off from Rx threads (subscribe/dispose) while the handle queue dispatches events.
    func testOnOffWhileHandleQueueDispatches() {
        // Own handle queue: the default is the main queue, which this test blocks while waiting.
        let handleQueue = DispatchQueue(label: "handlers-test.handle")
        let manager = SocketManager(socketURL: URL(string: "http://localhost/")!, config: [.handleQueue(handleQueue)])
        let socket = manager.defaultSocket
        let stop = DispatchSemaphore(value: 0)
        manager.handleQueue.async {
            // keeps iterating `handlers` on the handle queue, as real incoming events do
            for _ in 0..<(self.n) { socket.handleEvent("event-1", data: [], isInternalMessage: true) }
            stop.signal()
        }
        DispatchQueue.concurrentPerform(iterations: n) { i in
            let id = socket.on("event-\(i % 50)") { _, _ in }
            socket.off(id: id)
        }
        XCTAssertEqual(stop.wait(timeout: .now() + 30), .success)
        XCTAssertEqual(socket.handlers.count, 0, "every handler added was removed")
    }
}

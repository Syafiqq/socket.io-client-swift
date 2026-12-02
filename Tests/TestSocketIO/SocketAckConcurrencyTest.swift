//
//  SocketAckConcurrencyTest.swift
//
//  The ack bookkeeping is reached from whatever thread calls emitWithAck(...).timingOut(...), while
//  executeAck/timeoutAck run on the handle queue. It must be safe without callers hopping queues.
//

import Foundation
import XCTest
@testable import SocketIO

class SocketAckConcurrencyTest: XCTestCase {
    private let iterations = 20_000

    func testAddAndExecuteAckConcurrentlyFiresEveryCallbackOnce() {
        let ackManager = SocketAckManager()
        let lock = NSLock()
        var fired = 0
        let callback: AckCallback = { _ in lock.lock(); fired += 1; lock.unlock() }

        for ack in 0..<iterations { ackManager.addAck(ack, callback: callback) }

        // Half the indices remove what was pre-added while the other half insert new acks.
        DispatchQueue.concurrentPerform(iterations: iterations * 2) { i in
            if i < iterations {
                ackManager.executeAck(i, with: [])
            } else {
                ackManager.addAck(i, callback: callback)
            }
        }
        for ack in iterations..<(iterations * 2) { ackManager.executeAck(ack, with: []) }

        XCTAssertEqual(fired, iterations * 2, "every ack must fire exactly once")
    }

    func testCreateOnAckHandsOutUniqueNumbersConcurrently() {
        let manager = SocketManager(socketURL: URL(string: "http://localhost/")!)
        let socket = manager.defaultSocket

        DispatchQueue.concurrentPerform(iterations: iterations) { _ in
            _ = socket.createOnAck(["event"])
        }

        // Starts at -1; a lost update (two threads reading the same value) leaves it short.
        XCTAssertEqual(socket.currentAck, iterations - 1, "ack numbers must not be duplicated")
    }
}

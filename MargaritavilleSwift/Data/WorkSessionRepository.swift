import Foundation
import Observation

protocol WorkSessionRepository: Sendable {
    func loadSnapshot() throws -> WorkSessionSnapshot?
    func save(snapshot: WorkSessionSnapshot) -> StorageWriteReceipt
}

/// Each full snapshot has its own receipt. The store observes only the newest one:
/// a late completion from a superseded write can never clear a newer failure.
@MainActor
@Observable
final class StorageWriteReceipt {
    private(set) var result: Result<Void, Error>?
    @ObservationIgnored private var observers: [(Result<Void, Error>) -> Void] = []

    var isPending: Bool { result == nil }

    var error: Error? {
        if case .failure(let error) = result { return error }
        return nil
    }

    private nonisolated init() {}

    /// Enqueue synchronously in call order. Only the completion hops to MainActor;
    /// launching a separate Task to submit each write could reorder snapshots.
    nonisolated static func enqueue(
        on queue: DispatchQueue,
        operation: @escaping @Sendable () throws -> Void
    ) -> StorageWriteReceipt {
        let receipt = StorageWriteReceipt()
        queue.async {
            let result = Result { try operation() }
            Task { @MainActor in receipt.resolve(result) }
        }
        return receipt
    }

    nonisolated static func completed(
        _ result: Result<Void, Error> = .success(())
    ) -> StorageWriteReceipt {
        let receipt = StorageWriteReceipt()
        Task { @MainActor in receipt.resolve(result) }
        return receipt
    }

    func wait() async throws {
        try await withCheckedThrowingContinuation { continuation in
            whenFinished { continuation.resume(with: $0) }
        }
    }

    func whenFinished(_ observer: @escaping (Result<Void, Error>) -> Void) {
        if let result {
            observer(result)
        } else {
            observers.append(observer)
        }
    }

    private func resolve(_ result: Result<Void, Error>) {
        self.result = result
        let callbacks = observers
        observers.removeAll()
        callbacks.forEach { $0(result) }
    }
}

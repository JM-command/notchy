import Foundation

public enum CaptureTimeoutError: Error, Equatable { case timedOut }

/// Course entre un travail et un délai. Contrairement à un groupe de tâches, le résultat revient dès le
/// délai écoulé même si le travail ne coopère pas à l'annulation (Vision peut rester bloqué : macshot #482).
public enum CaptureTimeout {
    public static func run<T: Sendable>(
        seconds: Double,
        work: @escaping @Sendable () async -> T
    ) async throws -> T {
        let gate = Gate<T>()
        return try await withCheckedThrowingContinuation { continuation in
            gate.install(continuation)
            let worker = Task.detached { gate.finish(.success(await work())) }
            Task.detached {
                try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
                if gate.finish(.failure(CaptureTimeoutError.timedOut)) { worker.cancel() }
            }
        }
    }

    private final class Gate<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<T, Error>?
        private var done = false

        func install(_ c: CheckedContinuation<T, Error>) { lock.lock(); continuation = c; lock.unlock() }

        /// Renvoie vrai si ce résultat est le premier.
        @discardableResult
        func finish(_ result: Result<T, Error>) -> Bool {
            lock.lock()
            guard !done, let c = continuation else { lock.unlock(); return false }
            done = true
            continuation = nil
            lock.unlock()
            c.resume(with: result)
            return true
        }
    }
}

import Foundation
import Darwin

/// Bounded capture of a pipe; readers run on GCD rather than Swift's cooperative executor.
private final class BoundedCapture: @unchecked Sendable {
    let pipe = Pipe()
    private let limit: Int
    private let tail: Bool
    private let lock = NSLock()
    private let finished = DispatchGroup()
    private var bytes = Data()
    private var truncated = false

    init(limit: Int, tail: Bool) { self.limit = limit; self.tail = tail }

    func begin() {
        finished.enter()
        DispatchQueue.global(qos: .utility).async { [self] in
            defer { finished.leave(); try? pipe.fileHandleForReading.close() }
            while let chunk = try? pipe.fileHandleForReading.read(upToCount: 16_384), !chunk.isEmpty {
                lock.lock()
                if tail {
                    bytes.append(chunk)
                    if bytes.count > limit { bytes = Data(bytes.suffix(limit)); truncated = true }
                } else {
                    let remaining = max(0, limit - bytes.count)
                    bytes.append(chunk.prefix(remaining))
                    if chunk.count > remaining { truncated = true }
                }
                lock.unlock()
            }
        }
        // Foundation duplicates the descriptor into the spawned child.
        try? pipe.fileHandleForWriting.close()
    }

    func finish() -> (Data, Bool) {
        // Do not leave a control operation stuck on an inherited pipe after child exit.
        let completed = finished.wait(timeout: .now() + 3) == .success
        if !completed { try? pipe.fileHandleForReading.close() }
        lock.lock(); defer { lock.unlock() }
        return (bytes, truncated || !completed)
    }
}

enum ProcessRunner {
    static func run(executable: URL, arguments: [String], environment: [String: String]? = nil,
                    captureOutput: Bool, timeout: TimeInterval?, persistentChild: Bool = false) throws -> Data {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if let environment { process.environment = environment }
        process.standardInput = FileHandle.nullDevice
        if persistentChild {
            // Do not give a live VM a pipe owned by the menu process: closing
            // TartStatus must not cause SIGPIPE in the running Tart process.
            // Redirect long-lived child output to /dev/null, so it cannot grow.
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw Tart.Failure(message: L10n.format("Tart завершился с кодом %@. Для подробного журнала повторите команду в терминале.", String(process.terminationStatus)))
            }
            return Data()
        }
        let stderr = BoundedCapture(limit: 8192, tail: true)
        let stdout = captureOutput ? BoundedCapture(limit: 4 * 1024 * 1024, tail: false) : nil
        process.standardError = stderr.pipe
        if let stdout { process.standardOutput = stdout.pipe } else { process.standardOutput = FileHandle.nullDevice }
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        try process.run()
        stderr.begin()
        stdout?.begin()
        var timedOut = false
        if let timeout, done.wait(timeout: .now() + timeout) == .timedOut {
            timedOut = true
            // Only short-lived read-only CLI clients are ever given a timeout.
            // Never terminate tart run, create, clone, or a VM.
            if process.isRunning { process.terminate() }
            if done.wait(timeout: .now() + 2) == .timedOut, process.isRunning {
                _ = Darwin.kill(process.processIdentifier, SIGKILL)
                _ = done.wait(timeout: .now() + 2)
            }
        } else if timeout == nil {
            done.wait()
        }
        let err = stderr.finish().0
        let captured = stdout?.finish()
        if timedOut { throw Tart.Failure(message: L10n.format("Tart не ответил вовремя: %@", arguments.first ?? L10n.text("команда"))) }
        guard !process.isRunning, process.terminationStatus == 0 else {
            let detail = String(decoding: err, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw Tart.Failure(message: detail.isEmpty ? L10n.text("Ошибка процесса Tart.") : String(detail.suffix(500)))
        }
        if let captured, captured.1 { throw Tart.Failure(message: L10n.text("Слишком большой или неполный ответ Tart.")) }
        return captured?.0 ?? Data()
    }
}

import Foundation

/// Ends the process when the main thread has not answered for `limit` seconds, so a hung Lampdown cannot keep the
/// screens dimmed: its overlays go with the process, as in the kill -9 test. A background thread posts a ping to the
/// main queue every 0.5 s and waits for it. DispatchTime does not count system sleep, so waking up is not a hang.
/// It cannot help when the whole process is stopped (SIGSTOP): then no thread runs.
enum Watchdog {
    static func start(limit: Double = 5) {
        let thread = Thread {
            while true {
                let answered = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { answered.signal() }
                if answered.wait(timeout: .now() + limit) == .timedOut {
                    NSLog("Lampdown watchdog: main thread did not answer for %.0f s, exiting", limit)
                    _exit(1)
                }
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
        thread.qualityOfService = .utility
        thread.start()
    }
}

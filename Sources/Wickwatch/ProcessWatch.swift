import Darwin
import Foundation

enum ProcessWatch {
    static func run(_ arguments: ArraySlice<String>) -> Int32 {
        guard arguments.count == 1, let text = arguments.first,
              text.utf8.allSatisfy({ (48...57).contains($0) }),
              let pid = pid_t(text), pid > 0, pid != getpid() else {
            FileHandle.standardError.write(Data("Usage: Wickwatch --wait-pid PID (another running process)\n".utf8))
            return EX_USAGE
        }

        let queue = kqueue()
        guard queue >= 0 else {
            perror("Wickwatch: cannot create process watcher")
            return EX_OSERR
        }
        defer { close(queue) }

        // Attach to this process once. The kernel keeps its exit event even if
        // the process exits while the assertion is being acquired or its PID is reused.
        var watch = kevent(ident: UInt(pid), filter: Int16(EVFILT_PROC),
                           flags: UInt16(EV_ADD | EV_ONESHOT), fflags: NOTE_EXIT, data: 0, udata: nil)
        guard kevent(queue, &watch, 1, nil, 0, nil) == 0 else {
            perror("Wickwatch: cannot watch PID \(pid)")
            return EX_UNAVAILABLE
        }

        let lease = PowerLease()
        guard lease.apply(awake: true, display: false) else {
            FileHandle.standardError.write(Data("Wickwatch: macOS declined the power assertion\n".utf8))
            return EX_OSERR
        }
        defer { lease.release() }

        var event = kevent()
        while kevent(queue, nil, 0, &event, 1, nil) == -1 {
            if errno != EINTR {
                perror("Wickwatch: process watcher failed")
                return EX_OSERR
            }
        }
        return EX_OK
    }
}

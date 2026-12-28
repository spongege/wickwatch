// Compile with the release optimizer and Policy.swift from the revision under test.
// Both revisions must run on the same machine and use the same fixtures.
import Foundation

@main
struct ScannerBenchmark {
    static func main() {
        let count = 2_048
        let iterations = 128
        let names = Set(ProcessScanner.known)
        // Two agent trees with shared build workers and unrelated processes.
        let parents = (0..<count).map { index in index == 0 ? 0 : (index - 1) / 2 + 1 }
        let executables = (0..<count).map { index -> String in
            switch index {
            case 6: return "codex"
            case 9: return "claude"
            default: return "worker-\(index % 29)"
            }
        }
        let lines = (0..<count).map { i in " \(i + 1) \(parents[i]) 0:00.25 /usr/local/bin/\(executables[i])" }
        let workload = (0...1).map { generation in
            (0..<count).map { i in
                ProcessRow(pid: i + 1, parent: parents[i], cpu: Double(generation) + 0.25, name: executables[i])
            }
        }

        measure("parse", rows: count, samples: iterations, expected: count * iterations) {
            var parsed = 0
            for _ in 0..<iterations {
                for line in lines where ProcessRow.parse(line[...]) != nil { parsed += 1 }
            }
            return parsed
        }
        for mode in [WatchMode.presence, .activity] {
            // Alternate snapshots. On every second activity sample CPU counters
            // drop (a reset), so only the rising half should match both trees.
            let expected = (mode == .presence ? iterations : iterations / 2) * 2
            measure(mode.rawValue, rows: count, samples: iterations, expected: expected) {
                var scanner = ProcessScanner()
                var matches = 0
                for pass in 0..<iterations {
                    matches += scanner.sample(workload[pass % 2], names: names, mode: mode).count
                }
                return matches
            }
        }
    }

    private static func measure(_ name: String, rows: Int, samples: Int, expected: Int, run: () -> Int) {
        let start = ProcessInfo.processInfo.systemUptime
        let result = run()
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        precondition(result == expected, "Invalid benchmark result for \(name): \(result), expected \(expected)")
        print("scanner workload=\(name) rows=\(rows) samples=\(samples) wall_ms=\(String(format: "%.2f", elapsed * 1000)) checksum=\(result)")
    }
}

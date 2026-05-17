import Darwin
import PomodoroCore

do {
    let results = try PomodoroDiagnostics.runAll()
    print("PomodoroChecks")
    for result in results {
        print("✓ \(result)")
    }
    print("全部诊断通过")
} catch {
    fputs("PomodoroChecks failed: \(error)\n", stderr)
    exit(1)
}

import Foundation

enum ProjectPaths {
    private static let fileManager = FileManager.default

    static let root: URL = {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser
        return base.appendingPathComponent("TomatoTimeClock", isDirectory: true)
    }()

    static let dataDirectory = root.appendingPathComponent("Data", isDirectory: true)
    static let exportsDirectory = root.appendingPathComponent("Exports", isDirectory: true)
    static let stateFile = dataDirectory.appendingPathComponent("pomodoro-state.json")
}

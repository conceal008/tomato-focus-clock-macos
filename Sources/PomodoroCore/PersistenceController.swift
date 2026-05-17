import Foundation

final class PersistenceController {
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let fileManager: FileManager

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    func load() -> AppData {
        do {
            let url = ProjectPaths.stateFile
            guard fileManager.fileExists(atPath: url.path) else {
                try createDirectories()
                return .empty
            }
            let data = try Data(contentsOf: url)
            return try decoder.decode(AppData.self, from: data)
        } catch {
            backupCorruptState()
            return .empty
        }
    }

    func save(_ data: AppData) {
        do {
            try createDirectories()
            let payload = try encoder.encode(data)
            try payload.write(to: ProjectPaths.stateFile, options: [.atomic])
        } catch {
            NSLog("PomodoroClock persistence save failed: \(error.localizedDescription)")
        }
    }

    func exportSessionsCSV(_ sessions: [FocusSession]) throws -> URL {
        try createDirectories()
        try fileManager.createDirectory(at: ProjectPaths.exportsDirectory, withIntermediateDirectories: true)
        let file = ProjectPaths.exportsDirectory
            .appendingPathComponent("focus-sessions-\(Formatters.fileStamp.string(from: Date())).csv")

        var lines = ["id,task,mode,start,end,planned_seconds,actual_seconds,status,score,tags,note"]
        for session in sessions.sorted(by: { $0.startTime < $1.startTime }) {
            let row = [
                session.id.uuidString,
                CSVWriter.escape(session.taskTitle),
                session.mode.title,
                ISO8601DateFormatter().string(from: session.startTime),
                ISO8601DateFormatter().string(from: session.endTime),
                "\(Int(session.plannedDuration))",
                "\(Int(session.actualDuration))",
                session.status.rawValue,
                session.focusScore.map(String.init) ?? "",
                CSVWriter.escape(session.tags.joined(separator: "|")),
                CSVWriter.escape(session.note)
            ]
            lines.append(row.joined(separator: ","))
        }

        try lines.joined(separator: "\n").data(using: .utf8)?.write(to: file, options: [.atomic])
        return file
    }

    func exportSessionsJSON(_ sessions: [FocusSession]) throws -> URL {
        try createDirectories()
        try fileManager.createDirectory(at: ProjectPaths.exportsDirectory, withIntermediateDirectories: true)
        let file = ProjectPaths.exportsDirectory
            .appendingPathComponent("focus-sessions-\(Formatters.fileStamp.string(from: Date())).json")
        let payload = try encoder.encode(sessions)
        try payload.write(to: file, options: [.atomic])
        return file
    }

    private func createDirectories() throws {
        try fileManager.createDirectory(at: ProjectPaths.dataDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: ProjectPaths.exportsDirectory, withIntermediateDirectories: true)
    }

    private func backupCorruptState() {
        let url = ProjectPaths.stateFile
        guard fileManager.fileExists(atPath: url.path) else { return }
        let backup = ProjectPaths.dataDirectory
            .appendingPathComponent("pomodoro-state-corrupt-\(Formatters.fileStamp.string(from: Date())).json")
        try? fileManager.moveItem(at: url, to: backup)
    }
}

// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "PomodoroClock",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "PomodoroClock", targets: ["PomodoroClock"]),
        .executable(name: "PomodoroChecks", targets: ["PomodoroChecks"]),
        .library(name: "PomodoroCore", targets: ["PomodoroCore"])
    ],
    targets: [
        .target(
            name: "PomodoroCore",
            swiftSettings: [
                .enableUpcomingFeature("BareSlashRegexLiterals")
            ]
        ),
        .executableTarget(
            name: "PomodoroClock",
            dependencies: ["PomodoroCore"]
        ),
        .executableTarget(
            name: "PomodoroChecks",
            dependencies: ["PomodoroCore"]
        )
    ]
)

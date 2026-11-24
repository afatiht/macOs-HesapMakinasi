// swift-tools-version:5.9
import PackageDescription

var targets: [Target] = [
    // Saf hesaplama çekirdeği: AppKit'e bağlı değildir, her platformda test edilebilir.
    .target(name: "HesapCore"),
    .testTarget(name: "HesapCoreTests", dependencies: ["HesapCore"]),
]

#if os(macOS)
targets.append(
    .executableTarget(
        name: "HesapMakinasi",
        dependencies: ["HesapCore"]
    )
)
#endif

let package = Package(
    name: "HesapMakinasi",
    platforms: [.macOS(.v13)],
    targets: targets
)

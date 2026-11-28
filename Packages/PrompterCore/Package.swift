// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "PrompterCore",
    platforms: [.macOS(.v15)],
    products: [.library(name: "PrompterCore", targets: ["PrompterCore"])],
    targets: [
        .target(name: "PrompterCore"),
        .testTarget(name: "PrompterCoreTests", dependencies: ["PrompterCore"],
                    resources: [.copy("Fixtures")]),
    ]
)

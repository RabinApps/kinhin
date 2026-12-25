mkdir -p __FOLDER__/Sources/BenchApp __FOLDER__/Sources/BenchLib
cat > __FOLDER__/Package.swift <<'KINHIN_BENCH_EOF'
// swift-tools-version:5.9
import PackageDescription
let package = Package(
    name: "BenchPkg",
    products: [.library(name: "BenchLib", targets: ["BenchLib"])],
    targets: [
        .target(name: "BenchLib"),
        .executableTarget(name: "BenchApp", dependencies: ["BenchLib"]),
    ])
KINHIN_BENCH_EOF
printf 'import BenchLib\nprint(gen0(1))\n' > __FOLDER__/Sources/BenchApp/main.swift

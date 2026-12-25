cat > __FOLDER__/Sources/BenchLib/Gen__INDEX__.swift <<'KINHIN_BENCH_EOF'
public func gen__INDEX__(_ x: Int) -> Int {
    var total = x
    for step in 0..<10 { total = total &* 31 &+ step &+ __INDEX__ }
    return total
}
KINHIN_BENCH_EOF

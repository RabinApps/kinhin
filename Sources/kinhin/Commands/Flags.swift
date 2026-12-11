import Foundation
import KinhinKit

// A tiny flag parser: --key value / --flag. Like `scanFlags`, it stops at a bare `--`: what follows is operands.
private func flagTokens(_ args: [String]) -> ArraySlice<String> {
    args.prefix { $0 != "--" }
}

func flag(_ name: String, in args: [String]) -> String? {
    let tokens = flagTokens(args)
    guard let idx = tokens.firstIndex(of: name), idx + 1 < tokens.endIndex else { return nil }
    return tokens[idx + 1]
}

func hasFlag(_ name: String, in args: [String]) -> Bool {
    flagTokens(args).contains(name)
}

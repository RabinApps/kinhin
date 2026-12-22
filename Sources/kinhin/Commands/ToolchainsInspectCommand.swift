import Foundation
import KinhinKit

/// `kinhin toolchains inspect [--project owner/name] [--ref REF] [--json]`: reads every repo the `projects:` config
/// selects, through the forge, and compares what each repo's files need with the toolchains it already declares.
/// The same inspection backs the app's Toolchains page.
enum ToolchainsInspectCommand {
    static func run(_ args: [String]) async {
        do {
            let config = try ConfigLoader.load()
            let report = await RepoInspector().inspect(config: config, ref: flag("--ref", in: args))
            let rows: [RepoInspection]
            if let project = flag("--project", in: args) {
                rows = report.repos.filter { $0.repository.lowercased() == project.lowercased() }
                guard !rows.isEmpty else {
                    throw ConfigError.invalid("\(project) is not selected by any projects: entry")
                }
            } else {
                rows = report.repos
            }
            if hasFlag("--json", in: args) {
                print(try CLIJSON.string(ReportDocument(summary: report.summary, repos: rows.map(RepoDocument.init))))
                return
            }
            if flag("--project", in: args) == nil {
                print(summaryLine(report.summary))
                print("")
                for row in rows { print(repoLine(row)) }
                if report.repos.isEmpty { print("  no repos selected: add a projects: entry to config.yaml") }
            } else {
                for row in rows { print(detailLines(row).joined(separator: "\n")) }
            }
        } catch {
            fail(error)
        }
    }

    static func summaryLine(_ summary: RepoInspectionSummary) -> String {
        "\(summary.repos) repos · \(summary.owners) owners · \(summary.withRepoFile) with .kinhin/config.yml · "
            + "\(summary.covered) covered · \(summary.missing) missing · \(summary.notInspected) not inspected"
    }

    static func repoLine(_ row: RepoInspection) -> String {
        let name = row.repository.padding(toLength: 30, withPad: " ", startingAt: 0)
        let state: String
        switch row.coverage {
        case .notInspected:
            if case .notInspected(let reason) = row.status { state = "not inspected: \(reason)" } else { state = "" }
        case .noRecommendations: state = "no recommendations"
        case .covered: state = "covered: \(recommended(row))"
        case .missing: state = "missing: \((row.missingSpecs + row.missingStacks).joined(separator: ", "))"
        }
        return "  \(name) \(state)"
    }

    static func detailLines(_ row: RepoInspection) -> [String] {
        var lines = ["repository:  \(row.repository)", "account:     \(row.account.isEmpty ? "-" : row.account)"]
        lines.append("config:      \(row.hasRepoFile ? ".kinhin/config.yml in the repo" : "projects: entry only")")
        lines.append("declared:    \(row.declaredSpecs.isEmpty ? "-" : row.declaredSpecs.joined(separator: ", "))")
        switch row.status {
        case .notInspected(let reason):
            lines.append("status:      not inspected: \(reason)")
        case .inspected:
            lines.append("status:      \(coverageWord(row.coverage))")
            if let detection = row.detection {
                lines.append("")
                lines.append(ToolchainsDetectCommand.evidenceTable(detection))
            }
        }
        return lines
    }

    static func coverageWord(_ coverage: RepoInspection.Coverage) -> String {
        switch coverage {
        case .notInspected: return "not inspected"
        case .noRecommendations: return "no recommendations"
        case .covered: return "covered"
        case .missing: return "missing"
        }
    }

    static func recommended(_ row: RepoInspection) -> String {
        let all = (row.detection?.specs ?? []) + (row.detection?.stacks ?? [])
        return all.isEmpty ? "-" : all.joined(separator: ", ")
    }
}

/// The JSON document `--json` prints.
private struct ReportDocument: Encodable {
    let summary: RepoInspectionSummary
    let repos: [RepoDocument]
}

private struct RepoDocument: Encodable {
    let repository: String
    let account: String
    let pattern: String
    let coverage: String
    let error: String?
    let hasRepoFile: Bool
    let declaredSpecs: [String]
    let declaredStacks: [String]
    let recommendedSpecs: [String]
    let recommendedStacks: [String]
    let missingSpecs: [String]
    let missingStacks: [String]

    init(_ row: RepoInspection) {
        repository = row.repository
        account = row.account
        pattern = row.pattern
        hasRepoFile = row.hasRepoFile
        declaredSpecs = row.declaredSpecs
        declaredStacks = row.declaredStacks
        recommendedSpecs = row.detection?.specs ?? []
        recommendedStacks = row.detection?.stacks ?? []
        missingSpecs = row.missingSpecs
        missingStacks = row.missingStacks
        switch row.coverage {
        case .notInspected: coverage = "not_inspected"
        case .noRecommendations: coverage = "no_recommendations"
        case .covered: coverage = "covered"
        case .missing: coverage = "missing"
        }
        if case .notInspected(let reason) = row.status { error = reason } else { error = nil }
    }
}

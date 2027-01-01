import Foundation

/// The CPUs and memory a job asks for in its `runs-on:` labels (`kinhin-cpu-8`, `kinhin-memory-16gb`), read only while
/// `job_resources:` is on. A value it leaves out is nil: the instance then gets the configured one.
public struct JobResources: Codable, Sendable, Equatable, Hashable {
    public var cpus: Int?
    public var memoryGB: Int?

    public init(cpus: Int? = nil, memoryGB: Int? = nil) {
        self.cpus = cpus
        self.memoryGB = memoryGB
    }

    enum Kind: String, Sendable, CaseIterable {
        case cpu
        case memory

        /// The label that asks for `value` of this kind.
        func label(_ value: Int) -> String {
            switch self {
            case .cpu: return "kinhin-cpu-\(value)"
            case .memory: return "kinhin-memory-\(value)gb"
            }
        }

        /// How the labels of this kind are written, for messages.
        var example: String { self == .cpu ? "kinhin-cpu-4" : "kinhin-memory-8gb" }
    }

    /// The labels that ask for exactly this, which the instance's runner registers with.
    var labels: [String] { [cpus.map(Kind.cpu.label), memoryGB.map(Kind.memory.label)].compactMap { $0 } }

    /// What it asks for, for messages: `8 CPUs and 16 GB of memory`.
    public var summary: String {
        [cpus.map { "\($0) CPU\($0 == 1 ? "" : "s")" }, memoryGB.map { "\($0) GB of memory" }].compactMap { $0 }
            .joined(separator: " and ")
    }

    /// What a job's size labels come to.
    enum Request: Sendable, Equatable {
        case valid(JobResources)
        /// Why the labels name no size.
        case invalid(String)

        var asked: JobResources? { if case .valid(let resources) = self { resources } else { nil } }
    }

    /// The largest number a label may hold: more is a typo, and far from overflowing any sum.
    private static let largestValue = 100_000

    /// The kind and value of a size label, however the forge spells it: Bitbucket has `kinhin.cpu.8`, Azure Pipelines
    /// `kinhin_cpu_8` and Buildkite `kinhin-cpu=8`. Nil for every other label.
    private static func parts(of label: String) -> (kind: Kind, value: Substring)? {
        let separators: Set<Character> = ["-", ".", "_", "="]
        for kind in Kind.allCases {
            let head = "kinhin-\(kind.rawValue)"
            guard label.count >= head.count else { continue }
            let start = label.prefix(head.count).lowercased().map { separators.contains($0) ? "-" : $0 }
            guard String(start) == head else { continue }
            let rest = label.dropFirst(head.count)
            guard let separator = rest.first else { return (kind, "") }
            if separators.contains(separator) { return (kind, rest.dropFirst()) }
        }
        return nil
    }

    /// Whether `label` asks for a size, a misspelled one included.
    static func isSizeLabel(_ label: String) -> Bool { parts(of: label) != nil }

    /// A size label as a `key=value` tag, the form a Buildkite agent query rule targets; nil for every other label.
    static func keyValueTag(forLabel label: String) -> String? {
        parts(of: label).map { "kinhin-\($0.kind.rawValue)=\($0.value)" }
    }

    private static func value(_ text: Substring, of kind: Kind) -> Int? {
        var digits = text
        if kind == .memory {
            guard text.hasSuffix("gb") else { return nil }
            digits = text.dropLast(2)
        }
        guard !digits.isEmpty, digits.first != "0", digits.allSatisfy({ $0.isASCII && $0.isNumber }),
            let value = Int(digits), value <= largestValue
        else { return nil }
        return value
    }

    /// Takes the size labels out of `labels`: the request they make (nil when there are none) and the other labels.
    static func read(_ labels: [String]) -> (request: Request?, others: [String]) {
        var asked = JobResources()
        var problem: String?
        var others: [String] = []
        var found = false
        for label in labels {
            guard let (kind, text) = parts(of: label) else {
                others.append(label)
                continue
            }
            found = true
            // Runners register the lowercase spelling, and some forges compare labels exactly.
            guard label == label.lowercased(), let value = value(text, of: kind) else {
                problem = problem ?? "'\(label.prefix(80))' is not a size: write it like \(kind.example)"
                continue
            }
            let earlier = kind == .cpu ? asked.cpus : asked.memoryGB
            if let earlier, earlier != value {
                problem = problem ?? "it asks for both \(kind.label(earlier)) and \(kind.label(value))"
            }
            if kind == .cpu { asked.cpus = value } else { asked.memoryGB = value }
        }
        guard found else { return (nil, labels) }
        return (problem.map { .invalid($0) } ?? .valid(asked), others)
    }

    /// Every label a fleet with these limits serves, which a forge that lists only matching jobs (Forgejo) is asked
    /// about: each value up to 64, then steps of 8.
    static func servedLabels(maxCPUs: Int, maxMemoryGB: Int) -> [String] {
        func values(upTo limit: Int) -> [Int] {
            guard limit > 0 else { return [] }
            return (1...limit).filter { $0 <= 64 || ($0 % 8 == 0 && $0 <= 1024) }
        }
        return values(upTo: maxCPUs).map(Kind.cpu.label) + values(upTo: maxMemoryGB).map(Kind.memory.label)
    }

    /// Whether a fleet that registers `served` reads size labels, so a job with one it does not serve is still its
    /// own to report.
    static func areServed(in served: some Sequence<String>) -> Bool { served.contains(Kind.cpu.label(1)) }
}

extension ForgeJob {
    /// This job with its size labels read into `resources`, so routing, images and placement see it without them.
    func readingResources() -> ForgeJob {
        guard !isAssigned, let labels, labels.contains(where: JobResources.isSizeLabel) else { return self }
        let (request, others) = JobResources.read(labels)
        var job = replacing(labels: others, runtimeHint: runtimeHint)
        job.resources = request
        job.sizeLabels = labels.filter(JobResources.isSizeLabel)
        return job
    }

    /// A copy with other labels and another runtime hint.
    func replacing(labels: [String]?, runtimeHint: RuntimeID?) -> ForgeJob {
        var job = ForgeJob(
            name: name, runnerName: runnerName, repository: repository, labels: labels, ref: ref, sha: sha,
            isFork: isFork, forkKnown: forkKnown, runtimeHint: runtimeHint, correlation: correlation,
            isAssigned: isAssigned)
        job.resources = resources
        job.sizeLabels = sizeLabels
        return job
    }
}

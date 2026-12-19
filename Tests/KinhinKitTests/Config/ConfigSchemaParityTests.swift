// The loader's verdicts are the Mac's: a Linux host also rejects every config without a `docker:` section.
#if os(macOS)
    import XCTest

    @testable import KinhinKit

    /// `docs/schema/config.schema.json` is the contract a second `config.yaml` loader is written against, so it has to
    /// match the Swift loader: whatever the loader accepts the schema accepts, and whatever the loader rejects the
    /// schema rejects too, unless the rule is one `docs/schema/README.md` says a JSON Schema cannot express.
    ///
    /// Regenerate the checked-in file with
    /// `KINHIN_UPDATE_CONFIG_SCHEMA=1 swift test --filter ConfigSchemaParityTests`.
    final class ConfigSchemaParityTests: XCTestCase {
        private static let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        private static let schemaFile = root.appendingPathComponent("docs/schema/config.schema.json")
        private static let fixtures = root.appendingPathComponent("Tests/Fixtures/config-schema")

        private func validator() throws -> SchemaValidator {
            SchemaValidator(schema: ConfigSchemaExport.export().schema)
        }

        private func loaderError(_ yaml: String) -> String? {
            do {
                _ = try ConfigLoader.parse(yaml)
                return nil
            } catch {
                return "\(error.localizedDescription)"
            }
        }

        private func yamlFiles(_ directory: URL) -> [URL] {
            let found =
                FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)?
                .compactMap { $0 as? URL } ?? []
            return found.filter { ["yml", "yaml"].contains($0.pathExtension) && !$0.path.contains("/.build/") }
                .sorted { $0.path < $1.path }
        }

        func testCheckedInSchemaIsTheExportedOne() throws {
            let (schema, problems) = ConfigSchemaExport.export()
            XCTAssertEqual(problems, [])
            let text = try schema.json(pretty: true) + "\n"
            if ProcessInfo.processInfo.environment["KINHIN_UPDATE_CONFIG_SCHEMA"] == "1" {
                try text.write(to: Self.schemaFile, atomically: true, encoding: .utf8)
            }
            let checkedIn = try String(contentsOf: Self.schemaFile, encoding: .utf8)
            XCTAssertEqual(
                checkedIn, text,
                "regenerate with KINHIN_UPDATE_CONFIG_SCHEMA=1 swift test --filter ConfigSchemaParityTests")
        }

        func testValidFixturesLoadAndValidate() throws {
            let validator = try validator()
            let files = yamlFiles(Self.fixtures.appendingPathComponent("valid"))
            XCTAssertFalse(files.isEmpty)
            for file in files {
                let yaml = try String(contentsOf: file, encoding: .utf8)
                XCTAssertNil(loaderError(yaml), file.lastPathComponent)
                XCTAssertEqual(validator.errors(in: try SchemaValue(yaml: yaml)), [], file.lastPathComponent)
            }
        }

        func testInvalidFixturesAreRejectedByBoth() throws {
            let validator = try validator()
            let files = yamlFiles(Self.fixtures.appendingPathComponent("invalid"))
            XCTAssertFalse(files.isEmpty)
            for file in files {
                for (index, yaml) in try documents(file).enumerated() {
                    let name = "\(file.lastPathComponent) #\(index)"
                    XCTAssertNotNil(loaderError(yaml), name)
                    XCTAssertNotEqual(validator.errors(in: try SchemaValue(yaml: yaml)), [], name)
                }
            }
        }

        /// Each file is named for a rule in the README: the loader rejects it, the schema cannot.
        func testLoaderOnlyFixturesShowWhatTheSchemaCannotExpress() throws {
            let validator = try validator()
            for file in yamlFiles(Self.fixtures.appendingPathComponent("loader-only")) {
                let rule = file.deletingPathExtension().lastPathComponent
                for (index, yaml) in try documents(file).enumerated() {
                    let why = try XCTUnwrap(loaderError(yaml), "\(rule) #\(index) loads")
                    XCTAssertTrue(LoaderOnlyRules.covers(why, rule: rule), "\(rule) #\(index): \(why)")
                    XCTAssertEqual(validator.errors(in: try SchemaValue(yaml: yaml)), [], "\(rule) #\(index)")
                }
            }
        }

        /// The one case where the loader accepts more: a newer `version:` turns unknown keys into warnings.
        func testNewerVersionIsStricterInTheSchema() throws {
            let yaml = "version: 2\nfrom_the_future: true\n"
            XCTAssertNil(loaderError(yaml))
            XCTAssertEqual(
                try validator().errors(in: try SchemaValue(yaml: yaml)), ["$.from_the_future: not allowed"])
        }

        func testEveryLoaderOnlyRuleIsDocumented() throws {
            let readme = try String(
                contentsOf: Self.root.appendingPathComponent("docs/schema/README.md"), encoding: .utf8)
            for rule in LoaderOnlyRules.all.keys {
                XCTAssertTrue(readme.contains("`\(rule)`"), "\(rule) is missing from docs/schema/README.md")
            }
        }

        /// Every YAML config checked in under `Tests/`, `examples/` and `templates/`, and the starter templates.
        /// Other YAML there (CI workflows, project files) is not a kinhin config.
        func testConfigsInTheRepositoryAgree() throws {
            let validator = try validator()
            var documents = [("starter template", ConfigLoader.template())]
            for directory in ["Tests", "examples", "templates"] {
                for file in yamlFiles(Self.root.appendingPathComponent(directory))
                where !file.path.hasPrefix(Self.fixtures.path) {
                    let yaml = try String(contentsOf: file, encoding: .utf8)
                    if isConfig(yaml) { documents.append((file.path, yaml)) }
                }
            }
            for (name, yaml) in documents { assertAgreement(yaml, validator, name) }
        }

        /// Most configs the tests load are string literals in the test sources. Those without interpolation are
        /// complete documents.
        func testConfigLiteralsInTheTestSourcesAgree() throws {
            let validator = try validator()
            let tests = Self.root.appendingPathComponent("Tests")
            let sources = FileManager.default.enumerator(at: tests, includingPropertiesForKeys: nil)?
                .compactMap { $0 as? URL }
                .filter { $0.pathExtension == "swift" && !$0.path.contains("/.build/") }
                .sorted { $0.path < $1.path }
            var count = 0
            for file in sources ?? [] {
                for (line, yaml) in literals(in: try String(contentsOf: file, encoding: .utf8)) where isConfig(yaml) {
                    count += 1
                    assertAgreement(yaml, validator, "\(file.lastPathComponent):\(line)")
                }
            }
            XCTAssertGreaterThan(count, 100, "the literal extraction stopped finding the tests' configs")
        }

        /// Changes one value of a valid fixture at a time (other types, limits, missing keys, unknown keys) and asks
        /// both sides about each result.
        func testMutationsOfValidFixturesAgree() throws {
            let validator = try validator()
            var failures: [String: String] = [:]
            for file in yamlFiles(Self.fixtures.appendingPathComponent("valid")) {
                let base = try SchemaValue(yaml: String(contentsOf: file, encoding: .utf8))
                for (path, document) in mutations(of: base, at: "$") {
                    let yaml = try document.json()
                    let loader = loaderError(yaml)
                    let schema = validator.errors(in: try SchemaValue(yaml: yaml))
                    if loader == nil, !schema.isEmpty {
                        failures["schema rejects what loads: \(schema.first ?? "")"] = "\(path) \(yaml)"
                    } else if let loader, schema.isEmpty, !LoaderOnlyRules.covers(loader) {
                        failures["undocumented rejection: \(loader)"] = "\(path) \(yaml)"
                    }
                }
            }
            XCTAssertEqual(
                failures.count, 0,
                failures.sorted { $0.key < $1.key }.prefix(40).map { "\($0.key)\n  \($0.value)" }
                    .joined(separator: "\n"))
        }

        /// Every key the schema has is set in some valid fixture, so the mutations reach all of them.
        func testValidFixturesSetEveryKey() throws {
            var set: Set<String> = []
            for file in yamlFiles(Self.fixtures.appendingPathComponent("valid")) {
                collect(try SchemaValue(yaml: String(contentsOf: file, encoding: .utf8)), ConfigSchema.root, "", &set)
            }
            var all: Set<String> = []
            keys(ConfigSchema.root, "", &all)
            // Removed keys take no value.
            let removed = all.filter { ["repo", "gitea", "forgejo"].contains($0) || $0.hasSuffix("toolchains.cache") }
            XCTAssertEqual(all.subtracting(set).subtracting(removed).sorted(), [])
        }

        // MARK: - Helpers

        private func assertAgreement(_ yaml: String, _ validator: SchemaValidator, _ name: String) {
            // Text that is not YAML has no JSON form to validate.
            guard let document = try? SchemaValue(yaml: yaml) else { return }
            let schema = validator.errors(in: document)
            if let why = loaderError(yaml) {
                if schema.isEmpty { XCTAssertTrue(LoaderOnlyRules.covers(why), "\(name): \(why)\n\(yaml)") }
            } else if document.object?["version"]?.number ?? 1 <= Double(ConfigLoader.currentVersion) {
                XCTAssertEqual(schema, [], "\(name)\n\(yaml)")
            }
        }

        /// Documents of a fixture file, separated by `---` lines.
        private func documents(_ file: URL) throws -> [String] {
            try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n---\n")
        }

        private func isConfig(_ yaml: String) -> Bool {
            guard let object = (try? SchemaValue(yaml: yaml))?.object else { return false }
            let keys = object.keys.filter { !$0.hasPrefix(ConfigSchema.userPrefix) }
            return object["accounts"] != nil || (!keys.isEmpty && keys.allSatisfy(ConfigSchema.root.keys.contains))
        }

        /// The `"""` literals without interpolation, unindented, with the line each opens on.
        private func literals(in source: String) -> [(Int, String)] {
            var found: [(Int, String)] = []
            var body: [Substring]?
            var start = 0
            for (index, line) in source.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let trimmed = line.drop { $0 == " " }
                if let lines = body {
                    guard trimmed.hasPrefix("\"\"\"") else {
                        body?.append(line)
                        continue
                    }
                    let indent = line.count - trimmed.count
                    let text = lines.map { String($0.dropFirst(indent)) }.joined(separator: "\n")
                    if !text.contains("\\") { found.append((start, text + "\n")) }
                    body = nil
                } else if line.hasSuffix("\"\"\"") {
                    body = []
                    start = index + 1
                }
            }
            return found
        }

        private static let probes: [SchemaValue] = [
            nil, true, false, 0, 1, -1, 2, 9, 100_000_000, .double(1.5), "", " ", "x", "4", "-x", "a b", "X/y",
            "off", "none", "auto", "yes", [], ["x"], [""], [nil], [:], ["x": 1],
        ]

        private func mutations(of value: SchemaValue, at path: String) -> [(String, SchemaValue)] {
            var result = Self.probes.map { (path, $0) }
            if let object = value.object {
                result.append(("\(path) +unknown", .object(object.merging(["zzz_unknown": 1]) { old, _ in old })))
                for (key, item) in object {
                    var without = object
                    without[key] = nil
                    result.append(("\(path) -\(key)", .object(without)))
                    for (inner, mutated) in mutations(of: item, at: "\(path).\(key)") {
                        var copy = object
                        copy[key] = mutated
                        result.append((inner, .object(copy)))
                    }
                }
            } else if let array = value.array {
                for (index, item) in array.enumerated() {
                    result.append(("\(path)[\(index)] twice", .array(array + [item])))
                    for (inner, mutated) in mutations(of: item, at: "\(path)[\(index)]") {
                        var copy = array
                        copy[index] = mutated
                        result.append((inner, .array(copy)))
                    }
                }
            }
            return result
        }

        private func keys(_ schema: ConfigSchema, _ path: String, _ found: inout Set<String>) {
            for key in schema.keys {
                let full = path.isEmpty ? key : "\(path).\(key)"
                found.insert(full)
                switch schema.children[key] {
                case .object(let child), .list(let child), .map(let child): keys(child, full, &found)
                case nil: break
                }
            }
        }

        private func collect(_ value: SchemaValue, _ schema: ConfigSchema, _ path: String, _ found: inout Set<String>) {
            for (key, item) in value.object ?? [:] {
                let full = path.isEmpty ? key : "\(path).\(key)"
                found.insert(full)
                switch schema.children[key] {
                case .object(let child): collect(item, child, full, &found)
                case .list(let child): for entry in item.array ?? [] { collect(entry, child, full, &found) }
                case .map(let child):
                    for entry in (item.object ?? [:]).values { collect(entry, child, full, &found) }
                case nil: break
                }
            }
        }
    }
#endif

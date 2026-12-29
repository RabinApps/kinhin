#if canImport(Darwin)  // `chflags` and ACLs
    import XCTest

    @testable import KinhinKit

    /// The parts of the cleaning script that remove files, run for real as this user on a scratch folder. The whole
    /// script is never run here, since it ends every process of its user.
    ///
    /// The real Darwin folders are out of reach twice over: a stand-in `getconf` names the folder, and `roots` lets
    /// only the scratch one through. The live attack is `SandboxUserHostileLiveTests.testLockedFilesDoNotSurviveARun`.
    final class SandboxUserCleanScriptTests: XCTestCase {
        private var scratch: URL!
        /// Stands in for `/private/var/folders`, and `link` for `/var/folders`.
        private var folders: URL { scratch.appendingPathComponent("private/folders") }
        private var link: URL { scratch.appendingPathComponent("folders") }
        private var user: URL { folders.appendingPathComponent("ab/c_d+e") }
        private var temp: URL { user.appendingPathComponent("T") }
        private var outside: URL { scratch.appendingPathComponent("outside") }
        private var kept: URL { outside.appendingPathComponent("kept") }

        override func setUp() async throws {
            // The space and the quote are there for the script's own quoting.
            scratch = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
                .appendingPathComponent("kinhin clean's \(UUID().uuidString)", isDirectory: true)
            for folder in [temp, user.appendingPathComponent("C"), user.appendingPathComponent("X"), outside] {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            }
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folders)
            try Data("keep".utf8).write(to: kept)
            let listed = try await bash("/bin/chmod +a 'everyone deny delete' \(ShellWord.singleQuoted(outside.path))")
            XCTAssertTrue(listed.succeeded, listed.stderr)
        }

        override func tearDown() async throws {
            // What a failed test left is still locked. Not with the code under test.
            let path = ShellWord.singleQuoted(scratch.path)
            _ = try await bash(
                """
                /usr/bin/find -P \(path) -exec /usr/bin/chflags -h nouchg {} \\; -exec /bin/chmod -h u+rwx {} \\; \\
                  -exec /bin/chmod -h -N {} \\;
                """)
            try FileManager.default.removeItem(at: scratch)
        }

        private func bash(_ script: String) async throws -> ShellResult {
            try await Shell().run(
                ["/bin/bash", "--noprofile", "--norc", "-s"], input: Data(script.utf8), cwd: nil, timeout: 60)
        }

        /// Runs the Darwin part with a `getconf` that answers `temp` (the cache folder is always the scratch one).
        private func cleanDarwin(temp answer: String, before: String = "") async throws -> ShellResult {
            let getconf = scratch.appendingPathComponent("getconf")
            try """
            #!/bin/sh
            case "$1" in
              DARWIN_USER_TEMP_DIR) printf '%s\\n' \(ShellWord.singleQuoted(answer)) ;;
              DARWIN_USER_CACHE_DIR) printf '%s\\n' \(ShellWord.singleQuoted(link.path + "/ab/c_d+e/C/")) ;;
            esac
            """.write(to: getconf, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: getconf.path)
            let lines = SandboxUserScripts.darwinLines(getconf: getconf.path, roots: [link.path, folders.path])
            return try await bash(([before] + lines + ["echo finished"]).joined(separator: "\n"))
        }

        /// A file no plain delete removes: locked, in a locked folder that denies deletion and cannot be entered.
        private func plantLocked(in folder: URL) async throws {
            let locked = folder.appendingPathComponent("deep/locked")
            let path = ShellWord.singleQuoted(locked.path)
            let planted = try await bash(
                """
                set -e
                /bin/mkdir -p \(path); echo DECOY > \(path)/file
                /bin/ln -s \(ShellWord.singleQuoted(outside.path)) \(path)/link
                /bin/chmod +a 'everyone deny delete,delete_child' \(path)
                /bin/chmod -h +a 'everyone deny delete' \(path)/link
                /usr/bin/chflags uchg \(path)/file; /usr/bin/chflags -h uchg \(path)/link
                /bin/chmod 000 \(path); /usr/bin/chflags uchg \(path)
                """)
            XCTAssertTrue(planted.succeeded, planted.stderr)
            let plain = try await bash("/bin/rm -rf \(ShellWord.singleQuoted(folder.path))/deep")
            XCTAssertFalse(plain.succeeded, "positive control: a plain delete must not remove it")
        }

        /// What the planted links lead to keeps its contents and its ACL.
        private func assertOutsideIsUntouched(file: StaticString = #filePath, line: UInt = #line) async throws {
            XCTAssertEqual(try String(contentsOf: kept, encoding: .utf8), "keep", file: file, line: line)
            let listed = try await bash("/bin/ls -lde \(ShellWord.singleQuoted(outside.path))")
            XCTAssertTrue(listed.stdout.contains("deny delete"), listed.stdout, file: file, line: line)
        }

        // MARK: - Darwin folders

        func testALockedFileInALockedFolderIsRemovedFromBothFolders() async throws {
            try await plantLocked(in: temp)
            try await plantLocked(in: user.appendingPathComponent("C"))
            try await plantLocked(in: user.appendingPathComponent("X"))
            let result = try await cleanDarwin(temp: link.path + "/ab/c_d+e/T/")
            XCTAssertTrue(result.succeeded, result.stderr)
            XCTAssertEqual(
                result.stdout, "\(SandboxUserScripts.darwinTempPrefix)\(link.path)/ab/c_d+e/T/\nfinished\n")
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: temp.path), [])
            XCTAssertEqual(
                try FileManager.default.contentsOfDirectory(atPath: user.appendingPathComponent("C").path), [])
            XCTAssertEqual(
                try FileManager.default.contentsOfDirectory(atPath: user.appendingPathComponent("X").path), ["deep"],
                "only the two folders are emptied")
            try await assertOutsideIsUntouched()
        }

        func testUnexpectedPathsAreSkippedUntouched() async throws {
            let file = temp.appendingPathComponent("file")
            try Data().write(to: file)
            let unexpected = [
                "", "/", "undefined", outside.path, folders.path, folders.path + "/", folders.path + "//",
                folders.path + "/ab", user.path + "/", user.path + "/X/", folders.path + "//T",
                temp.path + "/../../../../../outside", folders.path + "/../../outside/T", temp.path + "/./../T",
                "ab/c_d+e/T",
            ]
            for path in unexpected {
                let result = try await cleanDarwin(temp: path)
                XCTAssertEqual(result.stdout, "finished\n", "a path that was not emptied is not reported: \(path)")
                XCTAssertTrue(result.succeeded, "\(path): \(result.stderr)")
                XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), path)
                try await assertOutsideIsUntouched()
            }
        }

        func testLeftoversInTheTempFolderFail() async throws {
            try Data().write(to: temp.appendingPathComponent("file"))
            // Bash looks a function up before a path, so this `find` is the script's, and deletes nothing.
            let find = """
                function /usr/bin/find { case "$*" in *-delete*) return 0 ;; esac; command /usr/bin/find "$@"; }
                """
            let result = try await cleanDarwin(temp: temp.path, before: find)
            XCTAssertEqual(result.exitCode, 95)
            XCTAssertTrue(result.stderr.contains("not empty"), result.stderr)
            XCTAssertEqual(result.stdout, "", "a folder that is not clean is not handed to a run")
        }

        /// The sandbox refuses this to a run (the live suite tries it); the script does not rely on that.
        func testALinkInPlaceOfTheFolderIsReplacedAndNotFollowed() async throws {
            try FileManager.default.removeItem(at: temp)
            try FileManager.default.createSymbolicLink(at: temp, withDestinationURL: outside)
            let locked = try await bash("/usr/bin/chflags -h uchg \(ShellWord.singleQuoted(temp.path))")
            XCTAssertTrue(locked.succeeded, locked.stderr)
            let result = try await cleanDarwin(temp: temp.path + "/")
            XCTAssertTrue(result.succeeded, result.stderr)
            try await assertOutsideIsUntouched()
            let type = try FileManager.default.attributesOfItem(atPath: temp.path)[.type] as? FileAttributeType
            XCTAssertEqual(type, .typeDirectory)
        }

        func testALockedFileInPlaceOfTheFolderIsReplaced() async throws {
            let path = ShellWord.singleQuoted(temp.path)
            let planted = try await bash(
                """
                set -e
                /bin/rmdir \(path); echo DECOY > \(path)
                /bin/chmod +a 'everyone deny delete' \(path); /bin/chmod 000 \(path); /usr/bin/chflags uchg \(path)
                """)
            XCTAssertTrue(planted.succeeded, planted.stderr)
            let result = try await cleanDarwin(temp: temp.path + "/")
            XCTAssertTrue(result.succeeded, result.stderr)
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: temp.path), [])
        }

        func testTheFolderIsPrivateAgain() async throws {
            try FileManager.default.setAttributes([.posixPermissions: 0o777], ofItemAtPath: temp.path)
            let result = try await cleanDarwin(temp: temp.path)
            XCTAssertTrue(result.succeeded, result.stderr)
            let mode = try FileManager.default.attributesOfItem(atPath: temp.path)[.posixPermissions] as? Int
            XCTAssertEqual(mode, 0o700)
        }

        // MARK: - The linker's folders

        func testLockedLinkerFoldersAreRemovedAndNothingElse() async throws {
            let shared = scratch.appendingPathComponent("tmp")
            let manager = FileManager.default
            try await plantLocked(in: shared.appendingPathComponent("TemporaryDirectory.a b"))
            try manager.createSymbolicLink(
                at: shared.appendingPathComponent("TemporaryDirectory.link"), withDestinationURL: outside)
            try Data().write(to: shared.appendingPathComponent("other"))
            let script = SandboxUserScripts.linkerScratchLines(in: shared.path).joined(separator: "\n")
            for _ in 1...2 {  // The second time there is nothing to find.
                let result = try await bash(script)
                XCTAssertTrue(result.succeeded, result.stderr)
                XCTAssertEqual(try manager.contentsOfDirectory(atPath: shared.path), ["other"])
            }
            try await assertOutsideIsUntouched()
        }

        // MARK: - The whole script

        func testAFolderThatCannotBeReadDoesNotCountAsEmpty() async throws {
            let missing = ShellWord.singleQuoted(scratch.path + "/missing")
            let result = try await bash(SandboxUserScripts.requireEmptyLine(word: missing, name: "it"))
            XCTAssertEqual(result.exitCode, 95)
        }

        func testTheWholeScriptHasThesePartsWithTheRealPaths() {
            let account = SandboxUserAccount(
                index: 1, name: "_kinhinsb1", uid: 451, gid: 450, home: "/home", lockFile: "/lock")
            let script = SandboxUserScripts.clean(account)
            XCTAssertTrue(script.contains(SandboxUserScripts.darwinLines().joined(separator: "\n")))
            XCTAssertTrue(script.contains(SandboxUserScripts.linkerScratchLines().joined(separator: "\n")))
            XCTAssertTrue(script.contains("/usr/bin/getconf"))
            XCTAssertTrue(script.contains("'/var/folders'/?*/?*/[TC]|'/private/var/folders'/?*/?*/[TC])"), script)
            XCTAssertTrue(script.contains("'/private/tmp'/TemporaryDirectory.*"), script)
        }
    }
#endif

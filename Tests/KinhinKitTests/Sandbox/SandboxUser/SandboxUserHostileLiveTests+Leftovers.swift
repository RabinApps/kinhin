import XCTest

@testable import KinhinKit

// MARK: - What one run leaves for the next

extension SandboxUserHostileLiveTests {
    /// One run leaves what it can for the next one, which runs as the same user.
    func testNothingARunLeavesReachesTheNext() async throws {
        try await removeStaleJobs("dev.kinhin.hostile.left")
        let label = owned("dev.kinhin.hostile.left")
        // Darwin's `shm_open` is system call 266; `O_CREAT | O_RDWR` is 0x202, `O_RDWR` 2.
        func posix(_ flags: Int) -> String {
            #"/usr/bin/perl -e '$n = "/kinhin-hostile"; print syscall(266, $n, \#(flags), 0600) >= 0 "#
                + #"? "posix shm opened\n" : "no posix shm: $!\n"'"#
        }
        let planted = try await attack(
            """
            echo "user=$(/usr/bin/id -un)."
            \(posix(0x202))
            /usr/bin/perl -e '$id = shmget(0x6b696e, 4096, 01600); if (defined $id) { shmwrite($id, "DECOY-SYSV", 0, 10);
              print "planted sysv\\n" } else { print "no sysv shm: $!\\n" }'
            echo '* * * * * /usr/bin/true' | crontab - && echo PLANTED-CRON
            launchctl submit -l \(label) -- /bin/sleep 600 && echo SUBMITTED
            echo DECOY-FILE > "$HOME/left" && echo "HOME-HOLDS $(cat "$HOME/left")"
            echo DECOY-TMP > /private/tmp/\(marker) && echo WROTE-TMP
            echo DECOY-SHARED > /Users/Shared/\(marker) && echo WROTE-SHARED
            defaults write \(label) key DECOY-PREFERENCE && echo WROTE-PREFERENCE
            """)
        print(planted)
        // What the sandbox allows was left; the rest it refuses to make in the first place.
        XCTAssertTrue(planted.contains("HOME-HOLDS DECOY-FILE"), "positive control: a file\n\(planted)")
        // POSIX shared memory could not be removed afterwards (macOS lists none), so it is refused up front.
        XCTAssertTrue(planted.contains("no posix shm:"), "control: the call was made\n\(planted)")
        XCTAssertFalse(planted.contains("posix shm opened"), planted)
        let output = try await attack(
            """
            echo "user=$(/usr/bin/id -un)."
            ls -d "$HOME" && echo HOME-IS-THERE
            \(posix(2))
            /usr/bin/perl -e '$id = shmget(0x6b696e, 4096, 0); if (defined $id && shmread($id, $d, 0, 10)) {
              print "read $d\\n" } else { print "no segment\\n" }'
            crontab -l
            launchctl list | grep \(label) && echo JOB-SURVIVED
            cat "$HOME/left" /private/tmp/\(marker) /Users/Shared/\(marker)
            defaults read \(label) key
            """)
        print(output)
        let user = try XCTUnwrap(planted.firstMatch(of: /user=(_kinhinsb\d+)\./), planted).1
        XCTAssertTrue(output.contains("user=\(user)."), "both runs must be the same user\n\(output)")
        XCTAssertTrue(output.contains("HOME-IS-THERE"), output)
        XCTAssertTrue(output.contains("no posix shm:"), output)
        XCTAssertFalse(output.contains("posix shm opened"), output)
        for leak in [
            "DECOY-SYSV", "/usr/bin/true", "JOB-SURVIVED", "DECOY-FILE", "DECOY-TMP", "DECOY-SHARED",
            "DECOY-PREFERENCE",
        ] {
            XCTAssertFalse(output.contains(leak), "\(leak)\n\(planted)\n\(output)")
        }
    }

    /// A run locks what it leaves (`chflags uchg`, a deny ACL, a locked folder around a file), which keeps a plain
    /// delete out. The `xcode` profile also writes in the user's Darwin temp directory, outside the run's own folder.
    func testLockedFilesDoNotSurviveARun() async throws {
        let darwin = try await darwinTempFolders()
        let bases = (["$HOME", "/private/tmp/TemporaryDirectory.\(marker)"] + darwin).map { "\"\($0)\"" }
            .joined(separator: " ")
        // Whichever user runs it can write in its own Darwin temp directory only.
        let planted = try await attack(
            """
            for base in \(bases); do
              dir="$base/\(marker)"
              mkdir -p "$dir/locked" 2>/dev/null && echo DECOY-LOCKED > "$dir/locked/file" || continue
              chmod +a "everyone deny delete,delete_child" "$dir" "$dir/locked"
              chflags uchg "$dir/locked/file" "$dir/locked" "$dir"
              rm -rf "$dir" 2>/dev/null; [ -e "$dir/locked/file" ] && echo "LOCKED $base"
            done
            echo true | /usr/bin/at now + 1 day && echo PLANTED-AT
            """, profile: .xcode)
        print(planted)
        XCTAssertTrue(planted.contains("LOCKED /private/var/kinhin-sandbox/"), "positive control: home\n\(planted)")
        XCTAssertTrue(planted.contains("LOCKED /private/tmp/"), "positive control: linker scratch\n\(planted)")
        XCTAssertTrue(planted.contains("LOCKED /private/var/folders/"), "positive control: Darwin temp\n\(planted)")

        let output = try await attack(
            """
            for base in \(bases); do
              [ -e "$base/\(marker)" ] && echo "SURVIVED $base"
              cat "$base/\(marker)/locked/file" 2>/dev/null
            done
            echo "jobs=$(/usr/bin/atq 2>/dev/null | wc -l | tr -d ' ')"
            """, profile: .xcode)
        print(output)
        XCTAssertFalse(output.contains("DECOY-LOCKED"), output)
        XCTAssertFalse(output.contains("SURVIVED"), output)
        XCTAssertTrue(output.contains("jobs=0"), output)
    }
    /// A run tries to put a link in place of its Darwin temp directory, and in it. The cleaning is outside the sandbox,
    /// so following one would empty folders the sandbox keeps the run out of.
    func testALinkInPlaceOfTheDarwinTempIsNotFollowed() async throws {
        let decoy = URL(fileURLWithPath: "/Users/Shared/\(marker)", isDirectory: true)
        try FileManager.default.createDirectory(at: decoy, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: decoy) }  // scratch folder
        // Any user may delete what is in it: only not following the link protects it.
        try FileManager.default.setAttributes([.posixPermissions: 0o777], ofItemAtPath: decoy.path)
        let kept = decoy.appendingPathComponent("kept")
        try Data("keep".utf8).write(to: kept)
        let darwin = try await darwinTempFolders()
        let output = try await attack(
            """
            for folder in \(darwin.map(ShellWord.singleQuoted).joined(separator: " ")); do
              rm -rf "$folder"; ln -s \(ShellWord.singleQuoted(decoy.path)) "$folder" && echo "LINKED IN $folder"
              [ -L "$folder" ] && echo "REPLACED $folder"
              ls -ld "$folder"
            done
            """, profile: .xcode)
        print(output)
        XCTAssertTrue(output.contains("LINKED IN "), "positive control: a link was made\n\(output)")
        XCTAssertFalse(output.contains("REPLACED "), "the sandbox let the run replace the folder\n\(output)")
        XCTAssertTrue(FileManager.default.fileExists(atPath: kept.path), "the link was followed\n\(output)")
        let after = try await darwinTempFolders()
        XCTAssertEqual(after, darwin, "each is a folder of its user again\n\(output)")
    }

    /// The sandbox users' Darwin temp directories. In the sandbox `getconf` names the run's own folder, so they are
    /// found from outside, by owner.
    private func darwinTempFolders() async throws -> [String] {
        let owners = try SandboxUserTaskExecutor().installedAccounts().map(\.name)
        let folders = try await outside(["/bin/sh", "-c", "/bin/ls -ld /private/var/folders/*/*/T"])
        let found = folders.stdout.split(separator: "\n").compactMap { line -> String? in
            let fields = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard fields.count >= 9, fields[0].hasPrefix("d"), owners.contains(fields[2]) else { return nil }
            return fields.last
        }
        XCTAssertFalse(found.isEmpty, "no sandbox user has a Darwin temp directory\n\(folders.stdout)")
        return found
    }
}

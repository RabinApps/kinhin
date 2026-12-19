import Foundation
import KinhinKit

/// Localized messages for the `TaskError`s shown in the Tasks flow. KinhinKit keeps English descriptions for the CLI;
/// the app maps each case and every structured reason through its String Catalog.
enum TaskErrorText {
    static func message(for error: Error) -> String {
        guard let error = error as? TaskError else { return error.localizedDescription }
        return message(for: error)
    }

    static func message(for error: TaskError) -> String {
        switch error {
        case .invalidCron(let problem):
            let reason = cronText(problem)
            return String(
                localized: "invalid cron expression: \(reason)", bundle: .l10n,
                comment: "Task error: the cron schedule is invalid; %@ is why")
        case .invalidDuration(let raw):
            return String(
                localized: "invalid duration '\(raw)': use a number and a unit, such as 90s, 30m, 6h or 1d",
                bundle: .l10n,
                comment:
                    "Task error: the schedule duration cannot be read; %@ is the typed value. Keep 90s, 30m, 6h and 1d as examples."
            )
        case .invalidTimeZone(let name):
            return String(
                localized: "unknown time zone '\(name)': use an IANA name such as Europe/London", bundle: .l10n,
                comment: "Task error: %@ is the time zone name. Keep IANA and Europe/London verbatim.")
        case .unknownTask(let name):
            return String(
                localized: "no task named '\(name)' (tasks: in the config)", bundle: .l10n,
                comment: "Task error: %@ is the task name. Keep tasks: and config verbatim.")
        case .duplicateTask(let name):
            return String(
                localized: "a task named '\(name)' already exists", bundle: .l10n,
                comment: "Task error: %@ is the task name that is already in the config")
        case .isolationUnavailable(let isolation, _):
            return String(
                localized:
                    "isolation '\(isolation.rawValue)' needs a VM, a microVM or the sandbox, and on a Mac all Docker containers share one VM; the task was not run. Use runtime: tart or container, or accept the shared kernel with isolation: shared",
                bundle: .l10n,
                comment:
                    "Task error: %@ is the isolation name (strict, shared or sandboxed). Keep VM, Docker, runtime, tart, container and isolation: shared verbatim."
            )
        case .sandbox(let problem):
            return sandboxText(problem)
        case .runtime(let problem):
            return runtimeText(problem)
        case .secretMissing(let env, let item):
            return String(
                localized:
                    "secret \(env) is not stored: no Keychain item '\(item)'; store it with `kinhin task set-secret \(item)`",
                bundle: .l10n,
                comment:
                    "Task error: secret %@ has no Keychain item named %@; the last %@ repeats the item. Keep Keychain, kinhin, task set-secret and backticks verbatim."
            )
        case .secretsMissing(let items):
            let list = items.map { missingSecretText($0) }.formatted(.list(type: .and))
            return String(
                localized: "secrets not stored: \(list); store each with `kinhin task set-secret ITEM`", bundle: .l10n,
                comment:
                    "Task error: %@ is a list of missing Keychain item names. Keep kinhin, task set-secret, ITEM and backticks verbatim."
            )
        case .alreadyRunning(let name):
            return String(
                localized: "task '\(name)' is already running (concurrency: forbid)", bundle: .l10n,
                comment: "Task error: %@ is the task name. Keep concurrency: forbid verbatim.")
        case .store(let problem):
            let reason = storeText(problem)
            return String(
                localized: "task store: \(reason)", bundle: .l10n,
                comment: "Task error: %@ is the task store failure reason")
        case .unsupportedSource(let url, let problem):
            let reason = sourceText(problem)
            return String(
                localized: "cannot build a task from \(url.path): \(reason)", bundle: .l10n,
                comment: "Task error: %@ is the picked file or folder path; %@ is why it cannot be used")
        case .unreadableSource(let url, let problem):
            let reason = sourceText(problem)
            return String(
                localized: "cannot read \(url.path): \(reason)", bundle: .l10n,
                comment: "Task error: %@ is the picked file or folder path; %@ is why it cannot be read")
        case .checkUnavailable(let problem):
            let reason = checkText(problem)
            return String(
                localized: "cannot check the task: \(reason)", bundle: .l10n,
                comment: "Task error: %@ is why the check cannot run here")
        }
    }

    // MARK: - Reason payloads

    private static func missingSecretText(_ secret: TaskMissingSecret) -> String {
        let base = "\(secret.env) (\(secret.item))"
        guard let detail = secret.detail else { return base }
        return "\(base): \(detail)"
    }

    private static func cronText(_ problem: TaskCronError) -> String {
        switch problem {
        case .fieldCount(let expression):
            return String(
                localized: "'\(expression)' needs 5 fields (minute hour day-of-month month day-of-week)",
                bundle: .l10n,
                comment:
                    "Task cron error: %@ is the typed expression. Keep the five field names as examples; translate them after the first %@ only if the CLI tokens stay readable."
            )
        case .neverMatches(let expression):
            return String(
                localized: "'\(expression)' never matches a real date", bundle: .l10n,
                comment: "Task cron error: %@ is the typed expression")
        case .field(let name, let field, let wrong):
            let fieldName = cronFieldText(name)
            let reason = cronFieldProblemText(wrong)
            return String(
                localized: "\(fieldName) field '\(field)': \(reason)", bundle: .l10n,
                comment:
                    "Task cron error: %@ is a field name such as minute; the second %@ is the typed field; the last %@ is what is wrong with it."
            )
        }
    }

    private static func cronFieldText(_ field: TaskCronError.Field) -> String {
        switch field {
        case .minute:
            return String(
                localized: "minute", bundle: .l10n,
                comment: "Cron field name: the minute part of the expression")
        case .hour:
            return String(localized: "hour", bundle: .l10n, comment: "Cron field name: the hour part of the expression")
        case .dayOfMonth:
            return String(
                localized: "day-of-month", bundle: .l10n,
                comment: "Cron field name: the day-of-month part of the expression")
        case .month:
            return String(
                localized: "month", bundle: .l10n, comment: "Cron field name: the month part of the expression")
        case .dayOfWeek:
            return String(
                localized: "day-of-week", bundle: .l10n,
                comment: "Cron field name: the day-of-week part of the expression")
        }
    }

    private static func cronFieldProblemText(_ problem: TaskCronError.FieldProblem) -> String {
        switch problem {
        case .notANumber(let raw):
            return String(
                localized: "'\(raw)' is not a number", bundle: .l10n,
                comment: "Task cron error: %@ is the typed text that is not a number")
        case .outOfRange(let value, let lower, let upper):
            return String(
                localized: "\(value) is outside \(lower)-\(upper)", bundle: .l10n,
                comment: "Task cron error: %lld is the number; the other two are the allowed range endpoints")
        case .emptyOrMalformed:
            return String(
                localized: "empty or malformed", bundle: .l10n,
                comment: "Task cron error: one field of the expression is empty or malformed")
        case .stepNotPositive(let raw):
            return String(
                localized: "step '\(raw)' must be a positive number", bundle: .l10n,
                comment: "Task cron error: %@ is the step value after the slash")
        case .malformedRange(let base):
            return String(
                localized: "malformed range '\(base)'", bundle: .l10n,
                comment: "Task cron error: %@ is the malformed range text")
        case .rangeRunsBackwards(let base):
            return String(
                localized: "range \(base) runs backwards", bundle: .l10n,
                comment: "Task cron error: %@ is the range whose end is before its start")
        }
    }

    private static func sourceText(_ problem: TaskSourceProblem) -> String {
        switch problem {
        case .missing:
            return String(
                localized: "there is no file or folder there", bundle: .l10n,
                comment: "Task source error: the picked path does not exist")
        case .notReadable:
            return String(
                localized: "kinhin cannot read it", bundle: .l10n,
                comment: "Task source error: the picked path exists but kinhin cannot read it")
        case .readFailed(let detail):
            return detail
        case .tooLarge(let kib):
            return String(
                localized: "the file is larger than \(kib) KiB", bundle: .l10n,
                comment: "Task source error: %lld is the size limit in KiB")
        case .binary:
            return String(
                localized: "the file is binary", bundle: .l10n,
                comment: "Task source error: the picked file is binary")
        case .notUTF8:
            return String(
                localized: "the file is not UTF-8 text", bundle: .l10n,
                comment: "Task source error: the picked file is not UTF-8 text")
        case .empty:
            return String(
                localized: "the file is empty", bundle: .l10n,
                comment: "Task source error: the picked file has no content")
        }
    }

    private static func storeText(_ problem: TaskStoreProblem) -> String {
        switch problem {
        case .writeFailed(let file, let detail):
            return String(
                localized: "could not write \(file): \(detail)", bundle: .l10n,
                comment: "Task store error: %@ is the file name; %@ is the system error")
        case .keychainReadFailed(let item, let detail):
            return String(
                localized: "could not read Keychain item '\(item)': \(detail)", bundle: .l10n,
                comment: "Task store error: %@ is the item name; %@ is the system error. Keep Keychain verbatim.")
        case .tokenFileReadFailed(let item, let detail):
            return String(
                localized: "could not read '\(item)' from the token file: \(detail)", bundle: .l10n,
                comment: "Task store error: %@ is the item name; %@ is the system error")
        case .keychainDeleteFailed(let item, let detail):
            return String(
                localized: "could not delete Keychain item '\(item)': \(detail)", bundle: .l10n,
                comment: "Task store error: %@ is the item name; %@ is the system error. Keep Keychain verbatim.")
        case .keychainStoreFailed(let item, let detail):
            return String(
                localized: "could not store Keychain item '\(item)': \(detail)", bundle: .l10n,
                comment: "Task store error: %@ is the item name; %@ is the system error. Keep Keychain verbatim.")
        }
    }

    private static func runtimeText(_ problem: TaskRuntimeProblem) -> String {
        switch problem {
        case .networkUnsupported(let runtime):
            let name = runtimeName(runtime)
            return String(
                localized:
                    "network: cannot be enforced in a \(name) (it has no host allow-list); the task was not run. Remove network:, or use runtime: sandboxed",
                bundle: .l10n,
                comment:
                    "Task runtime error: %@ is 'Tart VM' or 'container'. Keep network:, runtime: and sandboxed verbatim."
            )
        case .configUnreadable(let detail):
            return String(
                localized: "could not read the config: \(detail)", bundle: .l10n,
                comment: "Task runtime error: %@ is the system error. Keep config verbatim.")
        case .guestUnreachable(let image, let detail):
            return String(
                localized:
                    "could not reach the guest booted from \(image): \(detail)\nThe image must be one `kinhin image prepare` built",
                bundle: .l10n,
                comment:
                    "Task runtime error: %@ is the image name; %@ is the system detail. Keep kinhin image prepare and backticks verbatim."
            )
        case .invalidImage(let image, let problem):
            let wrong = imageProblemText(problem)
            return String(
                localized: "image '\(image)' \(wrong)", bundle: .l10n,
                comment: "Task runtime error: %@ is the image name; %@ is what is wrong with it")
        case .invalidImageReference(let image):
            return String(
                localized: "image '\(image)' is not an image reference", bundle: .l10n,
                comment: "Task runtime error: %@ is the image name")
        case .noRoom(let bindingConstraint):
            return String(
                localized: "this Mac has no room for the task's instance: \(bindingConstraint)", bundle: .l10n,
                comment: "Task runtime error: %@ explains which host resource is the limit")
        case .sandboxUserArtifactsUnreadable(let detail):
            return String(
                localized: "reading artifacts from the sandbox user failed: \(detail)", bundle: .l10n,
                comment: "Task runtime error: %@ is the system detail")
        case .artifactCountMismatch(let received, let expected):
            return String(
                localized: "the guest returned \(received) of \(expected) artifacts", bundle: .l10n,
                comment:
                    "Task runtime error: %lld is how many artifacts arrived; the second %lld is how many were expected")
        case .artifactUnreadable(let path):
            return String(
                localized: "the guest sent artifact \(path) unreadably", bundle: .l10n,
                comment: "Task runtime error: %@ is the artifact path")
        case .artifactOutsideDestination(let path):
            return String(
                localized: "the guest named an artifact outside the destination: \(path)", bundle: .l10n,
                comment: "Task runtime error: %@ is the artifact path")
        case .guestArtifactReadFailed(let detail):
            return String(
                localized: "reading artifacts from the guest failed: \(detail)", bundle: .l10n,
                comment: "Task runtime error: %@ is the system detail")
        }
    }

    private static func runtimeName(_ runtime: TaskRuntimeKind?) -> String {
        switch runtime {
        case .container:
            return String(localized: "container", bundle: .l10n, comment: "Task runtime name: an Apple container")
        case .docker:
            return String(
                localized: "Docker container", bundle: .l10n, comment: "Task runtime name: a Docker container")
        default:
            return String(localized: "Tart VM", bundle: .l10n, comment: "Task runtime name: a Tart virtual machine")
        }
    }

    private static func imageProblemText(_ problem: TaskRuntimeProblem.ImageProblem) -> String {
        switch problem {
        case .empty:
            return String(
                localized: "must not be empty", bundle: .l10n,
                comment: "Image reference error: the image name is empty")
        case .leadingDash:
            return String(
                localized: "must not start with '-'", bundle: .l10n,
                comment: "Image reference error: the image name starts with a dash")
        case .containsWhitespace:
            return String(
                localized: "must not contain spaces", bundle: .l10n,
                comment: "Image reference error: the image name contains spaces")
        case .invalidDigest:
            return String(
                localized: "must end with a sha256 digest of 64 lowercase hex characters (sha256:<hex>)",
                bundle: .l10n,
                comment: "Image reference error: the digest pin is malformed. Keep sha256 and <hex> verbatim.")
        }
    }

    private static func sandboxText(_ problem: TaskSandboxProblem) -> String {
        switch problem {
        case .requirement(let detail):
            let install = SandboxRequirements.installCommand
            return String(
                localized: "the sandbox is not available, so nothing was run: \(detail). Install it with: \(install)",
                bundle: .l10n,
                comment:
                    "Task sandbox error: %@ is what is missing; the last %@ is the install command. Keep commands verbatim."
            )
        case .limitUnavailable(let limit):
            let name = sandboxLimitText(limit)
            return String(
                localized:
                    "\(name) is not available in the sandbox, so nothing was run. Use a VM runtime, or set isolation: none to run it on this Mac without isolation",
                bundle: .l10n,
                comment:
                    "Task sandbox error: %@ is the unavailable feature. Keep VM, isolation: none and Mac readable; translate Mac if your locale does."
            )
        case .relativePath(let path):
            return String(
                localized: "sandbox paths must be absolute, got '\(path)'", bundle: .l10n,
                comment: "Task sandbox error: %@ is the relative path")
        case .hostRunnersUnsupported(let scope):
            return String(
                localized:
                    "\(scope) asks for isolation on the host, but kinhin cannot run a CI runner agent inside the sandbox yet; no runner was started. Use a VM or container runtime, or set isolation: none on the route (it needs consent: true)",
                bundle: .l10n,
                comment:
                    "Task sandbox error: %@ is the route scope. Keep CI, VM, container, isolation: none and consent: true verbatim."
            )
        case .separateUser(let detail):
            return String(
                localized: "sandbox user: \(detail)", bundle: .l10n,
                comment:
                    "Task sandbox error: %@ is the reason. Keep sandbox user wording consistent with the Isolation pages."
            )
        case .ownUserOff:
            return String(
                localized:
                    "sandboxed tasks that run as your own user are off on this Mac, so nothing was run. Use isolation: strict with runtime: sandboxed, or allow them on the Isolation page",
                bundle: .l10n,
                comment:
                    "Task sandbox error. Keep isolation: strict and runtime: sandboxed verbatim; Isolation is the app page."
            )
        case .usersNotInstalled(let installCommand):
            return String(
                localized:
                    "sandbox user: isolation: strict with runtime: sandboxed runs as a separate macOS user, which is not installed, so nothing was run. Install it with: \(installCommand) (or set isolation: shared to run in the sandbox as your own user)",
                bundle: .l10n,
                comment:
                    "Task sandbox user error: %@ is the install command. Keep isolation: strict, runtime: sandboxed, isolation: shared and commands verbatim."
            )
        case .usersWrongOwner(let owner):
            return String(
                localized: "sandbox user: the sandbox users are installed for \(owner), not for you", bundle: .l10n,
                comment: "Task sandbox user error: %@ is the macOS user name that installed them")
        case .usersNeedReinstall(let installCommand):
            return String(
                localized:
                    "sandbox user: the sandbox users were installed by an older kinhin, or their files were changed, so nothing was run. Install again with: \(installCommand)",
                bundle: .l10n,
                comment: "Task sandbox user error: %@ is the repair command. Keep kinhin and the command verbatim.")
        case .usersUseYourID:
            return String(
                localized: "sandbox user: a sandbox user has your own user id; nothing was run", bundle: .l10n,
                comment: "Task sandbox user error: a sandbox user has the same user id as the person running kinhin")
        case .usersNeedMac:
            return problem.englishDescription  // Linux hosts only, where this app does not run
        case .couldNotClean(let user, let detail):
            return String(
                localized:
                    "sandbox user: could not clean \(user) (\(detail)), so it was not used. Check `kinhin sandbox status`",
                bundle: .l10n,
                comment:
                    "Task sandbox user error: %@ is the sandbox user name; the second %@ is the cleanup error. Keep kinhin sandbox status and backticks verbatim."
            )
        }
    }

    private static func sandboxLimitText(_ limit: SandboxLimit) -> String {
        switch limit {
        case .simulator:
            return String(
                localized: "the iOS Simulator", bundle: .l10n,
                comment:
                    "Sandbox limitation name: the iOS Simulator. Keep iOS and Simulator readable; use your locale's product name if one exists."
            )
        case .codeSigning:
            return String(
                localized: "code signing with the login Keychain", bundle: .l10n,
                comment:
                    "Sandbox limitation name: signing code with the login Keychain. Keep Keychain consistent with the app."
            )
        case .xcode:
            return limit.summary  // a product name
        }
    }

    private static func checkText(_ problem: TaskCheckProblem) -> String {
        switch problem {
        case .dockerRuntime:
            return String(
                localized:
                    "on a Mac, isolation strict does not run tasks in Docker. Use runtime tart, container or sandboxed, or set isolation: shared",
                bundle: .l10n,
                comment: "Task check error: keep the setting names and values, and Docker, verbatim.")
        }
    }
}

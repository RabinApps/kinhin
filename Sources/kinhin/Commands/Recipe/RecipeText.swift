import Foundation
import KinhinKit

/// Words a recipe for a person. Everything in it was written by somebody else, so every part goes through `VisibleText`.
enum RecipeText {
    /// What the image is made from, one line per part. The script is only counted.
    static func summary(_ recipe: Recipe) -> [String] {
        let visible = VisibleText.render
        var lines = [
            "makes:      \(kind(recipe))",
            "base:       \(visible(recipe.base.reference))",
            "digest:     \(recipe.base.digest ?? "not pinned")",
        ]
        if let platform = recipe.platform { lines.append("platform:   \(platform.rawValue)") }
        if !recipe.labels.isEmpty { lines.append("labels:     \(recipe.labels.map(visible).joined(separator: ", "))") }
        if recipe.dockerInside == true { lines.append("docker:     installed in the image") }
        if let tools = recipe.toolchains {
            for (title, values) in [
                ("tools:     ", tools.specs), ("brew:      ", tools.brew), ("stacks:    ", tools.stacks),
            ] {
                if let values, !values.isEmpty {
                    lines.append("\(title) \(values.map(visible).joined(separator: ", "))")
                }
            }
            for (tool, release) in (tools.releases ?? [:]).sorted(by: { $0.key < $1.key }) {
                let parts = [
                    release.repository.map { "from \($0)" }, release.baseURL.map { "at \($0)" },
                    release.checksum.map { "checksum \($0)" },
                ]
                lines.append("download:   \(visible(tool)) \(visible(parts.compactMap { $0 }.joined(separator: ", ")))")
            }
        }
        return lines
    }

    /// The whole recipe, with every line of its script.
    static func full(_ recipe: Recipe) -> [String] {
        guard let script = recipe.provisionScript else { return summary(recipe) + ["script:     none"] }
        let lines = VisibleText.numberedLines(script)
        return summary(recipe) + ["script:     \(lines.count) line(s), run with administrator rights in the image", ""]
            + lines
    }

    private static func kind(_ recipe: Recipe) -> String {
        switch recipe.runtime {
        case .tart: return recipe.guest == .macOS ? "a macOS image for Tart" : "a Linux image for Tart"
        case .container: return "a Linux image for Apple container"
        case .docker: return "a Linux image for Docker"
        }
    }

    /// `2026-12-27T21:00:00.000Z` as `2026-12-27 21:00 UTC`; anything else as it came.
    static func time(_ text: String) -> String {
        guard text.range(of: #"^\d{4}-\d\d-\d\dT\d\d:\d\d.*Z\z"#, options: .regularExpression) != nil else {
            return VisibleText.render(text)
        }
        return text.prefix(16).replacingOccurrences(of: "T", with: " ") + " UTC"
    }

    /// A finished image in a few words: `1.2 GB for linux/arm64, uploaded by Sam on …`.
    static func image(_ image: RecipeImage) -> String {
        "\(size(image.size)) for \(VisibleText.render(image.platform)), uploaded by "
            + "\(VisibleText.render(image.createdBy)) on \(time(image.createdAt))"
    }

    /// `61 MB`, `1.2 GB`: in thousands, as the runtimes count.
    static func size(_ bytes: Int64) -> String {
        guard bytes >= 1000 else { return "\(bytes) B" }
        let units = ["KB", "MB", "GB", "TB"]
        var (value, unit) = (Double(bytes) / 1000, 0)
        while value >= 999.5, unit < units.count - 1 {
            value /= 1000
            unit += 1
        }
        return String(format: value < 9.95 && unit > 1 ? "%.1f " : "%.0f ", value) + units[unit]
    }

    /// Columns padded to their widest value.
    static func table(_ rows: [[String]]) -> [String] {
        let columns = rows.map(\.count).max() ?? 0
        let widths = (0..<columns).map { column in
            rows.map { $0.indices.contains(column) ? $0[column].count : 0 }.max() ?? 0
        }
        return rows.map { row in
            row.enumerated().map { index, cell in
                index == row.count - 1 ? cell : cell + String(repeating: " ", count: widths[index] - cell.count)
            }.joined(separator: "  ")
        }
    }
}

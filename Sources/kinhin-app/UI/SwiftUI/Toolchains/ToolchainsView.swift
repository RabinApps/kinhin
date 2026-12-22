import KinhinKit
import SwiftUI

/// The Toolchains page, repo first (design/kinhin-app.fig, "Toolchains"): a summary of what the config's repos
/// need, the repos themselves with their coverage, and a repo's detail (dependencies, recommended and declared
/// toolchains, its image). Base images and the catalog sit below. Nothing here edits a repo or config.yaml.
struct ToolchainsView: View {
    let model: ToolchainsModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                if let repo = model.selectedInspection {
                    repoDetail(repo)
                } else {
                    overview
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, Spacing.md)
        }
    }

    // MARK: - Overview

    private var overview: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                HintText("What each repo needs, and whether its config already declares it.")
                Spacer(minLength: 0)
                Button("Inspect again") { model.inspect() }
                    .controlSize(.small)
                    .disabled(model.inspecting)
                    .accessibilityIdentifier("toolchains-inspect")
            }
            if model.overview == nil {
                StatusText(verbatim: model.status.text, style: model.status.style)
            }
            if let summary = model.inspection?.summary { summaryChips(summary) }
            reposCard
            imagesCard
            if !model.repoFileImages.isEmpty { derivedImagesCard }
            ToolchainsCatalogCards(model: model)
            ToolchainsGuideCard()
        }
    }

    private func summaryChips(_ summary: RepoInspectionSummary) -> some View {
        FlowLayout {
            Chip(verbatim: "\(summary.repos) repos", tone: .neutral)
            Chip(verbatim: "\(summary.owners) owners", tone: .neutral)
            Chip(verbatim: "\(summary.withRepoFile) with .kinhin/config.yml", tone: .neutral)
            Chip(verbatim: "\(summary.withRecommendations) with recommendations", tone: .neutral)
            Chip(verbatim: "\(summary.covered) covered", tone: .ok)
            Chip(verbatim: "\(summary.missing) missing", tone: .warn)
            Chip(verbatim: "\(summary.notInspected) not inspected", tone: .error)
        }
    }

    private var reposCard: some View {
        Card(
            title: "Repos",
            subtitle: "Selected by the projects: entries in config.yaml. Select a repo to see what it needs.",
            layout: .fill
        ) {
            if model.inspecting {
                HStack(spacing: Spacing.sm) {
                    ProgressView().controlSize(.small).accessibilityLabel("Working")
                    HintText("Reading the repos config.yaml selects…")
                }
            } else if model.inspection == nil {
                HintText("Not inspected yet.")
                Button("Inspect repos") { model.inspect() }
                    .controlSize(.small)
                    .disabled(model.overview == nil)
            } else {
                TextField(
                    "Filter repos",
                    text: Binding(get: { model.repoFilter }, set: { model.repoFilter = $0 })
                )
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("toolchains-filter")
                ForEach(model.filteredRepos) { repo in repoRow(repo) }
                if model.filteredRepos.isEmpty {
                    HintText(
                        model.repoFilter.isEmpty
                            ? "No repos selected by config.yaml." : "No repo matches the filter.")
                }
            }
        }
    }

    private func repoRow(_ repo: RepoInspection) -> some View {
        Button {
            model.select(repo.repository)
        } label: {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                HStack(spacing: Spacing.sm) {
                    Text(verbatim: repo.repository).typeStyle(.emphasis).textSelection(.enabled)
                    Spacer(minLength: 0)
                    coverageChip(repo.coverage)
                }
                HintText(verbatim: ToolchainsModel.summaryLine(repo))
            }
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Radius.lg).fill(Palette.grouped))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("repo:\(repo.repository)")
    }

    private func coverageChip(_ coverage: RepoInspection.Coverage) -> some View {
        switch coverage {
        case .covered: Chip(verbatim: "Covered", tone: .ok)
        case .missing: Chip(verbatim: "Missing", tone: .warn)
        case .noRecommendations: Chip(verbatim: "No recommendations", tone: .neutral)
        case .notInspected: Chip(verbatim: "Not inspected", tone: .error)
        }
    }

    // MARK: - Repo detail

    private func repoDetail(_ repo: RepoInspection) -> some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            HStack {
                Button {
                    model.select(nil)
                } label: {
                    Label("Repos", systemImage: "chevron.left")
                }
                .controlSize(.small)
                .accessibilityIdentifier("toolchains-back")
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: repo.repository).typeStyle(.display).textSelection(.enabled)
                HintText(verbatim: ToolchainsModel.sourceLine(repo))
            }
            if case .notInspected(let reason) = repo.status {
                StatusText(verbatim: reason, style: .error)
            } else {
                dependenciesCard(repo)
                recommendedCard(repo)
                declaredCard(repo)
            }
            imageCard(repo)
        }
    }

    private func dependenciesCard(_ repo: RepoInspection) -> some View {
        Card(
            title: "Dependencies",
            subtitle: "What the repo's files need, with the file each came from.",
            layout: .fill
        ) {
            let evidence = repo.detection?.evidence ?? []
            if evidence.isEmpty {
                HintText("No dependency files found in this repo.")
            }
            ForEach(Array(evidence.enumerated()), id: \.offset) { _, finding in
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text(verbatim: finding.spec).typeStyle(.emphasis)
                    Chip(verbatim: finding.source, tone: .neutral)
                    Spacer(minLength: 0)
                    HintText(verbatim: finding.reason)
                }
            }
        }
    }

    private func recommendedCard(_ repo: RepoInspection) -> some View {
        Card(
            title: "Recommended",
            subtitle: "The toolchains kinhin would declare for this repo.",
            layout: .fill
        ) {
            if let detection = repo.detection, !detection.isEmpty {
                FlowLayout {
                    ForEach(detection.specs + detection.stacks, id: \.self) { item in
                        Chip(verbatim: item, tone: .neutral)
                    }
                }
                Text(verbatim: detection.yaml())
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                HStack {
                    Button("Copy") { model.copy(detection.yaml(), id: "recommended:\(repo.repository)") }
                        .controlSize(.small)
                    if model.copiedID == "recommended:\(repo.repository)" {
                        HintText("Copied")
                    }
                }
            } else {
                HintText("Nothing to recommend: the repo's files name no toolchain kinhin can install.")
            }
        }
    }

    private func declaredCard(_ repo: RepoInspection) -> some View {
        Card(
            title: "Declared",
            subtitle: repo.hasRepoFile
                ? "The toolchains the repo's .kinhin/config.yml gives it."
                : "The toolchains config.yaml gives this repo.",
            layout: .fill
        ) {
            let declared = repo.declaredSpecs + repo.declaredStacks
            if declared.isEmpty {
                HintText("None declared.")
            } else {
                FlowLayout {
                    ForEach(declared, id: \.self) { item in Chip(verbatim: item, tone: .neutral) }
                }
            }
            if repo.coverage == .missing {
                StatusText(verbatim: ToolchainsModel.missingLine(repo), style: .warn)
            }
        }
    }

    private func imageCard(_ repo: RepoInspection) -> some View {
        Card(title: "Image", subtitle: "The derived image this repo's jobs use.", layout: .fill) {
            let images = model.images(for: repo)
            if images.isEmpty {
                HintText("No derived image yet. The first job for this repo builds one.")
            }
            ForEach(images) { record in
                Text(verbatim: model.imageLine(record)).typeStyle(.body).textSelection(.enabled)
            }
        }
    }

    // MARK: - Base images

    private var derivedImagesCard: some View {
        Card(
            title: "Images from .kinhin/config.yml files",
            subtitle:
                "Derived images that no fixed toolchain list accounts for. Their versions came from repo files at job time.",
            layout: .fill
        ) {
            ForEach(model.repoFileImages) { record in
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: model.imageLine(record)).typeStyle(.emphasis).textSelection(.enabled)
                    HintText(verbatim: record.summary)
                }
                .padding(Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Radius.lg).fill(Palette.grouped))
            }
        }
    }

    /// One row per runtime that is set up: its base image (read-only) and a
    /// rebuild of the base image. Rebuilding does not change any toolchain.
    private var imagesCard: some View {
        Card(
            title: "Base images",
            subtitle: "The image every job starts from. Per-repo images with toolchains are cloned from it.",
            layout: .fill
        ) {
            if model.imageRuntimes.isEmpty {
                HintText("No runtime is set up yet. Set one up in Runtimes.")
            }
            ForEach(model.imageRuntimes, id: \.runtime) { item in
                imageRow(item)
            }
            progress
        }
    }

    private func imageRow(_ item: ToolchainsModel.ImageRuntime) -> some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(ToolchainsModel.runtimeTitle(item.runtime)).typeStyle(.emphasis)
                if item.runtime != .tart {
                    HintText(
                        verbatim: String(
                            localized:
                                "Base image: \(model.baseImage(for: item.runtime) ?? String(localized: "default", bundle: .l10n, comment: "Shown as the base image when none is configured"))",
                            bundle: .l10n, comment: "Toolchains tab row; %@ is an image name or the word default"))
                }
            }
            Spacer(minLength: 0)
            Button("Rebuild base image…") { _ = model.startRebuild(item.runtime) }
                .controlSize(.small)
                .disabled(!model.rebuildEnabled)
                .accessibilityIdentifier("rebuild:\(item.runtime.rawValue)")
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.lg).fill(Palette.grouped))
    }

    /// The progress line: spinner and Cancel while a rebuild runs, then the result.
    private var progress: some View {
        HStack(spacing: Spacing.sm) {
            if model.busy { ProgressView().controlSize(.small).accessibilityLabel("Working") }
            StatusText(verbatim: model.status.text, style: model.status.style)
                .lineLimit(3)
                .textSelection(.enabled)
            Spacer(minLength: 0)
            if model.busy {
                Button("Cancel") { model.cancelRunning() }
                    .controlSize(.small)
                    .accessibilityIdentifier("toolchains-busy-cancel")
            }
        }
    }
}

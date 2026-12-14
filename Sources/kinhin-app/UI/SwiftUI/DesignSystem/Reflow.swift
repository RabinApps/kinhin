import SwiftUI

// The reflow patterns that let a page work from the 650pt minimum window up (CONTRIBUTING.md, "Window sizes").

extension EnvironmentValues {
    /// The window is in the compact class (`ShellLayout.compactBreakpoint`). For the few arrangements `ViewThatFits`
    /// cannot choose, such as columns of prose, whose ideal width is always one long line.
    @Entry var isCompactWindow = false
}

/// Lays its content out on one line when that fits, else in the stacked arrangement. `content` is told which one it is
/// drawing. It measures ideal widths, so keep prose that may wrap (notes, warnings) outside it and give one-line texts a
/// `lineLimit(1)`: in the stacked arrangement they then truncate instead of breaking letter by letter.
struct Reflow<Content: View>: View {
    @ViewBuilder var content: (_ stacked: Bool) -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            content(false)
            content(true)
        }
    }
}

/// One row of a list: what it is, then its controls, on one line when they fit and on two when they don't.
struct AdaptiveRow<Lead: View, Trailing: View>: View {
    var spacing: CGFloat = Spacing.sm
    @ViewBuilder var lead: (_ stacked: Bool) -> Lead
    @ViewBuilder var trailing: Trailing

    var body: some View {
        Reflow { stacked in
            if stacked {
                VStack(alignment: .leading, spacing: Spacing.xs + 2) {
                    lead(true).frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: spacing) {
                        Spacer(minLength: 0)
                        trailing
                    }
                }
            } else {
                HStack(spacing: spacing) {
                    lead(false)
                    Spacer(minLength: Spacing.md)
                    trailing
                }
            }
        }
    }
}

/// A group of fields, steppers or buttons that keep their natural size and wrap onto the next line.
struct FlowLayout: Layout {
    var spacing: CGFloat = Spacing.md
    var lineSpacing: CGFloat = Spacing.md
    /// How items of different heights line up within a line.
    var alignment: VerticalAlignment = .top

    private struct Line {
        var items: [(index: Int, size: CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = lines(of: subviews, within: proposal.width ?? .infinity)
        let height = lines.reduce(0) { $0 + $1.height } + lineSpacing * CGFloat(max(lines.count - 1, 0))
        return CGSize(width: lines.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(of: subviews, within: bounds.width) {
            var x = bounds.minX
            for item in line.items {
                let spare = line.height - item.size.height
                let drop = alignment == .bottom ? spare : (alignment == .center ? spare / 2 : 0)
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y + drop), anchor: .topLeading, proposal: ProposedViewSize(item.size))
                x += item.size.width + spacing
            }
            y += line.height + lineSpacing
        }
    }

    private func lines(of subviews: Subviews, within width: CGFloat) -> [Line] {
        var lines: [Line] = []
        var line = Line()
        for index in subviews.indices {
            var size = subviews[index].sizeThatFits(.unspecified)
            if size.width > width {
                size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil))
            }
            if !line.items.isEmpty, line.width + spacing + size.width > width {
                lines.append(line)
                line = Line()
            }
            line.width += line.items.isEmpty ? size.width : spacing + size.width
            line.height = max(line.height, size.height)
            line.items.append((index, size))
        }
        if !line.items.isEmpty { lines.append(line) }
        return lines
    }
}

import KinhinKit
import SwiftUI

// The pages of the sections that are still thin adapters over the per-domain views. A later pass redesigns each from
// `design/kinhin-app.fig`; until then these only host what exists.

/// A page heading (display type) over its content, which fills the rest of the page.
struct PageHeaderStack<Content: View, Trailing: View>: View {
    let title: String
    let trailing: Trailing
    let content: Content

    init(title: String, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.title = title
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            AdaptiveRow { _ in
                Text(verbatim: title)
                    .typeStyle(.display)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
            } trailing: {
                trailing
            }
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

extension PageHeaderStack where Trailing == EmptyView {
    init(title: String, @ViewBuilder content: () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

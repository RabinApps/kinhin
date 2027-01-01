import SwiftUI

// The iOS example with a bug on purpose: Pay crashes once two things are in the cart.
@main
struct IosNativeApp: App {
    var body: some Scene { WindowGroup { Cart() } }
}

struct Cart: View {
    @State private var items: [Int] = []
    @State private var note = ""

    var body: some View {
        VStack(spacing: 24) {
            Text("In the cart: \(items.count)")
            TextField("Note", text: $note).textFieldStyle(.roundedBorder)
            Button("Add") { items.append(items.count) }
            Button("Clear") { items = [] }
            Button("Pay") { pay() }
        }
        .padding()
    }

    func pay() {
        if items.count >= 2 { print(items[items.count]) }
    }
}

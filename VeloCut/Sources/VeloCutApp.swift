import SwiftUI

@main
struct VeloCutApp: App {
    @StateObject private var viewModel = EditorViewModel()

    var body: some Scene {
        WindowGroup {
            MainEditorView(vm: viewModel)
                .preferredColorScheme(.dark)
        }
    }
}

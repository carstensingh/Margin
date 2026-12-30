// Root of the library flow: Library screen, route destinations, sheets, file importer and opened files.
import SwiftUI
import UniformTypeIdentifiers

struct LibraryRootView: View {
    @State private var coordinator: LibraryCoordinator

    init(coordinator: LibraryCoordinator) {
        _coordinator = State(initialValue: coordinator)
    }

    var body: some View {
        LibraryView(model: coordinator.makeLibraryModel())
            .navigationDestination(for: LibraryRoute.self) { route in
                destination(for: route)
            }
            .fileImporter(
                isPresented: $coordinator.isImporterPresented,
                allowedContentTypes: [.pdf],
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    Task { await coordinator.importFiles(urls, origin: .files) }
                case .failure(let error):
                    coordinator.services.record(error, "File picker failed")
                }
            }
            .onOpenURL { url in
                Task { await coordinator.importFiles([url], origin: coordinator.origin(of: url)) }
            }
            .sheet(item: importSheet) { model in
                ImportSheetView(model: model, coordinator: coordinator)
            }
            .sheet(item: $coordinator.shelfPicker) { model in
                ShelfPickerSheet(model: model) {
                    coordinator.shelfPicker = nil
                }
            }
            .modifier(LibraryConfirmations(coordinator: coordinator))
            .alert(coordinator.message?.title ?? "", isPresented: isPresentingMessage) {
                Button("OK") {}
            }
            .tint(AppStyle.accent)
            .preferredColorScheme(colorScheme)
    }

    private var colorScheme: ColorScheme? {
        switch coordinator.appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    private var importSheet: Binding<ImportSheetViewModel?> {
        Binding {
            coordinator.importSheet
        } set: { model in
            if model == nil, coordinator.importSheet != nil {
                Task { await coordinator.cancelImport() }
            }
        }
    }

    private var isPresentingMessage: Binding<Bool> {
        Binding {
            coordinator.message != nil
        } set: { isPresented in
            if !isPresented {
                Task { await coordinator.dismissMessage() }
            }
        }
    }

    private func destination(for route: LibraryRoute) -> some View {
        screen(for: route)
            .modifier(LibraryConfirmations(coordinator: coordinator))
    }

    @ViewBuilder private func screen(for route: LibraryRoute) -> some View {
        switch route {
        case .shelf(let scope):
            ShelfDetailView(model: coordinator.makeShelfModel(for: scope))
        case .paperInfo(let id):
            PaperInfoView(model: coordinator.makePaperInfoModel(for: id))
        case .settings:
            SettingsView(model: coordinator.makeSettingsModel())
        case .settingsChoice(let kind):
            SettingsChoiceView(kind: kind, model: coordinator.makeSettingsModel())
        case .privacy:
            PrivacyView()
        case .manageShelves(let reordering):
            ManageShelvesView(model: coordinator.makeManageShelvesModel(reordering: reordering))
        }
    }
}

private struct LibraryConfirmations: ViewModifier {
    let coordinator: LibraryCoordinator
    @State private var isOnScreen = false

    func body(content: Content) -> some View {
        content
            .onAppear { isOnScreen = true }
            .onDisappear { isOnScreen = false }
            .background {
                Color.clear
                    .fullScreenCover(isPresented: isPresenting(\.removal)) {
                        if let removal = coordinator.removal {
                            ConfirmationCard(title: removal.title, actionTitle: "Remove") {
                                Task { await coordinator.confirmRemoval(removal) }
                            } cancel: {
                                coordinator.removal = nil
                            }
                        }
                    }
                    .transaction { $0.disablesAnimations = true }
            }
            .background {
                Color.clear
                    .fullScreenCover(isPresented: isPresenting(\.shelfDeletion)) {
                        if let deletion = coordinator.shelfDeletion {
                            ConfirmationCard(title: "Delete this shelf?", actionTitle: "Delete") {
                                Task { await coordinator.confirmShelfDeletion(deletion) }
                            } cancel: {
                                coordinator.shelfDeletion = nil
                            }
                        }
                    }
                    .transaction { $0.disablesAnimations = true }
            }
    }

    private func isPresenting<Value>(_ keyPath: ReferenceWritableKeyPath<LibraryCoordinator, Value?>) -> Binding<Bool> {
        Binding {
            isOnScreen && coordinator[keyPath: keyPath] != nil
        } set: { isPresented in
            if !isPresented, isOnScreen {
                coordinator[keyPath: keyPath] = nil
            }
        }
    }
}

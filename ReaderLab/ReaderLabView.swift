// The single ReaderLab screen: PDF picker, view toggle, reading view, extractor source and page timings.
import SwiftUI
import UniformTypeIdentifiers

struct ReaderLabView: View {
    @Bindable var model: ReaderLabViewModel

    var body: some View {
        VStack(spacing: 8) {
            documentBar
            modePicker
            readingArea
            pageBar
            actionBar
            timingList
        }
        .padding(16)
        .fileImporter(isPresented: $model.isImporterPresented, allowedContentTypes: [.pdf]) { result in
            Task { await model.importDocument(result) }
        }
        .task { await model.start() }
    }

    private var documentBar: some View {
        HStack {
            Menu {
                ForEach(model.documents) { document in
                    Button(document.name) {
                        Task { await model.select(document) }
                    }
                }
            } label: {
                Label(model.documentLabel, systemImage: "doc")
                    .lineLimit(1)
            }
            Spacer()
            Button {
                model.isImporterPresented = true
            } label: {
                Label("Import", systemImage: "plus")
            }
        }
        .frame(minHeight: 44)
    }

    private var modePicker: some View {
        Picker("View", selection: Binding(get: { model.mode }, set: { model.setMode($0) })) {
            Text("Reflowed").tag(ReadingMode.reflowed)
            Text("Column").tag(ReadingMode.column)
        }
        .pickerStyle(.segmented)
    }

    private var readingArea: some View {
        Group {
            if let readingView = model.readingView {
                readingView.id(model.readingViewID)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .border(.separator)
    }

    private var pageBar: some View {
        HStack(spacing: 12) {
            Button {
                Task { await model.step(by: -1) }
            } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .disabled(!model.canStepBack)
            .accessibilityLabel("Previous page")
            Text(model.pageLabel).monospacedDigit()
            Button {
                Task { await model.step(by: 1) }
            } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .disabled(!model.canStepForward)
            .accessibilityLabel("Next page")
            Spacer()
            if let timing = model.currentTiming {
                Text(timing.sourceLabel).bold()
                Text(timing.timeLabel).monospacedDigit()
            }
        }
    }

    private var actionBar: some View {
        HStack {
            Button("Measure All Pages") {
                Task { await model.measureAllPages() }
            }
            .disabled(model.selected == nil || model.isMeasuringAll)
            Spacer()
            Text(model.totalLabel).monospacedDigit()
            Spacer()
            Button("Clear Cache") {
                Task { await model.clearCacheAndTimings() }
            }
        }
        .frame(minHeight: 44)
    }

    private var timingList: some View {
        List(model.timings) { timing in
            Button {
                Task { await model.showPage(timing.pageIndex) }
            } label: {
                HStack {
                    Text(timing.pageLabel)
                    Spacer()
                    Text(timing.sourceLabel)
                    Text(timing.timeLabel)
                        .monospacedDigit()
                        .frame(width: 80, alignment: .trailing)
                }
            }
            .tint(.primary)
        }
        .listStyle(.plain)
        .frame(height: 88)
    }
}

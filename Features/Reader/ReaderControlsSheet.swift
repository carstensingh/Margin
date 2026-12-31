// Reader controls sheet from frame 07: view switch, text size stepper and the bookmark card.
import SwiftUI

struct ReaderControlsSheet: View {
    let model: ReaderViewModel
    var bottomInset: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(spacing: 12) {
                viewSwitch
                textSize
                bookmarkCard
            }
            .padding(.top, 8)
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .padding(.top, 20)
        .frame(maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(edges: .bottom)
        .presentationDetents([.height(ReadingStyle.controlsSheetHeight - bottomInset)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(AppStyle.Radius.sheetTop)
        .presentationBackground(ReadingStyle.elevated)
    }

    private var header: some View {
        HStack {
            Text("Reading")
                .font(.title3.weight(.semibold))
                .foregroundStyle(ReadingStyle.inkPrimary)
            Spacer()
            Button("Done") {
                model.showsControls = false
            }
            .font(.headline)
            .foregroundStyle(ReadingStyle.accent)
            .frame(minHeight: 44)
        }
        .padding(.top, 4)
        .padding(.bottom, 8)
        .padding(.horizontal, 20)
        .frame(height: 56)
    }

    private var viewSwitch: some View {
        HStack(spacing: 2) {
            segment(.reflowed, "text.alignleft", "Reflowed")
            segment(.column, "rectangle.split.2x1", "Column")
        }
        .padding(2)
        .background(ReadingStyle.sunken, in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("View")
    }

    private func segment(_ mode: ReadingMode, _ symbol: String, _ title: String) -> some View {
        let isOn = model.mode == mode
        return Button {
            model.switchMode(to: mode)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 18, height: 18)
                    .opacity(isOn ? 1 : 0.7)
                Text(title)
                    .font(.footnote.weight(isOn ? .semibold : .medium))
            }
            .foregroundStyle(isOn ? ReadingStyle.inkPrimary : ReadingStyle.inkSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background {
                if isOn {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(ReadingStyle.elevated)
                        .shadow(color: ReadingStyle.shadow.opacity(0.1), radius: 3, x: 0, y: 1)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var textSize: some View {
        HStack(spacing: 0) {
            Button {
                model.shrinkText()
            } label: {
                Text("A")
                    .font(.custom(AppStyle.readingFontRegular, size: 15, relativeTo: .subheadline))
                    .foregroundStyle(ReadingStyle.inkPrimary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(!model.canShrinkText)
            .accessibilityLabel("Smaller")
            divider
            Text(model.textSizeLabel)
                .font(.subheadline)
                .foregroundStyle(ReadingStyle.inkSecondary)
                .frame(maxWidth: .infinity)
            divider
            Button {
                model.enlargeText()
            } label: {
                Text("A")
                    .font(.custom(AppStyle.readingFontRegular, size: 24, relativeTo: .title2))
                    .foregroundStyle(ReadingStyle.inkPrimary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(!model.canEnlargeText)
            .accessibilityLabel("Larger")
        }
        .frame(height: 50)
        .background(ReadingStyle.sunken, in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Text size")
    }

    private var divider: some View {
        ReadingStyle.lineStrong.frame(width: 1, height: 26)
    }

    private var bookmarkCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: model.bookmark == nil ? "bookmark" : "bookmark.fill")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(model.bookmark == nil ? ReadingStyle.inkPrimary : ReadingStyle.accent)
                    .frame(width: ReadingStyle.iconSize, height: ReadingStyle.iconSize)
                Text(model.bookmarkLabel ?? "")
                    .font(.body)
                    .foregroundStyle(ReadingStyle.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button {
                    Task { await model.placeBookmark() }
                } label: {
                    Text(model.bookmark == nil ? "Place here" : "Move here")
                        .font(.headline)
                        .foregroundStyle(ReadingStyle.inkPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(ReadingStyle.elevated, in: .rect(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(ReadingStyle.lineStrong, lineWidth: 1))
                }
                .buttonStyle(.plain)
                Button {
                    model.returnToBookmark()
                    model.showsControls = false
                } label: {
                    Text("Jump back")
                        .font(.headline)
                        .foregroundStyle(ReadingStyle.onAccent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(ReadingStyle.accent, in: .rect(cornerRadius: 12))
                }
                .buttonStyle(StillButtonStyle())
                .disabled(model.bookmark == nil)
                .opacity(model.bookmark == nil ? 0.4 : 1)
            }
        }
        .padding(14)
        .background(ReadingStyle.page, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(ReadingStyle.hairline, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(model.bookmark == nil ? "No bookmark" : "Bookmark")
    }
}

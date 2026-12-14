import SwiftUI
import AppKit

// Adaptive colors shared by native controls in light and dark mode.
enum AppTheme {
    static func color(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
    static let surface = color(0xffffff, 0x252f38)
    static let subtle = color(0xf3f5f7, 0x303b46)
    static let segmentIdle = color(0xf9fafb, 0x394652)
    static let segmentOutline = color(0xb8c2c9, 0x8193a3)
    static let segmentActive = color(0xffffff, 0x4b5b6a)
    static let selected = color(0xe8ecee, 0x414f5c)
    static let border = color(0xc6ced2, 0x657584)
    static let divider = color(0xdde2e5, 0x414f5c)
    static let text = color(0x070709, 0xedf1f5)
    static let folder = color(0x3678ad, 0x8fc7f5)
    static let secondary = color(0x576166, 0xb6c2cd)
    static let action = color(0x0165d9, 0x62a2ff)
    static let removed = color(0xb42332, 0xff9b9f)
    static let success = color(0x00814a, 0x4dcb85)
    static let primary = color(0x009053, 0x00814a)
    static var metadataFont: Font { font(12) }
    static var smallMetadataFont: Font { font(11) }
    static func font(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        // Use the brand face if installed, with a native fallback.
        let name = weight == .semibold ? "TTHovesPro-DemiBold" : weight == .medium ? "TTHovesPro-Medium" : "TTHovesPro-Regular"
        return NSFont(name: name, size: size) == nil ? .system(size: size, weight: weight) : .custom(name, size: size)
    }
}
struct AppButtonStyle: ButtonStyle {
    var primary = false
    var large = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTheme.font(large ? 15 : 13, weight: large ? .semibold : .medium))
            .padding(.horizontal, large ? 18 : 10).padding(.vertical, large ? 11 : 6)
            .foregroundStyle(primary ? Color.white : AppTheme.text)
            .background(primary ? AppTheme.primary : configuration.isPressed ? AppTheme.selected : AppTheme.surface, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(primary ? Color.clear : AppTheme.border, lineWidth: 0.75))
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}
struct AppTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration.textFieldStyle(.plain).font(AppTheme.font(13)).padding(.horizontal, 9).padding(.vertical, 7)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(AppTheme.border, lineWidth: 0.75))
    }
}

struct AppMeToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            configuration.label.font(AppTheme.font(11, weight: .medium))
                .padding(.horizontal, 7).padding(.vertical, 3)
                .foregroundStyle(configuration.isOn ? AppTheme.success : AppTheme.secondary)
                .background(configuration.isOn ? AppTheme.color(0xe4fcec, 0x003b1f) : AppTheme.subtle, in: RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(configuration.isOn ? AppTheme.success : Color.clear, lineWidth: 0.75))
        }.buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

struct AppSegments<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(String, Value)]
    var icons: [Value: String] = [:]
    var body: some View {
        HStack(spacing: 3) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                Button { selection = option.1 } label: {
                    HStack(spacing: 5) {
                        if let icon = icons[option.1] { Image(systemName: icon).accessibilityHidden(true) }
                        Text(option.0)
                    }.font(AppTheme.font(12, weight: selection == option.1 ? .semibold : .medium))
                        .foregroundStyle(selection == option.1 ? AppTheme.text : AppTheme.secondary)
                        .frame(maxWidth: .infinity).padding(.horizontal, 9).padding(.vertical, 5)
                        .background(selection == option.1 ? AppTheme.segmentActive : AppTheme.segmentIdle, in: Capsule())
                        .overlay(Capsule().strokeBorder(selection == option.1 ? AppTheme.segmentOutline : Color.clear, lineWidth: 1))
                }.buttonStyle(.plain).accessibilityLabel(option.0).accessibilityAddTraits(selection == option.1 ? .isSelected : [])
            }
        }.padding(4).background(AppTheme.subtle, in: Capsule()).accessibilityElement(children: .contain).accessibilityLabel(title)
    }
}
struct AppSelect<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(String, Value)]
    var prefix = false
    @State private var expanded = false
    var body: some View {
        Button { expanded.toggle() } label: {
            HStack {
                Text((prefix ? title + ": " : "") + (options.first { $0.1 == selection }?.0 ?? "Select " + title)).lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .medium)).foregroundStyle(AppTheme.secondary)
            }
        }.buttonStyle(AppButtonStyle()).accessibilityLabel(title)
            .popover(isPresented: $expanded, arrowEdge: .bottom) {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(options.indices, id: \.self) { index in
                            let option = options[index]
                            AppSelectRow(text: option.0, selected: selection == option.1) {
                                selection = option.1; expanded = false
                            }
                        }
                    }.padding(6)
                }.frame(width: 250, height: min(CGFloat(options.count) * 34 + 12, 280))
                    .background(AppTheme.surface)
            }
    }
}
private struct AppSelectRow: View {
    let text: String
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false
    var body: some View {
        Button(action: action) {
            HStack {
                Text(text).font(AppTheme.font(13))
                Spacer()
                if selected { Image(systemName: "checkmark").font(.system(size: 11, weight: .medium)) }
            }.foregroundStyle(AppTheme.text).padding(.horizontal, 8).frame(height: 32)
                .background(hovered || selected ? AppTheme.selected : .clear, in: RoundedRectangle(cornerRadius: 5))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovered = $0 }
    }
}

extension View {
    func appAppearance() -> some View {
        self.font(AppTheme.font(13)).foregroundStyle(AppTheme.text)
            .tint(AppTheme.secondary).buttonStyle(AppButtonStyle())
            .textFieldStyle(AppTextFieldStyle())
            .presentationBackground(AppTheme.surface)
    }
}

extension View {
    func formSubmitShortcut() -> some View {
        #if os(macOS)
        keyboardShortcut(.return, modifiers: .command)
        #else
        keyboardShortcut(.return, modifiers: .control)
        #endif
    }
}

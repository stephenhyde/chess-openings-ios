import SwiftUI
import UIKit

enum Theme {
    static let blue = Color(hex: 0x14A08A)
    static let blueLip = Color(hex: 0x0E7F6D)
    static let green = Color(hex: 0x34C46A)
    static let greenLip = Color(hex: 0x23994F)
    static let greenSoft = Color(hex: 0xDDF7E6)
    static let red = Color(hex: 0xFF5A5F)
    static let redLip = Color(hex: 0xD63F45)
    static let redSoft = Color(hex: 0xFFE3E4)
    static let gold = Color(hex: 0xFFC23D)
    static let goldLip = Color(hex: 0xE09A12)
    static let flame = Color(hex: 0x14A08A)
    static let purple = Color(hex: 0x0E7F6D)

    static let ink = Color(hex: 0x22252B)
    static let inkSoft = Color(hex: 0x8A8D96)
    static let background = Color.white
    static let accentSoft = Color(hex: 0xEAF8F5)
    static let card = Color.white
    static let line = Color(hex: 0xE6E6E9)
    static let lineLip = Color(hex: 0xCDD3E1)
    static let locked = Color(hex: 0xE4E7EF)
    static let lockedLip = Color(hex: 0xC9CEDB)

    static let boardLight = Color(hex: 0xEEF7F4)
    static let boardDark = Color(hex: 0x9CCFC4)
    static let boardHighlight = Color(hex: 0xFFE27A)

    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// Big rounded button with a darker lip underneath that squashes when pressed.
struct ChunkyButtonStyle: ButtonStyle {
    var fill: Color = Theme.blue
    var lip: Color = Theme.blueLip
    var text: Color = .white
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && isEnabled
        configuration.label
            .font(Theme.rounded(17, .semibold))
            .foregroundStyle(isEnabled ? text : Theme.inkSoft)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(RoundedRectangle(cornerRadius: 12).fill(isEnabled ? (pressed ? lip : fill) : Theme.locked))
            .scaleEffect(pressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.08), value: pressed)
    }
}

/// White answer tile used for multiple-choice questions.
struct ChoiceTile: View {
    enum Look { case idle, selected, right, wrong, faded }

    let label: String
    let look: Look
    var size: CGFloat = 17
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Notation.styled(label, size: size)
                .multilineTextAlignment(.center)
                .foregroundStyle(textColor)
                .frame(maxWidth: .infinity, minHeight: 28)
                .padding(.vertical, 14)
                .padding(.horizontal, 12)
        }
        .buttonStyle(TileStyle(border: border, lip: lip, fill: fill))
        .opacity(look == .faded ? 0.5 : 1)
    }

    private var border: Color {
        switch look {
        case .idle, .faded: return Theme.line
        case .selected: return Theme.blue
        case .right: return Theme.green
        case .wrong: return Theme.red
        }
    }

    private var lip: Color {
        switch look {
        case .idle, .faded: return Theme.lineLip
        case .selected: return Theme.blueLip
        case .right: return Theme.greenLip
        case .wrong: return Theme.redLip
        }
    }

    private var fill: Color {
        switch look {
        case .selected: return Theme.accentSoft
        case .right: return Theme.greenSoft
        case .wrong: return Theme.redSoft
        default: return Theme.card
        }
    }

    private var textColor: Color {
        switch look {
        case .selected: return Theme.blueLip
        case .right: return Theme.greenLip
        case .wrong: return Theme.redLip
        default: return Theme.ink
        }
    }

    private struct TileStyle: ButtonStyle {
        let border: Color, lip: Color, fill: Color

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background(RoundedRectangle(cornerRadius: 12).fill(fill))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(border, lineWidth: border == Theme.line ? 1 : 1.5))
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
        }
    }
}

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func move() { UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.8) }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
    static func celebrate() {
        let generator = UIImpactFeedbackGenerator(style: .rigid)
        for i in 0..<4 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.09) { generator.impactOccurred() }
        }
    }
}

/// A wobble for wrong answers.
struct Shake: GeometryEffect {
    var travel: CGFloat = 8
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: travel * sin(animatableData * .pi * 4), y: 0))
    }
}

extension Notation {
    /// Text with chess glyphs drawn a bit larger than the letters around them, so "♞f3" reads well.
    static func styled(_ string: String, size: CGFloat, weight: Font.Weight = .bold) -> Text {
        var result = Text("")
        var run = ""
        for character in string {
            if let scalar = character.unicodeScalars.first, (0x2654...0x265F).contains(scalar.value) {
                if !run.isEmpty {
                    result = result + Text(run).font(Theme.rounded(size, weight))
                    run = ""
                }
                result = result + Text(String(character)).font(.system(size: size * 1.3)).baselineOffset(-size * 0.08)
            } else {
                run.append(character)
            }
        }
        if !run.isEmpty { result = result + Text(run).font(Theme.rounded(size, weight)) }
        return result
    }
}

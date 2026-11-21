import SwiftUI

struct DoubleXPOffer {
    let bonus: Int
    let action: () -> Void
}

struct LessonCompleteView: View {
    let outcome: LessonOutcome
    /// Shows the rewarded "Watch an ad: double XP" button when set.
    var doubleXP: DoubleXPOffer? = nil
    let onContinue: () -> Void
    @State private var appeared = false

    var body: some View {
        ZStack {
            VStack(spacing: 22) {
                Spacer()
                ZStack {
                    Circle().fill(Theme.gold.opacity(0.25)).frame(width: 170, height: 170)
                        .scaleEffect(appeared ? 1 : 0.4)
                    Circle().fill(Theme.gold).frame(width: 128, height: 128)
                        .overlay(Circle().strokeBorder(Theme.goldLip, lineWidth: 6))
                    Text(PieceKind.knight.solidGlyph)
                        .font(.system(size: 78))
                        .foregroundStyle(.white)
                        .rotationEffect(.degrees(appeared ? 0 : -25))
                }
                .scaleEffect(appeared ? 1 : 0.3)

                Text("Lesson complete!")
                    .font(Theme.rounded(32, .black))
                    .foregroundStyle(Theme.ink)

                HStack(spacing: 12) {
                    StatTile(title: "Total XP", value: "+\(outcome.xpGained)", icon: "star.fill", color: Theme.gold)
                    StatTile(title: "Accuracy", value: "\(Int((outcome.accuracy * 100).rounded()))%", icon: "target", color: Theme.green)
                    StatTile(title: "Streak", value: "\(outcome.streak)", icon: "clock.fill", color: Theme.flame)
                }
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 30)

                if let rank = outcome.rankUp {
                    HStack(spacing: 12) {
                        Text(rank.glyph).font(.system(size: 34)).foregroundStyle(Theme.purple)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Rank up!").font(Theme.rounded(14, .heavy)).foregroundStyle(Theme.purple).textCase(.uppercase)
                            Text("You're now a \(rank.title)").font(Theme.rounded(18, .bold)).foregroundStyle(Theme.ink)
                        }
                        Spacer()
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Theme.purple.opacity(0.12)))
                    .opacity(appeared ? 1 : 0)
                }
                Spacer()
                VStack(spacing: 14) {
                    if let doubleXP {
                        DoubleXPButton(bonus: doubleXP.bonus, action: doubleXP.action)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    Button("Continue", action: onContinue)
                        .buttonStyle(ChunkyButtonStyle())
                }
                .animation(.spring, value: doubleXP == nil)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)

            ConfettiView().allowsHitTesting(false).ignoresSafeArea()
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.6).delay(0.1)) { appeared = true }
        }
    }
}

struct StatTile: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(Theme.rounded(12, .heavy))
                .textCase(.uppercase)
                .foregroundStyle(.white)
                .padding(.vertical, 5)
            HStack(spacing: 5) {
                Image(systemName: icon)
                Text(value)
            }
            .font(Theme.rounded(20, .heavy))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 12).fill(.white))
            .padding(.horizontal, 2)
            .padding(.bottom, 2)
        }
        .background(RoundedRectangle(cornerRadius: 14).fill(color))
    }
}

struct StreakView: View {
    let streak: Int
    let days: [(label: String, active: Bool)]
    let onContinue: () -> Void
    @State private var count = 0
    @State private var flicker = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "clock.fill")
                .font(.system(size: 110))
                .foregroundStyle(Theme.flame)
                .scaleEffect(flicker ? 1.06 : 0.96, anchor: .bottom)
            VStack(spacing: 0) {
                Text("\(count)")
                    .font(Theme.rounded(80, .black))
                    .foregroundStyle(Theme.flame)
                    .contentTransition(.numericText())
                Text(streak == 1 ? "day streak started!" : "day streak!")
                    .font(Theme.rounded(28, .black))
                    .foregroundStyle(Theme.flame)
            }

            HStack(spacing: 10) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    VStack(spacing: 6) {
                        Text(day.label).font(Theme.rounded(13, .bold)).foregroundStyle(Theme.inkSoft)
                        ZStack {
                            Circle().fill(day.active ? Theme.flame : Theme.locked).frame(width: 34, height: 34)
                            if day.active {
                                Image(systemName: "checkmark").font(.system(size: 15, weight: .heavy)).foregroundStyle(.white)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 18).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.line, lineWidth: 2))

            Text("Come back tomorrow to keep it going.")
                .font(Theme.rounded(16, .medium))
                .foregroundStyle(Theme.inkSoft)
            Spacer()
            Button("Continue", action: onContinue)
                .buttonStyle(ChunkyButtonStyle())
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .onAppear {
            count = max(0, streak - 1)
            withAnimation(.easeInOut(duration: 0.7).repeatForever()) { flicker = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                Haptics.success()
                withAnimation(.spring(response: 0.4, dampingFraction: 0.5)) { count = streak }
            }
        }
    }
}

/// Paper confetti that bursts from the top and falls for a few seconds.
struct ConfettiView: View {
    private struct Bit {
        let x: Double, speed: Double, drift: Double, spin: Double, size: Double, delay: Double
        let color: Color
    }

    @State private var start = Date()
    private let bits: [Bit] = (0..<90).map { _ in
        Bit(x: .random(in: 0...1), speed: .random(in: 180...380), drift: .random(in: -60...60),
            spin: .random(in: 2...8), size: .random(in: 7...13), delay: .random(in: 0...0.6),
            color: [Theme.blue, Theme.green, Theme.gold, Theme.red, Theme.purple, Theme.flame].randomElement()!)
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSince(start)
                for bit in bits {
                    let local = t - bit.delay
                    guard local > 0, local < 4 else { continue }
                    let y = -20 + bit.speed * local + 60 * local * local
                    let x = bit.x * size.width + bit.drift * sin(local * 2)
                    guard y < size.height + 20 else { continue }
                    var piece = context
                    piece.translateBy(x: x, y: y)
                    piece.rotate(by: .radians(local * bit.spin))
                    piece.scaleBy(x: cos(local * bit.spin * 0.7), y: 1)
                    piece.fill(Path(CGRect(x: -bit.size / 2, y: -bit.size / 4, width: bit.size, height: bit.size / 2)),
                               with: .color(bit.color))
                }
            }
        }
    }
}

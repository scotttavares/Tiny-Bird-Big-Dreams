import SwiftUI

/// The coin shop: packs of boosters, and gems, paid for with the coins won by playing.
/// Nothing here costs money.
struct ShopView: View {
    let store: GameStore
    let sounds: SoundPlayer

    @Environment(\.dismiss) private var dismiss
    @State private var notice: String?

    private static func title(_ item: GameStore.ShopItem) -> String {
        if let booster = item.booster {
            return "3 x " + BoosterBar.name(booster)
        }
        return item == .mixed ? "Booster box" : "1 gem"
    }

    private static func line(_ item: GameStore.ShopItem) -> String {
        if item.booster != nil {
            return "Three for the price of two"
        }
        return item == .mixed ? "One of every booster" : "Gems carry a finished game on"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Coin Shop")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: Theme.fusion, startPoint: .leading, endPoint: .trailing))
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)

            HStack(spacing: 6) {
                CoinIcon(size: 22)
                Text(store.coins.formatted(.number.grouping(.automatic)))
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.counter)
                    .contentTransition(.numericText())
                Text("to spend")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.label)
            }
            .padding(.top, 8)

            Text(notice ?? "Win coins by scoring, clearing stages and opening the daily chest.")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(notice == nil ? Theme.label : Theme.counter)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.top, 6)
                .frame(minHeight: 40)

            ScrollView {
                VStack(spacing: 10) {
                    // In a boss stage the help for the fight comes first.
                    if store.isBossGame {
                        gemHeading("Boss help", count: store.gems)
                        ForEach(GameStore.GemItem.allCases.filter(\.isBossHelp)) { item in
                            gemRow(item)
                        }
                        gemHeading("For coins", count: nil)
                    }
                    ForEach(GameStore.ShopItem.allCases) { item in
                        row(item)
                    }
                    gemHeading("For gems", count: store.gems)
                    gemRow(.crate)
                    if !store.isBossGame {
                        Text("Shields and other boss help can be bought here during a boss stage.")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.label)
                            .multilineTextAlignment(.center)
                            .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
        }
        .background(Color(hex: 0x070A26).ignoresSafeArea())
    }

    private func gemHeading(_ title: String, count: Int?) -> some View {
        HStack(spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 13, weight: .black, design: .rounded))
                .foregroundStyle(Theme.counter)
            Spacer()
            if let count {
                Image(systemName: "diamond.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(hex: 0x8FF0FF))
                Text("\(count)")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white)
            }
        }
        .padding(.top, 8)
        .padding(.horizontal, 4)
    }

    private static func gemTitle(_ item: GameStore.GemItem) -> String {
        switch item {
        case .shield: return "Shield"
        case .slow: return "Slow the boss"
        case .headStart: return "Head start"
        case .crate: return "Booster crate"
        }
    }

    private static func gemLine(_ item: GameStore.GemItem) -> String {
        switch item {
        case .shield: return "Blocks the boss's next \(GameStore.shieldBlocks) strikes"
        case .slow: return "The boss strikes every \(GameStore.slowBossEvery) moves, not every \(GameStore.bossEvery)"
        case .headStart: return "\(GameStore.headStartPercent)% of the stage's score, banked now"
        case .crate: return "\(GameStore.crateBoosters) of every booster"
        }
    }

    private static func gemSymbol(_ item: GameStore.GemItem) -> String {
        switch item {
        case .shield: return "shield.fill"
        case .slow: return "tortoise.fill"
        case .headStart: return "flag.checkered"
        case .crate: return "shippingbox.fill"
        }
    }

    private func gemRow(_ item: GameStore.GemItem) -> some View {
        let isBought = store.bossHelp.contains(item)
        let canBuy = store.canBuy(item)
        let title = Self.gemTitle(item)
        let card = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button {
            if store.buy(item) {
                sounds.play(.bonus)
                notice = title + " bought!"
            } else {
                sounds.play(.tick)
                if isBought {
                    notice = title + " is already yours for this fight."
                } else if store.gems < item.price {
                    notice = "You need \(item.price - store.gems) more gems for that."
                } else {
                    notice = title + " only helps during a boss stage."
                }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: Self.gemSymbol(item))
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [Color(hex: 0x8FF0FF), Color(hex: 0xC08CFF)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Theme.cellFill))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.white)
                    Text(Self.gemLine(item))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.label)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    if isBought {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .black))
                            .foregroundStyle(Color.white)
                    } else {
                        Image(systemName: "diamond.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color(hex: 0x8FF0FF))
                        Text("\(item.price)")
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(Color.white)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Capsule().fill(isBought ? Color(hex: 0x1F9D63) : Color(hex: 0x4332C8)))
                .opacity(canBuy || isBought ? 1 : 0.45)
            }
            .padding(12)
            .background(card.fill(Theme.cellFill.opacity(0.5)))
            .overlay(card.strokeBorder(Theme.glassStroke, lineWidth: 1))
        }
        .buttonStyle(BounceButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(title), \(item.price) gems. " + Self.gemLine(item)))
    }

    @ViewBuilder
    private func picture(_ item: GameStore.ShopItem) -> some View {
        if let booster = item.booster {
            BoosterIcon(booster: booster, side: 46)
        } else if item == .mixed {
            Image(systemName: "shippingbox.fill")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFFE26A), Color(hex: 0xFF9F2E)], startPoint: .top, endPoint: .bottom))
                .frame(width: 46, height: 46)
        } else {
            Image(systemName: "diamond.fill")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0x8FF0FF), Color(hex: 0xC08CFF)], startPoint: .top, endPoint: .bottom))
                .frame(width: 46, height: 46)
        }
    }

    private func row(_ item: GameStore.ShopItem) -> some View {
        let canPay = store.coins >= item.price
        let title = Self.title(item)
        let card = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button {
            if store.buy(item) {
                sounds.play(.bonus)
                notice = title + " bought!"
            } else {
                sounds.play(.tick)
                let short = (item.price - store.coins).formatted(.number.grouping(.automatic))
                notice = "You need \(short) more coins for that."
            }
        } label: {
            HStack(spacing: 12) {
                picture(item)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.white)
                    Text(Self.line(item))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.label)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    CoinIcon(size: 18)
                    Text(item.price.formatted(.number.grouping(.automatic)))
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.white)
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Capsule().fill(LinearGradient(colors: Theme.flip.reversed(), startPoint: .top, endPoint: .bottom)))
                .opacity(canPay ? 1 : 0.45)
            }
            .padding(12)
            .background(card.fill(Theme.cellFill.opacity(0.5)))
            .overlay(card.strokeBorder(Theme.glassStroke, lineWidth: 1))
        }
        .buttonStyle(BounceButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(title), \(item.price) coins." + (canPay ? "" : " Not enough coins.")))
    }
}

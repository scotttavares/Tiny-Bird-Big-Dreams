import SwiftUI

/// The phone's half of the Apple TV trial. It only opens in place of the game when PAPERWARS_TV_TRIAL is set.
struct TrialPhoneScreen: View {
    private enum Step: Equatable {
        case ready
        case busy(String)
        case done(JoinTime, PingReport, told: Bool)
        case problem(TrialLinkError)
    }
    @State private var step = Step.ready
    @State private var guest: TrialGuest?
    @State private var interrupted = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 24) {
            Text("Apple TV test").font(.largeTitle.bold())
            switch step {
            case .ready: Text("Open Paper Wars on the Apple TV first, and use the same Wi-Fi as the TV.")
            case .busy(let words): ProgressView(words)
            case .done(let join, let report, let told): results(join, report, told)
            case .problem(let problem): Text(Self.message(for: problem))
            }
            Button(step == .ready ? "Find the TV" : "Try again") { Task { await run() } }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isBusy)
        }
        .multilineTextAlignment(.center)
        .padding(32)
        .onChange(of: scenePhase) {
            // Locking the phone or leaving the app spoils the test. (Apple's own question only makes the app inactive.)
            guard scenePhase == .background, isBusy else { return }
            interrupted = true
            Task { await guest?.leave() }
        }
    }

    private var isBusy: Bool { if case .busy = step { true } else { false } }

    private func results(_ join: JoinTime, _ report: PingReport, _ told: Bool) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
            GridRow { Text("Room"); Text(join.room) }
            GridRow { Text("Time to find it"); Text(Self.time(join.find)) }
            GridRow { Text("Time to connect"); Text(Self.time(join.connect)) }
            GridRow { Text("Usual round trip"); Text(report.received > 0 ? Self.time(report.median) : "none came back") }
            GridRow { Text("Slow round trip (95%)"); Text(report.received > 0 ? Self.time(report.p95) : "none came back") }
            GridRow { Text("Lost"); Text("\(report.sent - report.received) of \(report.sent)") }
            GridRow { Text("Result"); Text(report.verdict).bold() }
            if !told { GridRow { Text("The TV didn't get this result, so photograph this screen too.").gridCellColumns(2) } }
        }
        .monospacedDigit()
    }

    private func run() async {
        step = .busy("Looking for the TV...")
        interrupted = false
        let guest = TrialGuest()
        self.guest = guest
        do {
            let join = try await guest.join(timeout: .seconds(20))
            step = .busy("Room \(join.room): sending 100 messages. Keep the phone awake.")
            let report = await guest.ping(count: 100)
            let told = (try? await guest.send(report)) != nil
            step = .done(join, report, told: told)
        } catch {
            step = .problem(error as? TrialLinkError ?? .dropped)
        }
        if interrupted { step = .problem(.interrupted) }
        await guest.leave()
    }

    private static func time(_ ms: Double) -> String { "\(ms.formatted(.number.precision(.fractionLength(1)))) ms" }

    static func message(for problem: TrialLinkError) -> String {
        switch problem {
        case .denied: "Paper Wars isn't allowed to look for your TV. Turn it on in Settings > Privacy & Security > Local Network, then try again."
        case .notFound: "No TV found. Check that Paper Wars is open on the Apple TV and that both are on the same Wi-Fi."
        case .dropped: "The connection to the TV dropped. Try again."
        case .interrupted: "The phone locked or left Paper Wars, so this test doesn't count. Try again and keep this screen open."
        }
    }
}

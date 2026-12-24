import SwiftUI
import UIKit

/// Shows each finished picture as it comes.
private final class PictureView: UIView {
    func show(_ picture: Picture) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contents = picture.surface
        CATransaction.commit()
        CATransaction.flush()
    }
}

private struct PictureScreen: UIViewRepresentable {
    let view: PictureView
    func makeUIView(context: Context) -> PictureView { view }
    func updateUIView(_ view: PictureView, context: Context) {}
}

@MainActor
@Observable
private final class Trial {
    let room = RoomCode.random()
    let view = PictureView()
    var results: [CampaignResult] = []
    var finished = false
    var phone = PhoneState.waiting
    var problem: String?
    var linkProblem: String?
    private var drawing: Task<Void, Never>?
    private var host: TrialHost?

    /// The app is on screen. Coming back from the Home screen starts everything afresh: tvOS may have closed the room.
    func open() {
        guard host == nil else { return }
        UIApplication.shared.isIdleTimerDisabled = true
        linkProblem = nil
        let host = TrialHost(room: room)
        self.host = host
        Task {
            do { try await host.start() } catch { if self.host === host { linkProblem = "Phones can't join: \(error)" } }
            for await event in host.events where self.host === host { phone = phone.after(event) }
        }
        again()
    }

    /// The app has left the screen: a test that was cut short must not show a result.
    func close() {
        drawing?.cancel()
        finished = false
        guard let host else { return }
        self.host = nil
        Task { await host.stop() }
    }

    func again() {
        let before = drawing
        before?.cancel()
        finished = false
        phone = .waiting
        drawing = Task {
            await before?.value // its last row must not land among the new ones
            results = []
            problem = nil
            do {
                let run = try await Task.detached { try TrialRun() }.value
                let view = view
                for campaign in TrialRun.campaigns { results.append(try await run.run(campaign, for: .seconds(20)) { view.show($0) }) }
                finished = true
                // Keep drawing behind the results, so a phone's test always runs against a busy TV, as in a real battle.
                while true { _ = try await run.run("mistletoe", for: .seconds(60)) { view.show($0) } }
            } catch is CancellationError {
            } catch { problem = "\(error)" }
        }
    }
}

struct TrialScreen: View {
    @State private var trial = Trial()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            PictureScreen(view: trial.view).ignoresSafeArea()
            if trial.finished || trial.problem != nil { table } else { banner }
        }
        .font(.system(size: 29))
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active { trial.open() } else if scenePhase == .background { trial.close() }
        }
        .onPlayPauseCommand { trial.again() }
    }

    private var banner: some View {
        VStack {
            Spacer()
            Text("Test \(trial.results.count + 1) of \(TrialRun.campaigns.count)   ·   Room \(trial.room)")
                .padding(.horizontal, 24).padding(.vertical, 10)
                .background(.black.opacity(0.75), in: Capsule())
                .foregroundStyle(.white)
                .focusable() // the remote's buttons go to whatever has the focus
        }
    }

    private var table: some View {
        VStack(spacing: 28) {
            Text("Room \(trial.room)").font(.system(size: 48, weight: .bold))
            if let problem = trial.problem { Text("The test stopped: \(problem)") }
            Grid(alignment: .trailing, horizontalSpacing: 44, verticalSpacing: 14) {
                GridRow {
                    Text("Battle").gridColumnAlignment(.leading)
                    Text("Frames"); Text("Frames a second"); Text("Slow frame"); Text("Script"); Text("Drawing"); Text("Result")
                }.foregroundStyle(.secondary)
                ForEach(trial.results) { result in
                    GridRow {
                        Text(result.campaign.capitalized)
                        Text(result.total.count, format: .number)
                        Text(result.total.fps, format: .number.precision(.fractionLength(1)))
                        Text(Self.ms(result.total.p95)); Text(Self.ms(result.script.p95)); Text(Self.ms(result.drawing.p95))
                        Text(result.total.passes ? "PASS" : "TOO SLOW").bold()
                    }
                }
            }
            .monospacedDigit()
            Text(phone).monospacedDigit()
            Button("Run it again (or press Play/Pause)") { trial.again() }
            Text("These results are only for this Apple TV: \(Self.device)").foregroundStyle(.secondary)
        }
        .padding(60)
        .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 40))
        .foregroundStyle(.white)
    }

    private var phone: String {
        if let problem = trial.linkProblem { return problem }
        return switch trial.phone {
        case .waiting: "Phone: waiting for one to join"
        case .testing: "Phone: testing now..."
        case .left: "Phone: left before the test finished. NO RESULT"
        case .done(let report) where report.received == 0: "Phone: none of \(report.sent) messages came back. \(report.verdict)"
        case .done(let report): "Phone: \(report.received) of \(report.sent) messages back, usual \(Self.ms(report.median)), slow \(Self.ms(report.p95)). \(report.verdict)"
        }
    }

    private static func ms(_ value: Double) -> String { "\(value.formatted(.number.precision(.fractionLength(1)))) ms" }

    /// Which Apple TV this is, so a photo of the table says it all.
    private static var device: String {
        var info = utsname()
        uname(&info)
        let model = withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        #if DEBUG
        let build = "slow test build"
        #else
        let build = "full-speed build"
        #endif
        return "\(model), tvOS \(UIDevice.current.systemVersion), \(build)"
    }
}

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
    var phone: PingReport?
    var problem: String?
    var linkProblem: String?
    private var drawing: Task<Void, Never>?
    private var host: TrialHost?

    func open() {
        guard host == nil else { return }
        UIApplication.shared.isIdleTimerDisabled = true
        let host = TrialHost(room: room)
        self.host = host
        Task {
            do { try await host.start() } catch { linkProblem = "Phones can't join: \(error)" }
            for await report in host.reports { phone = report }
        }
        again()
    }

    func again() {
        let before = drawing
        before?.cancel()
        results = []
        finished = false
        problem = nil
        drawing = Task {
            await before?.value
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

    var body: some View {
        ZStack {
            PictureScreen(view: trial.view).ignoresSafeArea()
            if trial.finished || trial.problem != nil { table } else { banner }
        }
        .font(.system(size: 29))
        .onAppear { trial.open() }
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
                    Text("Frames a second"); Text("Slow frame"); Text("Script"); Text("Drawing"); Text("Result")
                }.foregroundStyle(.secondary)
                ForEach(trial.results) { result in
                    GridRow {
                        Text(result.campaign.capitalized)
                        Text(result.total.fps, format: .number.precision(.fractionLength(1)))
                        Text(Self.ms(result.total.p95)); Text(Self.ms(result.script.p95)); Text(Self.ms(result.drawing.p95))
                        Text(result.total.passes ? "PASS" : "TOO SLOW").bold()
                    }
                }
                Divider()
                GridRow {
                    Text("Phone")
                    if let phone = trial.phone {
                        Text("\(phone.received) of \(phone.sent) back"); Text(phone.received > 0 ? Self.ms(phone.p95) : "none")
                        Text("usual"); Text(phone.received > 0 ? Self.ms(phone.median) : "none"); Text(phone.verdict).bold()
                    } else {
                        Text(trial.linkProblem ?? "Waiting for a phone").gridCellColumns(5)
                    }
                }
            }
            .monospacedDigit()
            Button("Run it again (or press Play/Pause)") { trial.again() }
            Text(Self.device).foregroundStyle(.secondary)
        }
        .padding(60)
        .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 40))
        .foregroundStyle(.white)
    }

    private static func ms(_ value: Double) -> String { "\(value.formatted(.number.precision(.fractionLength(1)))) ms" }

    /// Which Apple TV this is, so a photo of the table says it all.
    private static var device: String {
        var info = utsname()
        uname(&info)
        let model = withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return "\(model), tvOS \(UIDevice.current.systemVersion)"
    }
}

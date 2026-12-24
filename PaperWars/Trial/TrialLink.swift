import Foundation
import Network

// The phone-to-TV link the Apple TV trial measures. Built into both trial apps; never merged.

/// The value that `share` of the list is at or below. 0 for an empty list.
func percentile(_ values: [Double], _ share: Double) -> Double {
    guard !values.isEmpty else { return 0 }
    return values.sorted()[max(0, Int((Double(values.count) * share).rounded(.up)) - 1)]
}

enum TrialLinkError: Error, Equatable {
    case denied, notFound, dropped, interrupted
}

enum RoomCode {
    /// Four letters, without the O and I that look like 0 and 1.
    static func random() -> String { String((0..<4).map { _ in "ABCDEFGHJKLMNPQRSTUVWXYZ".randomElement()! }) }
}

struct JoinTime: Equatable, Sendable {
    let room: String
    let find: Double // milliseconds
    let connect: Double
}

/// Times are in milliseconds and only cover the pings that came back.
struct PingReport: Codable, Equatable, Sendable {
    static let passMark = 100.0
    let sent: Int
    let received: Int
    let median: Double
    let p95: Double
    var passes: Bool { sent > 0 && received == sent && p95 < Self.passMark }
    var verdict: String { passes ? "PASS" : received < sent ? "MESSAGES LOST" : "TOO SLOW" }
}

enum TrialNet {
    static let service = "_paperwars._tcp"
    static let queue = DispatchQueue(label: "paperwars.trial.link")
    static let longestMessage = 64 * 1024

    static func parameters() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true // small messages go at once
        return NWParameters(tls: nil, tcp: tcp)
    }

    static func isDenied(_ error: NWError) -> Bool {
        if case .dns(let code) = error { return code == -65570 } // kDNSServiceErr_PolicyDenied
        return false
    }
}

/// What a message is, in its first byte.
private enum Kind: UInt8 { case ping = 1, report = 2 }

/// Each message is a 4-byte big-endian length, then the bytes.
private extension NWConnection {
    func bytes(_ count: Int) async throws -> Data {
        try await withCheckedThrowingContinuation { done in
            receive(minimumIncompleteLength: count, maximumLength: count) { data, _, _, error in
                if let data, data.count == count { done.resume(returning: data) } else { done.resume(throwing: error ?? TrialLinkError.dropped) }
            }
        }
    }

    func message() async throws -> Data {
        let length = try await bytes(4).reduce(0) { $0 << 8 | Int($1) }
        guard length > 0, length <= TrialNet.longestMessage else { throw TrialLinkError.dropped }
        return try await bytes(length)
    }

    func post(_ message: Data) async throws {
        var framed = Data((0..<4).map { UInt8(truncatingIfNeeded: message.count >> (24 - 8 * $0)) })
        framed.append(message)
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            send(content: framed, completion: .contentProcessed { error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            })
        }
    }
}

/// The TV's side: announces the room, sends every message straight back, and tells the screen what phones do.
actor TrialHost {
    enum Event: Equatable, Sendable { case joined, report(PingReport), left }
    nonisolated let room: String
    nonisolated let events: AsyncStream<Event>
    private let tell: AsyncStream<Event>.Continuation
    private let stopAfter: Int
    private var answered = 0
    private var listener: NWListener?
    private var phones: [NWConnection] = []

    /// `stopAfter` is for tests: the host goes away after answering that many pings.
    init(room: String, stopAfter: Int = .max) {
        self.room = room
        self.stopAfter = stopAfter
        (events, tell) = AsyncStream.makeStream()
    }

    var port: UInt16? { listener?.port?.rawValue }

    func start() async throws {
        let listener = try NWListener(using: TrialNet.parameters())
        self.listener = listener
        listener.service = NWListener.Service(name: room, type: TrialNet.service)
        listener.newConnectionHandler = { [weak self] phone in Task { await self?.welcome(phone) } }
        let (states, tell) = AsyncStream<NWListener.State>.makeStream()
        listener.stateUpdateHandler = { tell.yield($0) }
        listener.start(queue: TrialNet.queue)
        for await state in states {
            switch state {
            case .ready: return
            case .failed(let error): throw error
            case .cancelled: throw TrialLinkError.dropped
            default: continue
            }
        }
    }

    func stop() {
        listener?.cancel()
        phones.forEach { $0.cancel() }
        phones = []
        tell.finish()
    }

    private func welcome(_ phone: NWConnection) {
        phones.append(phone)
        tell.yield(.joined)
        phone.start(queue: TrialNet.queue)
        Task { await listen(to: phone) }
    }

    private func listen(to phone: NWConnection) async {
        while let message = try? await phone.message(), let kind = message.first.flatMap(Kind.init) {
            switch kind {
            case .ping:
                guard answered < stopAfter else { return stop() }
                answered += 1
                try? await phone.post(message)
                if answered >= stopAfter { return stop() }
            case .report:
                guard let report = try? JSONDecoder().decode(PingReport.self, from: message.dropFirst()) else { continue }
                tell.yield(.report(report))
                try? await phone.post(message) // so the phone knows it arrived
            }
        }
        phone.cancel()
        phones.removeAll { $0 === phone }
        tell.yield(.left)
    }
}

/// What the TV says about the phone. A new phone always wipes the last one's result, so an old PASS can't linger.
enum PhoneState: Equatable, Sendable {
    case waiting, testing, left, done(PingReport)

    func after(_ event: TrialHost.Event) -> PhoneState {
        switch event {
        case .joined: .testing
        case .report(let report): .done(report)
        case .left: self == .testing ? .left : self
        }
    }
}

/// The phone's side.
actor TrialGuest {
    private var tv: NWConnection?
    private var dropped = false
    private var confirmed = false
    private var sentAt: [UInt32: ContinuousClock.Instant] = [:]
    private var trips: [Double] = []
    private let clock = ContinuousClock() // it keeps counting while the phone is locked

    /// Finds the TV and connects. Without a room it takes the first TV it finds.
    func join(room: String? = nil, timeout: Duration) async throws -> JoinTime {
        let began = clock.now
        let (endpoint, name) = try await find(room, within: timeout)
        let found = clock.now
        try await connect(to: endpoint, within: timeout)
        return JoinTime(room: name, find: Self.ms(found - began), connect: Self.ms(clock.now - found))
    }

    /// Straight to a port on this device: for tests.
    func join(port: UInt16) async throws {
        try await connect(to: .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!), within: .seconds(5))
    }

    private func find(_ room: String?, within timeout: Duration) async throws -> (NWEndpoint, String) {
        enum News { case found(NWEndpoint, String), denied, allowed, failed, late }
        let browser = NWBrowser(for: .bonjour(type: TrialNet.service, domain: nil), using: TrialNet.parameters())
        let (news, tell) = AsyncStream<News>.makeStream()
        browser.stateUpdateHandler = { state in
            switch state {
            case .waiting(let error): if TrialNet.isDenied(error) { tell.yield(.denied) }
            case .failed(let error): tell.yield(TrialNet.isDenied(error) ? .denied : .failed)
            case .ready: tell.yield(.allowed)
            default: break
            }
        }
        browser.browseResultsChangedHandler = { results, _ in
            for result in results {
                if case .service(let name, _, _, _) = result.endpoint, room == nil || name == room { return _ = tell.yield(.found(result.endpoint, name)) }
            }
        }
        browser.start(queue: TrialNet.queue)
        let alarm = Task { try await Task.sleep(for: timeout); tell.yield(.late) }
        defer { browser.cancel(); alarm.cancel() }
        // "Denied" also shows while Apple's question is still on screen, so it only counts once time is up.
        var denied = false
        for await item in news {
            switch item {
            case .found(let endpoint, let name): return (endpoint, name)
            case .denied: denied = true
            case .allowed: denied = false
            case .failed: throw TrialLinkError.notFound
            case .late: throw denied ? TrialLinkError.denied : .notFound
            }
        }
        throw TrialLinkError.notFound
    }

    private func connect(to endpoint: NWEndpoint, within timeout: Duration) async throws {
        leave()
        let tv = NWConnection(to: endpoint, using: TrialNet.parameters())
        let (states, tell) = AsyncStream<NWConnection.State>.makeStream()
        tv.stateUpdateHandler = { tell.yield($0) }
        tv.start(queue: TrialNet.queue)
        let alarm = Task { try await Task.sleep(for: timeout); tv.cancel() }
        defer { alarm.cancel() }
        for await state in states {
            switch state {
            case .ready:
                self.tv = tv
                dropped = false
                Task { await listen(to: tv) }
                return
            case .failed, .cancelled:
                tv.cancel()
                throw TrialLinkError.dropped
            default: continue
            }
        }
        throw TrialLinkError.dropped
    }

    private func listen(to tv: NWConnection) async {
        while let message = try? await tv.message() {
            if message.first == Kind.report.rawValue { confirmed = true }
            guard message.first == Kind.ping.rawValue, message.count == 5 else { continue }
            let number = message.dropFirst().reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
            if let sent = sentAt.removeValue(forKey: number) { trips.append(Self.ms(clock.now - sent)) }
        }
        if tv === self.tv { dropped = true }
    }

    /// One ping every 50 ms. One that takes more than a second, or never goes out, is lost.
    func ping(count: Int) async -> PingReport {
        sentAt = [:]
        trips = []
        let began = clock.now
        for i in 0..<count {
            // More than a second behind means the phone was asleep: the rest are lost, not sent in a burst.
            guard let tv, !dropped, clock.now - began < .milliseconds(50 * i + 1000) else { break }
            let number = UInt32(i)
            sentAt[number] = clock.now
            let message = Data([Kind.ping.rawValue] + (0..<4).map { UInt8(truncatingIfNeeded: number >> (24 - 8 * UInt32($0))) })
            Task { try? await tv.post(message) }
            try? await clock.sleep(until: began + .milliseconds(50 * (i + 1)))
        }
        let last = clock.now
        while !dropped, !sentAt.isEmpty, clock.now - last < .seconds(1) { try? await clock.sleep(for: .milliseconds(5)) }
        let inTime = trips.filter { $0 <= 1000 }
        return PingReport(sent: count, received: inTime.count, median: percentile(inTime, 0.5), p95: percentile(inTime, 0.95))
    }

    /// Returns once the TV has said it got the report.
    func send(_ report: PingReport) async throws {
        confirmed = false
        guard let tv, !dropped else { throw TrialLinkError.dropped }
        try await tv.post(Data([Kind.report.rawValue]) + JSONEncoder().encode(report))
        let sent = clock.now
        while !confirmed {
            guard !dropped, clock.now - sent < .seconds(2) else { throw TrialLinkError.dropped }
            try await clock.sleep(for: .milliseconds(5))
        }
    }

    func leave() {
        tv?.cancel()
        tv = nil
    }

    private static func ms(_ time: Duration) -> Double { time / .milliseconds(1) }
}

import Foundation
import OSLog

private let logger = Logger(subsystem: "local.vpn-reconnect", category: "agent")

actor VPN {
    private enum State: String {
        case connected = "Connected"
        case connecting = "Connecting"
        case disconnecting = "Disconnecting"
        case disconnected = "Disconnected"
        case unavailable

        var message: String {
            switch self {
            case .connected: "VPNは接続済みです。"
            case .connecting: "VPNに接続中です。"
            case .disconnecting: "VPNを切断中です。"
            case .disconnected: "VPNは切断されています。"
            case .unavailable: "VPNの状態を取得できません。MacのVPN設定を確認してください。"
            }
        }
    }

    private let service: String
    private let shortcut: String
    private var nextAttempt: ContinuousClock.Instant?

    init(service: String, shortcut: String) {
        self.service = service
        self.shortcut = shortcut
    }

    func status() -> String {
        state().message
    }

    func connect() -> String {
        let current = state()
        if current == .connected {
            nextAttempt = nil
        }
        guard current == .disconnected else { return current.message }
        if let nextAttempt, ContinuousClock.now < nextAttempt {
            return "接続を試した直後です。少し待ってから /home-vpn on を実行してください。"
        }

        nextAttempt = ContinuousClock.now.advanced(by: .seconds(30))
        if run("/usr/bin/shortcuts", arguments: ["run", shortcut]) != nil {
            logger.notice("Requested VPN connection with Shortcuts")
            return "VPNの接続を開始するようMacに要求しました。接続結果は /home-vpn status で確認できます。"
        }
        logger.error("The VPN shortcut failed or timed out")
        return "VPNの接続開始に失敗しました。MacのVPN設定やショートカットを確認してください。"
    }

    private func state() -> State {
        let status = run("/usr/sbin/scutil", arguments: ["--nc", "status", service])
        let line = status?.split(whereSeparator: \.isNewline).first
        return line.flatMap { State(rawValue: String($0)) } ?? .unavailable
    }

    private func run(_ executable: String, arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let timeout = DispatchWorkItem {
                if process.isRunning { process.terminate() }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + .seconds(20), execute: timeout)
            defer { timeout.cancel() }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            return String(decoding: data, as: UTF8.self)
        } catch {
            return nil
        }
    }
}

struct SlackSettings: Sendable {
    let token: String
    let team: String
    let user: String

    init?(file: String) {
        guard let contents = try? String(contentsOfFile: file, encoding: .utf8) else { return nil }
        let values = contents.split(whereSeparator: \.isNewline).map(String.init)
        guard values.count == 3, values[0].hasPrefix("xapp-"),
              values[1].hasPrefix("T"), values[2].hasPrefix("U") || values[2].hasPrefix("W")
        else { return nil }
        (token, team, user) = (values[0], values[1], values[2])
    }
}

struct SlackSocket: Sendable {
    struct Command: Decodable {
        enum Action: String {
            case on, status
        }

        let command: String
        let text: String
        let teamID: String
        let userID: String
        let responseURL: URL?

        private enum CodingKeys: String, CodingKey {
            case command, text
            case teamID = "team_id"
            case userID = "user_id"
            case responseURL = "response_url"
        }

        func isAllowed(by settings: SlackSettings) -> Bool {
            command == "/home-vpn" && teamID == settings.team && userID == settings.user
        }

        var action: Action? {
            let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return input.isEmpty ? .status : Action(rawValue: input)
        }

        var replyURL: URL? {
            guard let url = responseURL, url.scheme == "https", let host = url.host,
                  host.hasSuffix(".slack.com"), url.path.hasPrefix("/commands/"),
                  url.user == nil, url.password == nil, url.port == nil
            else { return nil }
            return url
        }
    }

    private struct Envelope: Decodable {
        let type: String
        let envelope_id: String?
        let payload: Command?

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            type = try container.decode(String.self, forKey: .type)
            envelope_id = try container.decodeIfPresent(String.self, forKey: .envelope_id)
            payload = type == "slash_commands"
                ? try? container.decode(Command.self, forKey: .payload)
                : nil
        }

        private enum CodingKeys: String, CodingKey { case type, envelope_id, payload }
    }

    private struct Message: Encodable {
        let text: String
        let response_type = "ephemeral"
    }

    private struct Acknowledgment: Encodable {
        let envelope_id: String
        let payload: Message?
    }

    private struct Connection: Decodable {
        let ok: Bool
        let url: URL?
    }

    private enum ConnectionError: Error { case endpointUnavailable }

    let settings: SlackSettings
    let vpn: VPN
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 25
        return URLSession(configuration: configuration)
    }()
    private let socketSession = URLSession(configuration: .ephemeral)

    func run() async {
        while !Task.isCancelled {
            do {
                try await listen()
            } catch {
                logger.warning("Slack Socket Mode disconnected. Retrying in 15 seconds.")
            }
            try? await Task.sleep(for: .seconds(15))
        }
    }

    private func listen() async throws {
        var request = URLRequest(url: URL(string: "https://slack.com/api/apps.connections.open")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(settings.token)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await session.data(for: request)
        let connection = try JSONDecoder().decode(Connection.self, from: data)
        guard connection.ok, let url = connection.url, url.scheme == "wss" else {
            throw ConnectionError.endpointUnavailable
        }

        let socket = socketSession.webSocketTask(with: url)
        socket.resume()
        let heartbeat = Task { try await keepAlive(socket) }
        defer {
            heartbeat.cancel()
            socket.cancel(with: .goingAway, reason: nil)
        }

        while !Task.isCancelled {
            switch try await socket.receive() {
            case .string(let message):
                guard let envelope = try? JSONDecoder().decode(Envelope.self, from: Data(message.utf8))
                else { continue }
                if envelope.type == "hello" {
                    logger.info("Slack Socket Mode connected")
                } else if envelope.type == "disconnect" {
                    return
                }
                try await handle(envelope, socket: socket)
            default:
                continue
            }
        }
    }

    private func keepAlive(_ socket: URLSessionWebSocketTask) async throws {
        defer { socket.cancel(with: .goingAway, reason: nil) }
        while !Task.isCancelled {
            try await Task.sleep(for: .seconds(30))
            let deadline = Task {
                try await Task.sleep(for: .seconds(10))
                socket.cancel(with: .goingAway, reason: nil)
            }
            defer { deadline.cancel() }
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                socket.sendPing { error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume() }
                }
            }
        }
    }

    private func handle(_ envelope: Envelope, socket: URLSessionWebSocketTask) async throws {
        guard let id = envelope.envelope_id else { return }
        guard let command = envelope.payload, command.isAllowed(by: settings) else {
            let message = envelope.type == "slash_commands"
                ? Message(text: "このアカウントにはVPNの操作権限がありません。")
                : nil
            try await acknowledge(id, message, socket: socket)
            return
        }

        guard let action = command.action else {
            try await acknowledge(id, Message(text: "使い方： /home-vpn on または /home-vpn status"), socket: socket)
            return
        }
        let replyURL = command.replyURL
        let message = replyURL == nil
            ? "自宅Macでコマンドを受け付けました。Slackの応答先を確認できないため、結果は返せません。"
            : "自宅Macでコマンドを受け付けました。"
        try await acknowledge(id, Message(text: message), socket: socket)
        Task {
            let reply = action == .on ? await vpn.connect() : await vpn.status()
            if let replyURL { await respond(reply, to: replyURL) }
        }
    }

    private func acknowledge(_ id: String, _ message: Message?, socket: URLSessionWebSocketTask) async throws {
        let ack = Acknowledgment(envelope_id: id, payload: message)
        let data = try JSONEncoder().encode(ack)
        try await socket.send(.string(String(decoding: data, as: UTF8.self)))
    }

    private func respond(_ text: String, to url: URL) async {
        do {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(Message(text: text))
            let (_, response) = try await session.data(for: request)
            if let response = response as? HTTPURLResponse, !(200..<300).contains(response.statusCode) {
                logger.warning("Slack rejected the VPN response (HTTP \(response.statusCode, privacy: .public))")
            }
        } catch {
            logger.warning("Could not send the VPN response to Slack")
        }
    }
}

@main
struct VPNReconnect {
    static func main() async {
        let args = CommandLine.arguments
        guard args.count == 4 else {
            logger.error("Expected a VPN service name, Slack settings path and shortcut name")
            return
        }
        guard let settings = SlackSettings(file: args[2]) else {
            if FileManager.default.fileExists(atPath: args[2]) {
                logger.error("Invalid Slack settings")
            }
            return
        }
        let vpn = VPN(service: args[1], shortcut: args[3])
        await SlackSocket(settings: settings, vpn: vpn).run()
    }
}

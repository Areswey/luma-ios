import Foundation

// Keep the previous preference keys so upgrades preserve the user's selection.
enum Narrator: String, CaseIterable, Identifiable {
    case ning = "柔和"
    case xia = "轻快"
    case chuan = "低沉"
    var id: String { rawValue }
    var slot: Int {
        switch self {
        case .ning: 0
        case .xia: 1
        case .chuan: 2
        }
    }
    var name: String {
        switch self {
        case .ning: "晚宁"
        case .xia: "晴夏"
        case .chuan: "远川"
        }
    }
    var style: String {
        switch self {
        case .ning: "轻柔女声"
        case .xia: "沉静女声"
        case .chuan: "温润男声"
        }
    }
    var icon: String {
        switch self {
        case .ning: "moon.stars"
        case .xia: "sun.max"
        case .chuan: "mountain.2"
        }
    }
    init(_ preference: String) { self = Self(rawValue: preference) ?? .ning }

    static let example = "先让肩膀慢慢地放松，双手自然地放在腿上。接下来，我们一起感受呼吸的节奏。"
    static let timings: [[[Double]]] = {
        guard let url = Bundle.main.url(forResource: "Narrations", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let timings = try? JSONDecoder().decode([[[Double]]].self, from: data)
        else { return [] }
        return timings
    }()
    func track(_ n: Int) throws -> URL {
        guard let url = Bundle.main.url(forResource: "read-\(slot)-\(n)", withExtension: "m4a") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return url
    }
    func timed(_ letter: Letter) -> Letter {
        guard let n = letter.audio, Self.timings.indices.contains(slot), Self.timings[slot].indices.contains(n)
        else { return letter }
        var copy = letter
        let spans = Self.timings[slot][n]
        guard spans.count == copy.lines.count else { return letter }
        copy.spans = spans
        copy.seconds = spans.reduce(0, +)
        return copy
    }
}

struct Passage: Equatable {
    let text: String
    let from: Double
    let to: Double

    // Split at punctuation, keeping every chunk within the model's token window.
    static func split(_ o: Letter, full: Bool) -> [Passage] {
        var result = [Passage]()
        for (i, line) in o.lines.prefix(full ? o.lines.count : 3).enumerated() {
            let start = o.start(i)
            let duration = o.start(i + 1) - start
            var chars = Array(line)
            if chars.isEmpty { continue }
            let count = chars.count
            while !chars.isEmpty {
                let cap = min(chars.count, 35)
                var length = cap
                if cap < chars.count {
                    if let cut = chars.prefix(cap).lastIndex(where: { "，。！？；：、,.!?;: ".contains($0) }), cut >= 4 {
                        length = cut + 1
                    }
                    if chars.count - length <= 4 { length = chars.count }
                }
                let offset = count - chars.count
                let text = String(chars.prefix(length)).clean
                chars.removeFirst(length)
                guard text.contains(where: { $0.isLetter || $0.isNumber }) else { continue }
                let from = start + duration * Double(offset) / Double(count)
                let to =
                    chars.isEmpty ? o.start(i + 1) : start + duration * Double(offset + length) / Double(count)
                result.append(Passage(text: text, from: from, to: to))
            }
        }
        return result
    }
}

// The simulator and the Mac share loopback. No content is sent to a remote TTS provider.
// Personal audio only lives in memory for the current letter.
enum LocalNarrator {
    private struct Request: Encodable {
        let speaker: Int
        let passages: [String]
    }
    private static let client: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.connectionProxyDictionary = [:]
        config.timeoutIntervalForRequest = 120
        config.timeoutIntervalForResource = 150
        return URLSession(configuration: config)
    }()
    static func synthesize(_ passages: [Passage], voice: Narrator) async throws -> [Data] {
        try Task.checkCancellation()
        var request = URLRequest(url: URL(string: "http://127.0.0.1:49372/read")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("simulator", forHTTPHeaderField: "X-Luma-Client")
        request.httpBody = try JSONEncoder().encode(Request(speaker: voice.slot, passages: passages.map(\.text)))
        let (bytes, response) = try await client.data(for: request)
        try Task.checkCancellation()
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        var index = 0
        var result = [Data]()
        for _ in passages {
            guard index + 4 <= bytes.count else { throw URLError(.cannotDecodeContentData) }
            let size = bytes.withUnsafeBytes {
                Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: index, as: UInt32.self)))
            }
            index += 4
            guard size > 44, index + size <= bytes.count, bytes[index..<(index + 4)].elementsEqual("RIFF".utf8)
            else { throw URLError(.cannotDecodeContentData) }
            result.append(bytes.subdata(in: index..<(index + size)))
            index += size
        }
        guard index == bytes.count else { throw URLError(.cannotDecodeContentData) }
        return result
    }
}

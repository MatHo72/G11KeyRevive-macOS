import Foundation

public enum Action: Equatable {
    case none
    case keys([String])
    case app(String)     // sökväg till .app
    case shell(String)

    /// En påbörjad men tom inställning gör ingenting och sparas inte.
    public var isComplete: Bool {
        switch self {
        case .none: return false
        case .keys(let k): return splitKeys(k).key != nil
        case .app(let s), .shell(let s): return !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
}

/// Ange antingen name (G1–G18, M1–M3, MR) eller råa byte/mask från 'g11ctl watch'.
public struct Mapping: Codable, Equatable {
    public var name: String?
    public var profile: Int?      // 1–3 = bara i den profilen; utelämnad = alla
    public var report: UInt32?
    public var byte: Int?
    public var mask: Int?
    public var keys: [String]?
    public var app: String?
    public var shell: String?

    public init(name: String, profile: Int? = nil, action: Action) {
        self.name = name
        self.profile = profile
        switch action {
        case .none: break
        case .keys(let k): keys = k
        case .app(let a): app = a
        case .shell(let s): shell = s
        }
    }

    var isRaw: Bool { byte != nil && mask != nil }
    public var action: Action {
        if let keys { return .keys(keys) }
        if let app { return .app(app) }
        if let shell { return .shell(shell) }
        return .none
    }
    func matches(_ key: String) -> Bool { !isRaw && name?.uppercased() == key }
}

public struct Config: Codable, Equatable {
    public var mappings: [Mapping]
    public init(mappings: [Mapping] = []) { self.mappings = mappings }

    /// Mappningar för en tangent. En egen inställning i profilen går före den gemensamma.
    public func active(_ key: String, profile: Int) -> [Mapping] {
        let mine = mappings.filter { $0.matches(key) }
        let specific = mine.filter { $0.profile == profile }
        return specific.isEmpty ? mine.filter { $0.profile == nil } : specific
    }
    public func action(_ key: String, profile: Int) -> Action {
        active(key, profile: profile).first?.action ?? .none
    }
    public func isPerProfile(_ key: String) -> Bool {
        mappings.contains { $0.matches(key) && $0.profile != nil }
    }

    /// profile nil = samma i alla profiler.
    public mutating func set(_ action: Action, for key: String, profile: Int?) {
        if profile != nil { splitPerProfile(key) }
        mappings.removeAll { $0.matches(key) && (profile == nil || $0.profile == profile) }
        if action != .none { mappings.append(Mapping(name: key, profile: profile, action: action)) }
    }
    /// Gör om en gemensam inställning till tre likadana, en per profil.
    public mutating func splitPerProfile(_ key: String) {
        guard mappings.contains(where: { $0.matches(key) && $0.profile == nil }) else { return }
        let split = (1...3).flatMap { p in
            active(key, profile: p).map { m -> Mapping in var c = m; c.profile = p; return c }
        }
        mappings.removeAll { $0.matches(key) }
        mappings += split
    }

    // MARK: Fil

    public static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("G11KeyRevive/config.json")
    }
    public static func load(_ url: URL) throws -> Config {
        try JSONDecoder().decode(Config.self, from: Data(contentsOf: url))
    }
    public func save(_ url: URL) throws {
        var out = self
        out.mappings.removeAll { !$0.isRaw && !$0.action.isComplete }
        let names = gKeyNames + ["MR", "M1", "M2", "M3"]
        func order(_ i: Int, _ m: Mapping) -> (Int, Int, Int) {
            (names.firstIndex(of: m.name?.uppercased() ?? "") ?? names.count, m.profile ?? 0, i)
        }
        out.mappings = out.mappings.enumerated()
            .sorted { order($0.offset, $0.element) < order($1.offset, $1.element) }.map(\.element)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try enc.encode(out).write(to: url, options: .atomic)
    }
}

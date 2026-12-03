import Foundation

/// One action slot in an Oryx revision key (`tap`, `hold`, `doubleTap`, `tapHold`).
nonisolated public struct OryxKeyAction: Decodable, Sendable, Equatable {
    public var code: String?
    /// Target layer for layer-link codes such as `TO`, `MO`, `OSL`.
    public var layer: Int?
    public var modifiers: OryxModifiers?
}

nonisolated public struct OryxModifiers: Decodable, Sendable, Equatable {
    public var leftCtrl: Bool?
    public var rightCtrl: Bool?
    public var leftAlt: Bool?
    public var rightAlt: Bool?
    public var leftShift: Bool?
    public var rightShift: Bool?
    public var leftGui: Bool?
    public var rightGui: Bool?
}

/// One physical key in an Oryx revision. Geometry is fixed for the Moonlander, so the
/// importer only needs the actions and the user's custom label / glow colour.
nonisolated public struct OryxKey: Decodable, Sendable, Equatable {
    public var tap: OryxKeyAction?
    public var hold: OryxKeyAction?
    public var doubleTap: OryxKeyAction?
    public var tapHold: OryxKeyAction?
    /// The label the user typed in Oryx; overrides the tap action's label.
    public var customLabel: String?
    public var glowColor: String?
}

nonisolated public struct OryxLayer: Decodable, Sendable, Equatable {
    public var position: Int
    public var title: String
    public var color: String?
    /// Oryx returns this field as a GraphQL `Json` scalar, i.e. an array of key objects.
    public var keys: [OryxKey]?
}

nonisolated public struct OryxRevision: Decodable, Sendable, Equatable {
    public var hashId: String?
    public var layers: [OryxLayer]?
}

nonisolated public struct OryxLayout: Decodable, Sendable, Equatable {
    public var title: String?
    public var revision: OryxRevision?
}

// MARK: - Startup metadata

/// The keycode label table Keymapp ships with, served by Oryx at
/// `https://configure.zsa.io/keymapp-startup-data.json?release=latest`.
nonisolated public struct OryxMetadata: Decodable, Sendable {
    public var keys: [OryxMetadataKey]?
}

nonisolated public struct OryxMetadataKey: Decodable, Sendable {
    public var code: String?
    public var label: String?
    public var os: [String: OryxMetadataVariant]?
}

nonisolated public struct OryxMetadataVariant: Decodable, Sendable {
    public var label: String?
}

// MARK: - Errors

nonisolated public enum OryxImportError: Error, LocalizedError, Equatable, Sendable {
    case invalidResponse
    case httpStatus(Int)
    case graphQLErrors([String])
    case missingLayout
    case missingRevision
    case missingLayers
    case unsupportedKeyCount(Int)
    case invalidData(String)

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Oryx returned an unexpected response."
        case let .httpStatus(status):
            return "Oryx returned HTTP \(status)."
        case let .graphQLErrors(messages):
            return "Oryx: \(messages.joined(separator: "; "))"
        case .missingLayout:
            return "Oryx has no layout for that board revision."
        case .missingRevision, .missingLayers:
            return "Oryx returned an empty layout."
        case let .unsupportedKeyCount(count):
            return "Oryx returned \(count) keys, expected \(Keymap.moonlanderKeyCount)."
        case let .invalidData(message):
            return message
        }
    }
}

// MARK: - Importer

/// Imports the layout a connected board is running straight from Oryx, without
/// Keymapp, Python, or rebuilding the app.
///
/// The GraphQL revision contains the user's custom labels and glow colours, so the
/// result has the same fidelity as `scripts/import-keymapp.py` (which reads the same
/// revision out of Keymapp's local cache).
nonisolated public enum OryxImporter {
    public static let graphQLEndpoint = URL(string: "https://oryx.zsa.io/graphql")!
    public static let metadataEndpoint = URL(string: "https://configure.zsa.io/keymapp-startup-data.json?release=latest")!
    private static let geometry = "moonlander"

    /// Fetches the layout revision and keycode metadata, and normalizes them into a
    /// `Keymap` that matches the bundled keymap's shape.
    public static func fetchKeymap(layoutHash: String, revision: String) async throws -> Keymap {
        async let layoutPayload = fetchLayoutPayload(layoutHash: layoutHash, revision: revision)
        async let metadataPayload = fetchMetadataPayload()
        let layout = try decodeLayout(from: try await layoutPayload)
        let metadata = try decodeMetadata(from: try await metadataPayload)
        return try buildKeymap(layout: layout, metadata: metadata, layoutHash: layoutHash, fallbackRevision: revision)
    }

    /// Decodes the `{ data: { layout: ... } }` GraphQL envelope.
    public static func decodeLayout(from data: Data) throws -> OryxLayout {
        let response: GraphQLResponse
        do {
            response = try JSONDecoder().decode(GraphQLResponse.self, from: data)
        } catch {
            throw OryxImportError.invalidData(error.localizedDescription)
        }
        if let errors = response.errors, !errors.isEmpty {
            throw OryxImportError.graphQLErrors(errors.map(\.message))
        }
        guard let layout = response.data?.layout else {
            throw OryxImportError.missingLayout
        }
        return layout
    }

    public static func decodeMetadata(from data: Data) throws -> OryxMetadata {
        do {
            return try JSONDecoder().decode(OryxMetadata.self, from: data)
        } catch {
            throw OryxImportError.invalidData(error.localizedDescription)
        }
    }

    /// Normalizes an Oryx layout exactly like `scripts/import-keymapp.py`:
    /// custom labels win over tap labels, modifier chords use macOS symbols, layer
    /// links render as `TO <title>`, and `KC_NO` / `KC_TRANSPARENT` become
    /// disabled / transparent bindings.
    public static func buildKeymap(
        layout: OryxLayout,
        metadata: OryxMetadata,
        layoutHash: String,
        fallbackRevision: String? = nil
    ) throws -> Keymap {
        guard let revision = layout.revision else {
            throw OryxImportError.missingRevision
        }
        let layers = (revision.layers ?? []).sorted { $0.position < $1.position }
        guard !layers.isEmpty else {
            throw OryxImportError.missingLayers
        }
        for layer in layers where layer.keys?.count != Keymap.moonlanderKeyCount {
            throw OryxImportError.unsupportedKeyCount(layer.keys?.count ?? 0)
        }
        guard let revisionID = revision.hashId ?? fallbackRevision, !revisionID.isEmpty else {
            throw OryxImportError.missingRevision
        }

        let byCode = metadataIndex(metadata)
        let layerTitles = Dictionary(layers.map { ($0.position, $0.title) }, uniquingKeysWith: { _, new in new })
        let geometry = try Keymap.bundled().keys
        guard geometry.count == Keymap.moonlanderKeyCount else {
            throw OryxImportError.unsupportedKeyCount(geometry.count)
        }

        let outLayers = layers.map { layer in
            Layer(
                index: layer.position,
                title: layer.title,
                bindings: (layer.keys ?? []).map {
                    binding(for: $0, byCode: byCode, layerTitles: layerTitles, layerColor: layer.color)
                }
            )
        }
        let keymap = Keymap(
            title: layout.title ?? "",
            revision: revisionID,
            layoutHash: layoutHash,
            keys: geometry,
            layers: outLayers
        )
        try keymap.validate()
        return keymap
    }

    // MARK: - Networking

    private static func fetchLayoutPayload(layoutHash: String, revision: String) async throws -> Data {
        var request = URLRequest(url: graphQLEndpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("MoonlanderOverlay/1.0", forHTTPHeaderField: "User-Agent")
        let payload = GraphQLRequest(
            query: layoutQuery,
            variables: ["hashId": layoutHash, "revisionId": revision, "geometry": geometry]
        )
        request.httpBody = try JSONEncoder().encode(payload)
        return try await data(for: request)
    }

    private static func fetchMetadataPayload() async throws -> Data {
        var request = URLRequest(url: metadataEndpoint)
        request.timeoutInterval = 20
        request.setValue("MoonlanderOverlay/1.0", forHTTPHeaderField: "User-Agent")
        return try await data(for: request)
    }

    private static func data(for request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw OryxImportError.invalidResponse
        }
        guard (200 ..< 300).contains(http.statusCode) else {
            throw OryxImportError.httpStatus(http.statusCode)
        }
        return data
    }

    private static let layoutQuery = """
        query getLayout($hashId: String!, $revisionId: String!, $geometry: String) {
          layout(hashId: $hashId, geometry: $geometry, revisionId: $revisionId) {
            title
            geometry
            revision {
              hashId
              layers { position title color keys }
            }
          }
        }
        """

    private struct GraphQLRequest: Encodable {
        var query: String
        var variables: [String: String]
    }

    private struct GraphQLResponse: Decodable {
        var data: GraphQLData?
        var errors: [GraphQLError]?
    }

    private struct GraphQLData: Decodable {
        var layout: OryxLayout?
    }

    private struct GraphQLError: Decodable {
        var message: String
    }

    // MARK: - Normalization (ported from scripts/import-keymapp.py)

    private static let disabledCode = "KC_NO"
    private static let transparentCode = "KC_TRANSPARENT"
    private static let layerLinkCodes: Set<String> = ["TO", "MO", "OSL", "TG", "TT", "DF", "LT", "LM", "PDF"]

    /// Revision codes that Oryx's metadata table spells differently.
    private static let codeAliases: [String: String] = [
        "AU_TOGG": "AU_TOG",
        "KC_BSPC": "KC_BSPACE",
        "KC_BSLS": "KC_BSLASH",
        "KC_CAPS": "KC_CAPSLOCK",
        "KC_LBRC": "KC_LBRACKET",
        "KC_LEFT_ALT": "KC_LALT",
        "KC_LEFT_CTRL": "KC_LCTRL",
        "KC_LEFT_GUI": "KC_LGUI",
        "KC_LEFT_SHIFT": "KC_LSHIFT",
        "KC_PGDN": "KC_PGDOWN",
        "KC_PAGE_UP": "KC_PGUP",
        "KC_ESC": "KC_ESCAPE",
        "KC_ENT": "KC_ENTER",
        "KC_DEL": "KC_DELETE",
        "KC_SPC": "KC_SPACE",
        "KC_LSFT": "KC_LSHIFT",
        "KC_RSFT": "KC_RSHIFT",
        "KC_PAGE_DOWN": "KC_PGDOWN",
        "KC_QUOT": "KC_QUOTE",
        "KC_GRV": "KC_GRAVE",
        "KC_COMM": "KC_COMMA",
        "KC_SLSH": "KC_SLASH",
        "KC_EQL": "KC_EQUAL",
        "KC_MINS": "KC_MINUS",
        "KC_RBRC": "KC_RBRACKET",
        "KC_RIGHT_ALT": "KC_RALT",
        "KC_RIGHT_CTRL": "KC_RCTRL",
        "KC_RIGHT_GUI": "KC_RGUI",
        "KC_RIGHT_SHIFT": "KC_RSHIFT",
        "KC_SCLN": "KC_SCOLON",
        "MU_TOGG": "MU_TOG",
    ]

    /// Codes with no Oryx metadata entry at all.
    private static let fallbackLabels: [String: String] = [
        "MU_NEXT": "Music next",
        "QK_BOOT": "Bootloader",
    ]

    /// Metadata labels rewritten to fit a keycap (the overlay truncates long words).
    private static let displayLabels: [String: String] = [
        "Arrow up": "↑",
        "Arrow down": "↓",
        "Arrow left": "←",
        "Arrow right": "→",
        "Backspace": "⌫",
        "Delete": "⌦",
        "Del": "⌦",
        "Enter": "⏎",
        "Tab": "⇥",
        "Caps lock": "Caps",
        "Dictation (macOS)": "Dictation",
        "Left shift": "L⇧",
        "Right shift": "R⇧",
        "Left Ctrl": "L⌃",
        "Right Ctrl": "R⌃",
        "Left Option": "L⌥",
        "Right Option (macOS)": "R⌥",
        "Left Command": "L⌘",
        "Right Command": "R⌘",
    ]

    private static func metadataIndex(_ metadata: OryxMetadata) -> [String: OryxMetadataKey] {
        var byCode: [String: OryxMetadataKey] = [:]
        for entry in metadata.keys ?? [] {
            guard let code = entry.code, byCode[code] == nil else { continue }
            byCode[code] = entry
        }
        return byCode
    }

    private static func entryLabel(_ entry: OryxMetadataKey) -> String? {
        if let label = entry.label, !label.isEmpty {
            return label
        }
        for name in ["osx", "others", "win", "linux"] {
            if let label = entry.os?[name]?.label, !label.isEmpty {
                return label
            }
        }
        return nil
    }

    private static func label(for code: String, byCode: [String: OryxMetadataKey]) -> String {
        for candidate in [code, codeAliases[code]].compactMap({ $0 }) {
            guard let entry = byCode[candidate], let label = entryLabel(entry) else { continue }
            return displayLabels[label] ?? label
        }
        if let fallback = fallbackLabels[code] {
            return fallback
        }
        return code
    }

    private static func render(
        _ action: OryxKeyAction,
        byCode: [String: OryxMetadataKey],
        layerTitles: [Int: String]
    ) -> String {
        let code = action.code ?? ""
        if code == disabledCode || code == transparentCode {
            return ""
        }
        var parts: [String] = []
        let modifierFlags: [(Bool?, String)] = [
            (action.modifiers?.leftCtrl, "⌃"),
            (action.modifiers?.rightCtrl, "⌃"),
            (action.modifiers?.leftAlt, "⌥"),
            (action.modifiers?.rightAlt, "⌥"),
            (action.modifiers?.leftShift, "⇧"),
            (action.modifiers?.rightShift, "⇧"),
            (action.modifiers?.leftGui, "⌘"),
            (action.modifiers?.rightGui, "⌘"),
        ]
        for (isOn, symbol) in modifierFlags where isOn == true {
            parts.append(symbol)
        }
        if layerLinkCodes.contains(code), let layer = action.layer {
            parts.append("\(label(for: code, byCode: byCode)) \(layerTitles[layer] ?? String(layer))")
        } else {
            parts.append(label(for: code, byCode: byCode))
        }
        return parts.joined()
    }

    private static func binding(
        for key: OryxKey,
        byCode: [String: OryxMetadataKey],
        layerTitles: [Int: String],
        layerColor: String?
    ) -> KeyBinding {
        let present = [key.tap, key.hold, key.doubleTap, key.tapHold].compactMap { $0 }
        let actionable = present.filter { action in
            guard let code = action.code else { return true }
            return code != disabledCode && code != transparentCode
        }
        let glow = key.glowColor.flatMap { $0.isEmpty ? nil : $0 }
        let layer = layerColor.flatMap { $0.isEmpty ? nil : $0 }
        let color = glow ?? layer

        if actionable.isEmpty {
            let transparent = present.isEmpty || present.contains { $0.code == transparentCode }
            return KeyBinding(kind: transparent ? .transparent : .disabled, color: color)
        }

        let custom = key.customLabel.flatMap { $0.isEmpty ? nil : $0 }
        let tap = custom ?? key.tap.map { render($0, byCode: byCode, layerTitles: layerTitles) } ?? ""
        let hold = key.hold.map { render($0, byCode: byCode, layerTitles: layerTitles) } ?? ""
        let extra = [key.doubleTap, key.tapHold]
            .compactMap { $0.map { render($0, byCode: byCode, layerTitles: layerTitles) } }
            .filter { !$0.isEmpty }
            .joined(separator: " / ")

        return KeyBinding(kind: .mapped, tap: tap, hold: hold, extra: extra, color: color)
    }
}

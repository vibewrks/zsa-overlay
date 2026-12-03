import Foundation
import Testing

@testable import MoonlanderOverlayKit

// MARK: - Fixtures

private func action(
    _ code: String,
    layer: Int? = nil,
    modifiers: OryxModifiers? = nil
) -> OryxKeyAction {
    OryxKeyAction(code: code, layer: layer, modifiers: modifiers)
}

private func key(
    tap: OryxKeyAction? = nil,
    hold: OryxKeyAction? = nil,
    doubleTap: OryxKeyAction? = nil,
    tapHold: OryxKeyAction? = nil,
    customLabel: String? = nil,
    glowColor: String? = nil
) -> OryxKey {
    OryxKey(
        tap: tap,
        hold: hold,
        doubleTap: doubleTap,
        tapHold: tapHold,
        customLabel: customLabel,
        glowColor: glowColor
    )
}

private func entry(_ code: String, _ label: String? = nil) -> OryxMetadataKey {
    OryxMetadataKey(code: code, label: label, os: nil)
}

private func metadata(_ entries: [OryxMetadataKey]) -> OryxMetadata {
    OryxMetadata(keys: entries)
}

private let commonMetadata = metadata([
    entry("KC_1", "1"),
    entry("KC_A", "A"),
    entry("KC_S", "S"),
    entry("KC_LSHIFT", "Left shift"),
    entry("TO", "TO"),
])

/// A full 72-key layer, transparent except for the supplied overrides.
private func layer(
    position: Int = 0,
    title: String = "base",
    color: String? = nil,
    overrides: [Int: OryxKey] = [:]
) -> OryxLayer {
    let keys = (0 ..< Keymap.moonlanderKeyCount).map { overrides[$0] ?? OryxKey() }
    return OryxLayer(position: position, title: title, color: color, keys: keys)
}

private func layout(_ layers: [OryxLayer], title: String = "test layout") -> OryxLayout {
    OryxLayout(title: title, revision: OryxRevision(hashId: "nlzgA0", layers: layers))
}

private func build(_ layers: [OryxLayer], metadata: OryxMetadata = commonMetadata) throws -> Keymap {
    try OryxImporter.buildKeymap(
        layout: layout(layers),
        metadata: metadata,
        layoutHash: "GMrOw"
    )
}

// MARK: - Normalization

@Suite("Oryx normalization")
struct OryxNormalizationTests {

    @Test func customLabelOverridesTheTapAction() throws {
        let keymap = try build([
            layer(overrides: [0: key(tap: action("KC_1"), hold: action("KC_LSFT"), customLabel: "1 !")])
        ])
        let binding = keymap.layers[0].bindings[0]
        #expect(binding.kind == .mapped)
        #expect(binding.tap == "1 !")
        #expect(binding.hold == "L⇧")
    }

    @Test func modifierChordsUseMacOSSymbolsInOrder() throws {
        let modifiers = OryxModifiers(
            leftCtrl: true,
            rightCtrl: false,
            leftAlt: true,
            rightAlt: false,
            leftShift: true,
            rightShift: false,
            leftGui: true,
            rightGui: false
        )
        let keymap = try build([layer(overrides: [0: key(tap: action("KC_S", modifiers: modifiers))])])
        #expect(keymap.layers[0].bindings[0].tap == "⌃⌥⇧⌘S")
    }

    @Test func layerLinksRenderTheTargetLayerTitle() throws {
        let base = layer(overrides: [1: key(tap: action("TO", layer: 1))])
        let media = layer(position: 1, title: "media")
        let keymap = try build([base, media])
        #expect(keymap.layers[0].bindings[1].tap == "TO media")
    }

    @Test func doubleTapAndTapHoldBecomeTheExtraLegend() throws {
        let keymap = try build([
            layer(overrides: [
                2: key(doubleTap: action("KC_A"), tapHold: action("TO", layer: 1)),
            ]),
            layer(position: 1, title: "media"),
        ])
        let binding = keymap.layers[0].bindings[2]
        #expect(binding.kind == .mapped)
        #expect(binding.tap.isEmpty)
        #expect(binding.extra == "A / TO media")
    }

    @Test func disabledAndTransparentKeysAreClassified() throws {
        let keymap = try build([
            layer(overrides: [
                3: key(tap: action("KC_NO")),
                4: key(),
                5: key(tap: action("KC_TRANSPARENT")),
                6: key(tap: action("KC_TRANSPARENT"), hold: action("KC_A")),
            ])
        ])
        let bindings = keymap.layers[0].bindings
        #expect(bindings[3].kind == .disabled)
        #expect(bindings[4].kind == .transparent)
        #expect(bindings[5].kind == .transparent)
        #expect(bindings[6].kind == .mapped)
        #expect(bindings[6].hold == "A")
    }

    @Test func glowColourFallsBackToTheLayerColour() throws {
        let keymap = try build([
            layer(color: "#112233", overrides: [
                7: key(tap: action("KC_A")),
                8: key(tap: action("KC_A"), glowColor: "#445566"),
                9: key(),
            ])
        ])
        #expect(keymap.layers[0].bindings[7].color == "#112233")
        #expect(keymap.layers[0].bindings[8].color == "#445566")
        #expect(keymap.layers[0].bindings[9].kind == .transparent)
        #expect(keymap.layers[0].bindings[9].color == "#112233")
    }

    @Test func unknownCodesKeepTheirRawName() throws {
        let keymap = try build([layer(overrides: [0: key(tap: action("KC_MYSTERY"))])])
        #expect(keymap.layers[0].bindings[0].tap == "KC_MYSTERY")
    }

    @Test func metadataFallsBackToTheMacOSVariant() throws {
        let macOnly = OryxMetadataKey(
            code: "KC_F14",
            label: nil,
            os: ["osx": OryxMetadataVariant(label: "F14")]
        )
        let keymap = try build(
            [layer(overrides: [0: key(tap: action("KC_F14"))])],
            metadata: metadata([macOnly])
        )
        #expect(keymap.layers[0].bindings[0].tap == "F14")
    }

    @Test func keymapRecordsTheLayoutIdentity() throws {
        let keymap = try build([layer()])
        #expect(keymap.layoutHash == "GMrOw")
        #expect(keymap.revision == "nlzgA0")
        #expect(keymap.title == "test layout")
    }

    @Test func rejectsLayersThatAreNotFourKeyboardsWide() throws {
        let short = OryxLayer(position: 0, title: "base", color: nil, keys: [OryxKey()])
        #expect(throws: OryxImportError.unsupportedKeyCount(1)) {
            try build([short])
        }
    }
}

// MARK: - Decoding

@Suite("Oryx decoding")
struct OryxDecodingTests {

    @Test func decodesTheGraphQLEnvelopeAndKeyShape() throws {
        let json = """
            {"data":{"layout":{"title":"learning dvorak","revision":{"hashId":"nlzgA0","layers":[
              {"position":0,"title":"base","color":null,"keys":[
                {"tap":{"code":"KC_S","layer":null,"modifiers":{"leftCtrl":true,"leftGui":true}},
                 "hold":null,"doubleTap":null,"tapHold":null,
                 "glowColor":"#FFB900","customLabel":"S"}
              ]}
            ]}}}}
            """
        let layout = try OryxImporter.decodeLayout(from: Data(json.utf8))
        #expect(layout.title == "learning dvorak")
        #expect(layout.revision?.hashId == "nlzgA0")
        let key = try #require(layout.revision?.layers?.first?.keys?.first)
        #expect(key.tap?.code == "KC_S")
        #expect(key.tap?.modifiers?.leftCtrl == true)
        #expect(key.tap?.modifiers?.leftGui == true)
        #expect(key.customLabel == "S")
        #expect(key.glowColor == "#FFB900")
    }

    @Test func surfacesGraphQLErrors() throws {
        let json = #"{"errors":[{"message":"layout not found"}]}"#
        #expect(throws: OryxImportError.graphQLErrors(["layout not found"])) {
            try OryxImporter.decodeLayout(from: Data(json.utf8))
        }
    }

    @Test func reportsAMissingLayout() throws {
        let json = #"{"data":{"layout":null}}"#
        #expect(throws: OryxImportError.missingLayout) {
            try OryxImporter.decodeLayout(from: Data(json.utf8))
        }
    }

    @Test func decodesStartupMetadata() throws {
        let json = """
            {"keys":[{"code":"KC_ESCAPE","label":"Esc"},
                     {"code":"KC_LGUI","os":{"osx":{"label":"Left Command"}}}]}
            """
        let metadata = try OryxImporter.decodeMetadata(from: Data(json.utf8))
        #expect(metadata.keys?.count == 2)
        #expect(metadata.keys?[1].os?["osx"]?.label == "Left Command")
    }
}

// MARK: - Persistence

@Suite("Keymap identity")
struct KeymapIdentityTests {
    @Test func layoutHashSurvivesACodableRoundTrip() throws {
        let original = Keymap(
            title: "test",
            revision: "nlzgA0",
            layoutHash: "GMrOw",
            keys: try Keymap.bundled().keys,
            layers: [Layer(index: 0, title: "base", bindings: Array(repeating: KeyBinding(kind: .transparent), count: 72))]
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(Keymap.self, from: data)
        #expect(decoded.layoutHash == "GMrOw")
        #expect(decoded.revision == "nlzgA0")
    }

    @Test func identityMatchingIncludesTheLayoutHashWhenKnown() {
        let identity = KeyboardIdentity(usbSerialNumber: "GMrOw/nlzgA0")
        #expect(identity?.matches(layoutHash: "GMrOw", revision: "nlzgA0") == true)
        #expect(identity?.matches(layoutHash: nil, revision: "nlzgA0") == true)
        #expect(identity?.matches(layoutHash: "OTHER", revision: "nlzgA0") == false)
        #expect(identity?.matches(layoutHash: "GMrOw", revision: "rba3al") == false)
    }
}

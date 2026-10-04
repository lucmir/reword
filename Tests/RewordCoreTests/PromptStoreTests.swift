import XCTest
@testable import RewordCore

final class PromptStoreTests: XCTestCase {
    private var tempURL: URL!

    override func setUp() {
        super.setUp()
        tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("presets.json")
    }

    func testSeedsDefaultPresetsOnFirstLoad() {
        let store = PromptStore(fileURL: tempURL)
        XCTAssertEqual(store.presets.count, 5)
        XCTAssertEqual(store.presets.filter(\.isDefault).count, 1)
        XCTAssertEqual(store.defaultPreset.name, "Improve writing")
    }

    func testPersistsAcrossInstances() {
        let store = PromptStore(fileURL: tempURL)
        let preset = Preset(id: UUID(), name: "Pirate", prompt: "Rewrite as a pirate.", isDefault: false)
        store.add(preset)

        let reloaded = PromptStore(fileURL: tempURL)
        XCTAssertTrue(reloaded.presets.contains(preset))
    }

    func testSetDefaultIsExclusive() {
        let store = PromptStore(fileURL: tempURL)
        let target = store.presets[2]
        store.setDefault(id: target.id)
        XCTAssertEqual(store.presets.filter(\.isDefault).map(\.id), [target.id])
        XCTAssertEqual(store.defaultPreset.id, target.id)
    }

    func testDeleteReassignsDefaultWhenDefaultDeleted() {
        let store = PromptStore(fileURL: tempURL)
        let original = store.defaultPreset
        store.delete(id: original.id)
        XCTAssertFalse(store.presets.contains { $0.id == original.id })
        XCTAssertEqual(store.presets.filter(\.isDefault).count, 1)
    }

    func testUpdateEditsInPlace() {
        let store = PromptStore(fileURL: tempURL)
        var preset = store.presets[0]
        preset.prompt = "New prompt text."
        store.update(preset)
        XCTAssertEqual(PromptStore(fileURL: tempURL).presets[0].prompt, "New prompt text.")
    }

    func testCannotDeleteLastPreset() {
        let store = PromptStore(fileURL: tempURL)
        for preset in store.presets.dropFirst() {
            store.delete(id: preset.id)
        }
        XCTAssertEqual(store.presets.count, 1)
        let last = store.presets[0]
        store.delete(id: last.id)
        XCTAssertEqual(store.presets, [last])
        XCTAssertEqual(store.defaultPreset.id, last.id)
    }

    func testSetDefaultWithUnknownIDIsNoOp() {
        let store = PromptStore(fileURL: tempURL)
        let before = store.presets
        store.setDefault(id: UUID())
        XCTAssertEqual(store.presets, before)
        XCTAssertEqual(store.presets.filter(\.isDefault).count, 1)
    }

    func testUpdatePreservesStoredDefaultFlag() {
        let store = PromptStore(fileURL: tempURL)
        let target = store.presets[1]
        store.setDefault(id: target.id)

        var stale = target           // simulates the editor's stale copy
        stale.prompt = "edited"      // isDefault is still false in the copy
        store.update(stale)

        XCTAssertEqual(store.defaultPreset.id, target.id)
        XCTAssertEqual(store.presets.filter(\.isDefault).count, 1)
        XCTAssertEqual(store.presets[1].prompt, "edited")
    }

    func testUpgradesUneditedLegacySeedPromptsOnLoad() throws {
        let legacyImprove = PromptStore.legacySeedPrompts.first { $0.value == "Improve writing" }!.key
        let legacyShorten = PromptStore.legacySeedPrompts.first { $0.value == "Shorten" }!.key
        let unedited = Preset(name: "Improve writing", prompt: legacyImprove, isDefault: true)
        let renamed = Preset(name: "Make it short", prompt: legacyShorten)
        let edited = Preset(name: "Make formal", prompt: "My own formal prompt.")
        let custom = Preset(name: "Pirate", prompt: "Rewrite as a pirate.")
        try FileManager.default.createDirectory(at: tempURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try JSONEncoder().encode([unedited, renamed, edited, custom]).write(to: tempURL)

        let store = PromptStore(fileURL: tempURL)
        let seedPrompt = { name in PromptStore.seedPresets.first { $0.name == name }!.prompt }
        XCTAssertEqual(store.presets.map(\.id), [unedited.id, renamed.id, edited.id, custom.id])
        XCTAssertEqual(store.presets[0].prompt, seedPrompt("Improve writing"))
        XCTAssertTrue(store.presets[0].isDefault)
        XCTAssertEqual(store.presets[1].name, "Make it short")
        XCTAssertEqual(store.presets[1].prompt, seedPrompt("Shorten"))
        XCTAssertEqual(store.presets[2], edited)
        XCTAssertEqual(store.presets[3], custom)

        // The upgrade is persisted.
        XCTAssertEqual(PromptStore(fileURL: tempURL).presets, store.presets)
    }

    func testEveryLegacySeedPromptMapsToACurrentSeed() {
        let seedNames = Set(PromptStore.seedPresets.map(\.name))
        for name in PromptStore.legacySeedPrompts.values {
            XCTAssertTrue(seedNames.contains(name), "\(name) is not a current seed preset")
        }
    }
}

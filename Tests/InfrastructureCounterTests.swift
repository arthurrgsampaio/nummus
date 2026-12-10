import Foundation
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func counterSurvivesReopeningLocalStore() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let storeURL = directory.appendingPathComponent("counter.store")

    do {
        let container = try InfrastructureCounter.makeContainer(storeURL: storeURL)
        let context = ModelContext(container)
        let initialValue = try InfrastructureCounter.read(in: context)
        let firstIncrement = try InfrastructureCounter.increment(in: context)
        let secondIncrement = try InfrastructureCounter.increment(in: context)
        #expect(initialValue == 0)
        #expect(firstIncrement == 1)
        #expect(secondIncrement == 2)
    }

    let reopenedContainer = try InfrastructureCounter.makeContainer(storeURL: storeURL)
    let reopenedValue = try InfrastructureCounter.read(in: ModelContext(reopenedContainer))
    #expect(reopenedValue == 2)
}

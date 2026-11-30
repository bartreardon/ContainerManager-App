//
//  RunningWorkload.swift
//  ContainerManager
//

import ContainerAPIClient
import ContainerResource
import Foundation
import MachineAPIClient

/// What was running when ContainerManager stopped the services, so it can be started
/// again once they're back. See `AppDefaults.resumeAfterServicesStart`.
struct RunningWorkload: Equatable {
    /// Running containers that aren't a stack's service, a machine or a cluster node.
    var containers: [String] = []
    /// Stacks with at least one service running. They're started as a stack, not service
    /// by service, so dependencies come up first and addresses get reconciled.
    var stacks: [String] = []
    var machines: [String] = []

    var isEmpty: Bool { containers.isEmpty && stacks.isEmpty && machines.isEmpty }

    /// Splits running containers into stacks and standalone containers.
    nonisolated static func sorting(
        running: [(id: String, stack: String?)], machines: [String]
    ) -> RunningWorkload {
        RunningWorkload(
            containers: running.filter { $0.stack == nil }.map(\.id).sorted(),
            stacks: Set(running.compactMap(\.stack)).sorted(),
            machines: machines.sorted())
    }

    /// Asks the services what's running now. Anything it can't find out is left out:
    /// this runs just before a stop, which shouldn't wait on or fail because of it.
    static func capture() async -> RunningWorkload {
        var filters = ContainerListFilters.userContainers
        filters.status = .running
        let containers = (try? await ContainerClient().list(filters: filters)) ?? []
        let machines = (try? await MachineClient().list()) ?? []
        return sorting(
            running: containers.map { ($0.id, $0.configuration.labels[StackLabels.stack]) },
            machines: machines.filter { $0.status == .running }.map(\.id))
    }
}

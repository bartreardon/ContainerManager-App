//
//  RunningWorkloadTests.swift
//  ContainerManagerTests
//

import Testing

@testable import ContainerManager

struct RunningWorkloadTests {
    @Test("Stack services are resumed as their stack, once each; the rest as containers")
    func sorting() {
        let workload = RunningWorkload.sorting(
            running: [
                (id: "web", stack: nil),
                (id: "shop-db", stack: "shop"),
                (id: "shop-api", stack: "shop"),
                (id: "api", stack: nil),
                (id: "blog-db", stack: "blog"),
            ],
            machines: ["ubuntu", "alpine"])
        #expect(workload.containers == ["api", "web"])
        #expect(workload.stacks == ["blog", "shop"])
        #expect(workload.machines == ["alpine", "ubuntu"])
        #expect(!workload.isEmpty)
    }

    @Test("Nothing running is nothing to resume")
    func empty() {
        #expect(RunningWorkload.sorting(running: [], machines: []).isEmpty)
    }
}

//===----------------------------------------------------------------------===//
// Copyright © 2026 Apple Inc. and the container project authors.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//   https://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//===----------------------------------------------------------------------===//

import ContainerResource
import ContainerizationExtras
import Logging
import Testing

@testable import ContainerNetworkServer
@testable import ContainerXPC

struct DefaultNetworkServiceTests {
    private struct StubNetwork: Network {
        let id = "stub"
        let variant: String? = nil

        var status: NetworkStatus? {
            get async {
                NetworkStatus(
                    ipv4Subnet: try! CIDRv4("192.168.64.0/24"),
                    ipv4Gateway: try! IPv4Address("192.168.64.1"),
                    ipv6Subnet: nil
                )
            }
        }

        func withAdditionalData(_ handler: (XPCMessage?) throws -> Void) throws {
            try handler(nil)
        }

        func start() async throws {}
    }

    private func makeService() async throws -> DefaultNetworkService {
        try await DefaultNetworkService(network: StubNetwork(), log: Logger(label: "test"))
    }

    @Test func testDisconnectKeepsHostnameHeldByAnotherSession() async throws {
        let service = try await makeService()
        let first = XPCServerSession()
        let second = XPCServerSession()
        _ = try await service.allocate(hostname: "db.test", macAddress: nil, aliases: [], session: first)
        _ = try await service.allocate(hostname: "db.test", macAddress: nil, aliases: [], session: second)

        await second.fireDisconnect()

        let match = try await service.lookup(name: "db.test")
        #expect(match?.attachment.hostname == "db.test")
    }

    @Test func testHostnameIsReleasedWhenLastSessionDisconnects() async throws {
        let service = try await makeService()
        let first = XPCServerSession()
        let second = XPCServerSession()
        _ = try await service.allocate(hostname: "db.test", macAddress: nil, aliases: [], session: first)
        _ = try await service.allocate(hostname: "db.test", macAddress: nil, aliases: [], session: second)

        await second.fireDisconnect()
        await first.fireDisconnect()

        #expect(try await service.lookup(name: "db.test") == nil)
    }

    @Test func testDisconnectReleasesOnlyThatSessionsHostnames() async throws {
        let service = try await makeService()
        let first = XPCServerSession()
        let second = XPCServerSession()
        _ = try await service.allocate(hostname: "web.test", macAddress: nil, aliases: [], session: first)
        _ = try await service.allocate(hostname: "db.test", macAddress: nil, aliases: [], session: second)

        await second.fireDisconnect()

        #expect(try await service.lookup(name: "db.test") == nil)
        #expect(try await service.lookup(name: "web.test") != nil)
    }
}

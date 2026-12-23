import Foundation

@main
struct NetworkProfileTests {
    static func main() throws {
        let old = try JSONDecoder().decode(LaunchProfile.self, from: Data(#"{"folders":[]}"#.utf8))
        precondition(old.network == NetworkProfile())
        precondition(!old.suspendable)
        let nat = try old.arguments(name: "test", graphics: false, availableInterfaceIDs: [])
        precondition(nat == ["run", "--no-graphics", "test"])
        let bridge = LaunchProfile(network: NetworkProfile(mode: .bridged, interfaceID: "en0"))
        let args = try bridge.arguments(name: "test", graphics: false, availableInterfaceIDs: ["en0"])
        precondition(args == ["run", "--no-graphics", "--net-bridged=en0", "test"])
        let gui = try bridge.arguments(name: "test", graphics: true, availableInterfaceIDs: ["en0"])
        precondition(gui == ["run", "--net-bridged=en0", "test"])
        func rejects(_ value: LaunchProfile, interfaces: Set<String> = ["en0"]) {
            do {
                _ = try value.arguments(name: "test", graphics: false, availableInterfaceIDs: interfaces)
                fatalError("Unsafe or unavailable profile accepted")
            } catch {}
        }
        rejects(bridge, interfaces: [])
        for id: String? in [nil, "", "list", "-flag", "en0; echo hi", "en0=foo", "en0\n"] {
            rejects(LaunchProfile(network: NetworkProfile(mode: .bridged, interfaceID: id)), interfaces: id.map { [$0] } ?? [])
        }
        let sleep = LaunchProfile(suspendable: true)
        let suspendArgs = try sleep.arguments(name: "test", graphics: false, availableInterfaceIDs: [])
        precondition(suspendArgs == ["run", "--no-graphics", "--suspendable", "test"])
        rejects(LaunchProfile(network: bridge.network, suspendable: true))
        rejects(LaunchProfile(folders: [FolderShare(name: "share", path: "/tmp")], suspendable: true))
        for profile in [old, bridge, sleep] {
            let roundtrip = try JSONDecoder().decode(LaunchProfile.self, from: JSONEncoder().encode(profile))
            precondition(roundtrip == profile)
        }
        print("PASS: NAT legacy default, bridge selection, no implicit fallback, injection/missing-interface rejection, suspend guards, Codable round-trip")
    }
}

import Foundation
@main struct ProcessRunnerTests {
    static func main() throws {
        let output = try ProcessRunner.run(executable: URL(fileURLWithPath:"/usr/bin/printf"), arguments:["hello"], captureOutput:true, timeout:3)
        precondition(String(decoding:output,as:UTF8.self) == "hello")
        let start = Date()
        do {
            _ = try ProcessRunner.run(executable: URL(fileURLWithPath:"/bin/sleep"), arguments:["20"], captureOutput:true, timeout:0.2)
            fatalError("Timeout was not enforced")
        } catch {
            precondition(Date().timeIntervalSince(start) < 6)
        }
        do {
            _ = try ProcessRunner.run(executable: URL(fileURLWithPath:"/usr/bin/python3"), arguments:["-c","import sys; sys.stderr.write('X'*200000+'KNOWN_TAIL'); sys.exit(1)"], captureOutput:false, timeout:3)
            fatalError("Expected error")
        } catch {
            precondition(error.localizedDescription.contains("KNOWN_TAIL"))
            precondition(error.localizedDescription.count <= 500)
        }
        let discarded = try ProcessRunner.run(executable: URL(fileURLWithPath:"/usr/bin/printf"), arguments:["discard"], captureOutput:false, timeout:nil, persistentChild:true)
        precondition(discarded.isEmpty)
        print("PASS: stdout, helper timeout, bounded stderr tail, persistent child output")

    }
}

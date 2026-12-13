import ArgumentParser
import MyLibrary
import RegexBuilder

// Because we build on macos/linux this needs to be conditionally imported to test an edge case
#if canImport(os)
    import os
#endif

@main
struct MyExecutable: AsyncParsableCommand {
    struct Plugin {}
    mutating func run() async throws {
        let output = "Hello, \(World().name)!"
        print(output)

        #if canImport(os)
            os_log("This is a debug message.", log: OSLog.default, type: .debug)
        #endif
    }
}

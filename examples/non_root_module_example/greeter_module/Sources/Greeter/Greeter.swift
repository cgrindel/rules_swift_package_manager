import Logging

public struct Greeter {
    private let logger = Logger(label: "greeter_module")

    public init() {}

    public func greet(_ name: String) {
        logger.info("hello, \(name), from greeter_module")
    }
}

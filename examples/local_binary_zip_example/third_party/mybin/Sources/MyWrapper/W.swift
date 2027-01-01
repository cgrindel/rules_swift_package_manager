// Minimal Swift source target that wraps the binary framework.
import MyBin

public struct MyWrapper {
    public init() {}

    public func answer() -> Int {
        Int(MyBinAnswer())
    }
}

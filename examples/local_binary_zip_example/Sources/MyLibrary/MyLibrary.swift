import MyBin
import MyWrapper

/// Returns the answer through the MyWrapper source target.
public func wrappedAnswer() -> Int {
    MyWrapper().answer()
}

/// Returns the answer by calling the MyBin framework directly.
public func directAnswer() -> Int {
    Int(MyBinAnswer())
}

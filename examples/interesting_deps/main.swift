import CocoaLumberjack
import CocoaLumberjackSwiftLogBackend
import EnvGated
import FooSwift
import GEOSwift
import libwebp
import Logging
import OpenCombine
import Subprocess

// Configure DDLog to be the backend for the swift-log.
DDLog.add(DDTTYLogger.sharedInstance!)
LoggingSystem.bootstrapWithCocoaLumberjack()

let logger = Logger(label: "com.example.main")
logger.info("Hello World!")

let webpVersion = WebPGetDecoderVersion()
logger.info("WebP version: \(webpVersion)")
logger.info("\(envGatedMessage())")

fooSwift()

let result = try await run(.name("ls"), output: .string(limit: 4096))

print(result.processIdentifier)
print(result.terminationStatus)
print(result.standardOutput)

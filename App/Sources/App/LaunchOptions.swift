import Foundation

/// Switches for simulator tests and screenshots. A build for a device ignores them.
struct LaunchOptions {
    /// Use an empty library in a temporary folder.
    var freshLibrary = false
    /// Start with a take sung by the synthetic voice, and one left by 0.3.0.
    var demo = false
    /// Record the synthetic voice instead of the microphone.
    var demoMicrophone = false
    var refuseMicrophone = false

    static let current: LaunchOptions = {
        var options = LaunchOptions()
        #if DEBUG || targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        options.demo = arguments.contains("-demo")
        options.freshLibrary = options.demo || arguments.contains("-fresh")
        options.demoMicrophone = arguments.contains("-demo-microphone")
        options.refuseMicrophone = arguments.contains("-refuse-microphone")
        #endif
        return options
    }()
}

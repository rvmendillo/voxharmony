import Foundation

/// Switches for simulator tests and screenshots. A build for a device ignores them.
struct LaunchOptions {
    /// Use an empty library in a temporary folder.
    var freshLibrary = false
    /// Use the temporary library of the last run again, as after a restart.
    var keepLibrary = false
    /// Start with a take sung by the synthetic voice, and one left by 0.3.0.
    var demo = false
    /// Add takes that are hard to listen to: three voices at once, and only noise.
    var hardTakes = false
    /// Record the synthetic voice instead of the microphone.
    var demoMicrophone = false
    var refuseMicrophone = false
    var refuseCamera = false
    /// The folder of the app in the Files app, with a sound in it to import, and a file without one. Nil lets the system choose where the file window opens.
    var importFolder: URL?
    /// The synthetic microphone stops by itself after two seconds, as when a call comes in.
    var microphoneBreaks = false

    static let current: LaunchOptions = {
        var options = LaunchOptions()
        #if DEBUG || targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        options.hardTakes = arguments.contains("-hard-takes")
        options.demo = options.hardTakes || arguments.contains("-demo")
        options.freshLibrary = options.demo || arguments.contains("-fresh")
        options.keepLibrary = arguments.contains("-keep")
        options.demoMicrophone = arguments.contains("-demo-microphone")
        options.microphoneBreaks = arguments.contains("-microphone-breaks")
        if arguments.contains("-file-to-import") { options.importFolder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first }
        options.refuseCamera = arguments.contains("-refuse-camera")
        options.refuseMicrophone = arguments.contains("-refuse-microphone")
        #endif
        return options
    }()
}

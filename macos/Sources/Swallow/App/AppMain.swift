import AppKit

@main
enum SwallowMain {
    @MainActor
    static func main() {
        let arguments = CommandLine.arguments
        if arguments.contains("--selftest") {
            SelfTest.run(mode: .render)
            exit(0)
        }
        if arguments.contains("--uitest") {
            SelfTest.run(mode: .overlay)
            exit(0)
        }
        if arguments.contains("--ocrtest") {
            SelfTest.runOCRTest()
            exit(0)
        }
        if arguments.contains("--diagnose") {
            SelfTest.runDiagnostics()
            exit(0)
        }
        if arguments.contains("--capture-test") {
            SelfTest.runCaptureTest()
            exit(0)
        }
        if arguments.contains("--scrolltest") {
            SelfTest.runScrollTest()
            exit(0)
        }
        if arguments.contains("--recordingtest") {
            SelfTest.runRecordingUITest()
            exit(0)
        }
        if arguments.contains("--hudpaneltest") {
            SelfTest.runHUDLayoutTest()
            exit(0)
        }
        if arguments.contains("--recordtest") {
            SelfTest.runRecordingTest()
            exit(0)
        }
        if arguments.contains("--audiotest") {
            SelfTest.runAudioTest()
            exit(0)
        }
        if arguments.contains("--mergetest") {
            SelfTest.runMergeTest()
            exit(0)
        }
        if arguments.contains("--recoverytest") {
            SelfTest.runRecoveryTest()
            exit(0)
        }
        if arguments.contains("--unexpectedrecordtest") {
            SelfTest.runUnexpectedRecordingTest()
            exit(0)
        }
        if arguments.contains("--alerttest") {
            SelfTest.runAlertTest()
            exit(0)
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: GuideSettings
    @EnvironmentObject private var ar: ARGuideController
    @EnvironmentObject private var model: GuideModel
    @EnvironmentObject private var screenRecorder: ScreenRecorder
    @Environment(\.dismiss) private var dismiss
    @State private var showHow = false
    @State private var showLastRecording = false
    @State private var showAdvanced = false
    @State private var showDeveloper = false
    @State private var copied = false

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(short) Beta (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(String(localized: "Interface language", bundle: .ui), selection: $settings.interfaceLanguage) {
                        ForEach(InterfaceLanguage.allCases) { Text($0.title).tag($0) }
                    }
                    Toggle(isOn: $settings.speakAloud) { SettingLabel(title: String(localized: "Speak instructions aloud", bundle: .ui), detail: String(localized: "Kokobubu reads each step aloud. While VoiceOver is on, VoiceOver reads the steps instead.", bundle: .ui)) }
                    Toggle(isOn: $settings.soundEffects) { SettingLabel(title: String(localized: "Sound effects", bundle: .ui), detail: String(localized: "Short sounds when the microphone opens, when a step is checked and when a task ends.", bundle: .ui)) }
                    Toggle(isOn: $settings.showMascot) { SettingLabel(title: String(localized: "Mascot", bundle: .ui), detail: String(localized: "Kokobubu's character on the card shows what the app is doing.", bundle: .ui)) }
                    Toggle(isOn: $settings.handAnimation) { SettingLabel(title: String(localized: "Hand animation", bundle: .ui), detail: String(localized: "A drawn hand on the camera image shows the movement to make.", bundle: .ui)) }
                    Toggle(isOn: $settings.dialLine) { SettingLabel(title: String(localized: "Dial line", bundle: .ui), detail: String(localized: "A moving line on the camera image, from a dial to the position to turn it to.", bundle: .ui)) }
                    Toggle(isOn: $settings.photoNotice) { SettingLabel(title: String(localized: "Photo notice", bundle: .ui), detail: String(localized: "A small icon on the screen for one second before each photo.", bundle: .ui)) }
                    if ar.hasDepthMesh {
                        Toggle(isOn: $settings.depthScan) { SettingLabel(title: String(localized: "Depth scan", bundle: .ui), detail: String(localized: "Shows the LiDAR depth scan for a moment after each photo.", bundle: .ui)) }
                    }
                    Toggle(isOn: $settings.consentEveryLaunch) { SettingLabel(title: String(localized: "Consent at every launch", bundle: .ui), detail: String(localized: "Shows the terms before you start, each time the app opens.", bundle: .ui)) }
                    Picker(selection: $settings.torch) {
                        ForEach(TorchChoice.allCases) { Text($0.title).tag($0) }
                    } label: {
                        SettingLabel(title: String(localized: "Torch", bundle: .ui), detail: String(localized: "Automatic turns the light on in the dark and off when the task ends.", bundle: .ui))
                    }
                    LabeledContent(String(localized: "Voice", bundle: .ui), value: Speaker.voiceDescription(for: model.language.voice))
                } footer: {
                    Text("For a more natural voice, download a Premium or Enhanced one in the iPhone's Settings › Accessibility › Read & Speak (or Spoken Content) › Voices; Kokobubu uses the best one it finds.")
                }
                Section {
                    Toggle(String(localized: "Sound guidance", bundle: .ui), isOn: $settings.soundGuidance)
                } footer: {
                    Text("Beeps lead the camera to the control: from the left or right ear, higher when it is above, faster as it gets closer to the middle. At the middle the phone taps once and Kokobubu says how far ahead it is. Use headphones to hear left and right. Always on while VoiceOver is running.")
                }
                Section {
                    DisclosureGroup(String(localized: "Advanced", bundle: .ui), isExpanded: $showAdvanced) {
                        Picker(selection: $settings.languageName) {
                            Text("Automatic").tag(GuideSettings.automaticLanguage)
                            ForEach(UserLanguage.all) { Text($0.pickerTitle).tag($0.serverName) }
                        } label: {
                            SettingLabel(title: String(localized: "I speak", bundle: .ui), detail: String(localized: "The language Kokobubu speaks. Automatic answers in the language you last spoke.", bundle: .ui))
                        }
                        Toggle(isOn: $settings.liveTranscription) { SettingLabel(title: String(localized: "Live transcription", bundle: .ui), detail: String(localized: "Your words appear while you speak, and the microphone closes when you finish.", bundle: .ui)) }
                        Picker(String(localized: "Screen orientation", bundle: .ui), selection: $settings.orientation) {
                            ForEach(OrientationChoice.allCases) { Text($0.title).tag($0) }
                        }
                        Picker(String(localized: "Camera", bundle: .ui), selection: $settings.highDetail) {
                            Text(ARGuideController.cameraName(lens: settings.lens, highDetail: false)).tag(false)
                            Text(String(localized: "\(ARGuideController.cameraName(lens: settings.lens, highDetail: true)) (small labels)", bundle: .ui)).tag(true)
                        }
                        if ARGuideController.hasUltraWide {
                            Picker(String(localized: "Field of view", bundle: .ui), selection: $settings.lens) {
                                ForEach(LensChoice.allCases) { Text($0.title).tag($0) }
                            }
                        }
                        Text(cameraNote).font(.caption).foregroundStyle(.secondary)
                        Toggle(isOn: $settings.verifyEach) { SettingLabel(title: String(localized: "Verify each step", bundle: .ui), detail: String(localized: "After each step, Kokobubu takes a close photo and checks it. When off, you confirm each step yourself.", bundle: .ui)) }
                        Toggle(isOn: $settings.autoContinue) { SettingLabel(title: String(localized: "Continue 5 s after a check", bundle: .ui), detail: String(localized: "When a step passes its check, the next step starts by itself.", bundle: .ui)) }
                            .disabled(!settings.verifyEach)
                        Toggle(isOn: $settings.haptics) { SettingLabel(title: String(localized: "Haptics", bundle: .ui), detail: String(localized: "Short vibrations when a step is right, when something goes wrong and when the camera is on the control.", bundle: .ui)) }
                        Toggle(isOn: $settings.screenRecording) { SettingLabel(title: String(localized: "Record tasks on screen", bundle: .ui), detail: String(localized: "Saves each task as a video without sound on this iPhone. Share the last one below.", bundle: .ui)) }
                        #if DEBUG
                        Toggle(String(localized: "Record a demo video with your voice from the next launch", bundle: .ui), isOn: $settings.demoVideo)
                        #endif
                        Button { showLastRecording = true } label: {
                            LabeledContent(String(localized: "Share the last recording", bundle: .ui), value: lastRecordingText)
                        }
                        .foregroundStyle(.primary)
                        .disabled(screenRecorder.last == nil)
                        TextField(String(localized: "Internet address", bundle: .ui), text: $settings.publicURL)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        SecureField(String(localized: "Invite code", bundle: .ui), text: $settings.inviteCode)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                        LabeledContent(String(localized: "Status", bundle: .ui), value: connectionText)
                        Button(String(localized: "How Kokobubu works", bundle: .ui)) { showHow = true }
                        Link(String(localized: "Privacy", bundle: .ui), destination: ConsentView.legalURL)
                    }
                }
                #if DEBUG
                Section {
                    DisclosureGroup(String(localized: "Developer", bundle: .ui), isExpanded: $showDeveloper) {
                        Picker(String(localized: "Model", bundle: .ui), selection: $settings.sparkProvider) {
                            ForEach(SparkProvider.allCases) { Text($0.title).tag($0) }
                        }
                        Picker(String(localized: "Thinking", bundle: .ui), selection: $settings.sparkEffort) {
                            ForEach(SparkEffort.allCases) { Text($0.title).tag($0) }
                        }
                        LabeledContent(String(localized: "Reasoning", bundle: .ui), value: reasoningModel)
                        LabeledContent(String(localized: "Finding controls", bundle: .ui), value: "sam-3.1")
                        LabeledContent(String(localized: "Voice to text", bundle: .ui), value: "muse-voice-transcribe-1.0")
                        LabeledContent(String(localized: "Last task", bundle: .ui),
                                       value: model.timings.isEmpty ? String(localized: "none yet", bundle: .ui) : model.timings.summary)
                        Toggle(String(localized: "Show timings on the camera screen", bundle: .ui), isOn: $settings.showTimings)
                        Toggle(String(localized: "Recording mode (for testing)", bundle: .ui), isOn: $settings.record)
                        LabeledContent(String(localized: "Connection", bundle: .ui), value: connectionText)
                        LabeledContent(String(localized: "In use", bundle: .ui), value: ar.activeCamera)
                        LabeledContent(String(localized: "Depth sensor", bundle: .ui), value: depthText)
                        LabeledContent(String(localized: "AR tracking", bundle: .ui), value: ar.trackingIssue ?? String(localized: "Normal", bundle: .ui))
                        LabeledContent(String(localized: "Version", bundle: .ui), value: version)
                        LabeledContent(String(localized: "Build", bundle: .ui), value: BuildStamp.text)
                        Button(copied ? String(localized: "Copied", bundle: .ui) : String(localized: "Copy debug report", bundle: .ui)) {
                            UIPasteboard.general.string = debugReport
                            copied = true
                        }
                        if settings.sparkProvider == .baseten { Text("Built with Muse Spark Open") }
                    }
                } footer: {
                    if showDeveloper {
                        Text("Timings are measured on the phone, network included. Only Muse Spark moves; SAM and voice recognition stay on Meta. The report has no frames, words or keys.")
                    }
                }
                #endif
                Section {
                } footer: {
                    Text("Independent experimental prototype. Guidance is AI-generated and can be wrong.")
                }
            }
            .navigationTitle(Text("Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Close", bundle: .ui)) { dismiss() }
                }
            }
            .preferredColorScheme(.light)
            .fullScreenCover(isPresented: $showHow) {
                HowView(buttonTitle: String(localized: "Close", bundle: .ui)) { showHow = false }
            }
            .sheet(isPresented: $showLastRecording) {
                if let last = screenRecorder.last { RecordingPreview(video: last) }
            }
        }
        .presentationBackground(Color.sheetGround)
    }

    private var depthText: String {
        ar.hasLiDAR ? String(localized: "LiDAR", bundle: .ui) : String(localized: "None (less precise)", bundle: .ui)
    }

    private var reasoningModel: String {
        (settings.sparkProvider == .baseten ? "muse-spark-open-1026" : "muse-spark-1.3") + " · " + settings.sparkEffort.rawValue
    }

    private var cameraNote: String {
        let list = ARGuideController.trackingCameras.joined(separator: ", ")
        return ARGuideController.hasUltraWide
            ? String(localized: "Cameras the AR guide can use on this iPhone: \(list).", bundle: .ui)
            : String(localized: "On this iPhone the AR guide can use only the wide lens: the ultra wide isn't offered for tracking.", bundle: .ui)
    }

    /// For pasting into a bug report; no frames, words or keys.
    private var debugReport: String {
        ["Kokobubu debug report", "version: \(version)", "build: \(BuildStamp.text)", "phase: \(model.phase)", "step: \(model.stepIndex + 1)",
         "reasoning: \(reasoningModel)", "provider: \(settings.sparkProvider.rawValue)", "controls: sam-3.1",
         "voice: muse-voice-transcribe-1.0, live: \(settings.liveTranscription)", "connection: \(model.connection)",
         "camera: \(ar.activeCamera), depth: \(ar.hasLiDAR)", "cameras: \(ARGuideController.trackingCameras.joined(separator: ", "))", "tracking: \(ar.trackingIssue ?? "normal")",
         "torch: \(settings.torch.rawValue), lit: \(ar.torchOn)", "timings: \(model.timings.summary)"].joined(separator: "\n")
    }

    private var lastRecordingText: String {
        guard let last = screenRecorder.last else { return String(localized: "none yet", bundle: .ui) }
        guard let seconds = last.seconds else { return "" }
        let whole = Int(seconds.rounded())
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    private var connectionText: String {
        switch model.connection {
        case .connected(.internet): String(localized: "Connected over the internet", bundle: .ui)
        case .connected(.tailscale): String(localized: "Connected over the internet", bundle: .ui)
        case .rejected: String(localized: "Invite code not accepted", bundle: .ui)
        case .noKey: String(localized: "The server has no API key", bundle: .ui)
        case .unreachable: String(localized: "Kokobubu is not reachable", bundle: .ui)
        case .unknown: String(localized: "Checking…", bundle: .ui)
        }
    }
}

/// A setting's name with one line under it that says what it does. VoiceOver reads both.
private struct SettingLabel: View {
    var title: String
    var detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
            Text(verbatim: detail).font(.footnote).foregroundStyle(.secondary)
        }
    }
}

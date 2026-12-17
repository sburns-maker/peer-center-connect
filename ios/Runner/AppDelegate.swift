import UIKit
import Flutter
import PushKit
import CallKit
import AVFoundation

@main
@objc class AppDelegate: FlutterAppDelegate, PKPushRegistryDelegate, CXProviderDelegate {
    private var voipRegistry: PKPushRegistry?
    private var callKitProvider: CXProvider?
    private let callController = CXCallController()
    private var eventSink: FlutterEventSink?
    private var activeCallUUIDs: [String: UUID] = [:]

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        GeneratedPluginRegistrant.register(with: self)
        configureCallKit()
        configurePushKit()
        configureFlutterChannels()
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    private func configureCallKit() {
        let config = CXProviderConfiguration()
        config.localizedName = "Peer Center Connect"
        config.supportsVideo = false
        config.maximumCallsPerCallGroup = 2
        config.supportedHandleTypes = [.phoneNumber, .generic]
        callKitProvider = CXProvider(configuration: config)
        callKitProvider?.setDelegate(self, queue: nil)
    }

    private func configurePushKit() {
        voipRegistry = PKPushRegistry(queue: DispatchQueue.main)
        voipRegistry?.delegate = self
        voipRegistry?.desiredPushTypes = [.voIP]
    }

    private func configureFlutterChannels() {
        guard let controller = window?.rootViewController as? FlutterViewController else { return }
        let methodChannel = FlutterMethodChannel(
            name: "com.peercenter.connect/sip",
            binaryMessenger: controller.binaryMessenger
        )
        methodChannel.setMethodCallHandler { [weak self] call, result in
            guard let self = self else { return }
            let args = call.arguments as? [String: Any] ?? [:]
            switch call.method {
            case "getEngineInfo":
                result("iOS CallKit / PushKit bridge (Baresip XCFramework pending Xcode build)")
            case "register":
                self.eventSink?(["type": "registration", "state": "registered"])
                result(nil)
            case "unregister":
                self.eventSink?(["type": "registration", "state": "unregistered"])
                result(nil)
            case "placeCall":
                let destination = args["destination"] as? String ?? ""
                let uuid = UUID()
                let handle = CXHandle(type: .phoneNumber, value: destination)
                let startAction = CXStartCallAction(call: uuid, handle: handle)
                self.callController.request(CXTransaction(action: startAction)) { error in
                    if let error = error {
                        result(FlutterError(code: "CALLKIT_ERROR", message: error.localizedDescription, details: nil))
                    } else {
                        self.activeCallUUIDs[uuid.uuidString] = uuid
                        result(uuid.uuidString)
                    }
                }
            case "getBluetoothDevices":
                let outputs = AVAudioSession.sharedInstance().availableInputs ?? []
                let bt = outputs.filter {
                    $0.portType == .bluetoothHFP || $0.portType == .bluetoothLE || $0.portType == .bluetoothA2DP
                }.map {
                    ["id": $0.uid, "name": $0.portName, "isActive": false] as [String: Any]
                }
                result(bt)
            case "setAudioRoute":
                let route = args["route"] as? String ?? "earpiece"
                let session = AVAudioSession.sharedInstance()
                if route == "speaker" {
                    try? session.overrideOutputAudioPort(.speaker)
                } else {
                    try? session.overrideOutputAudioPort(.none)
                }
                result(nil)
            case "setProximityEnabled":
                let enabled = args["enabled"] as? Bool ?? false
                UIDevice.current.isProximityMonitoringEnabled = enabled
                result(nil)
            case "cancelCallAnsweredElsewhere":
                if let callId = args["callId"] as? String, let uuid = self.activeCallUUIDs.removeValue(forKey: callId) {
                    self.callKitProvider?.reportCall(with: uuid, endedAt: Date(), reason: .answeredElsewhere)
                }
                result(nil)
            default:
                result(nil)
            }
        }
    }

    // MARK: - PKPushRegistryDelegate
    func pushRegistry(_ registry: PKPushRegistry, didUpdate pushCredentials: PKPushCredentials, for type: PKPushType) {
        let token = pushCredentials.token.map { String(format: "%02.2hhx", $0) }.joined()
        eventSink?(["type": "voip_token", "token": token])
    }

    func pushRegistry(
        _ registry: PKPushRegistry,
        didReceiveIncomingPushWith payload: PKPushPayload,
        for type: PKPushType,
        completion: @escaping () -> Void
    ) {
        let dict = payload.dictionaryPayload
        let callId = dict["call_uuid"] as? String ?? UUID().uuidString
        let callerNumber = dict["caller_number"] as? String ?? "Unknown"
        let callerName = dict["caller_name"] as? String ?? callerNumber

        let uuid = UUID()
        activeCallUUIDs[callId] = uuid

        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: .phoneNumber, value: callerNumber)
        update.localizedCallerName = callerName
        update.hasVideo = false

        callKitProvider?.reportNewIncomingCall(with: uuid, update: update) { _ in
            completion()
        }
    }

    // MARK: - CXProviderDelegate
    func providerDidReset(_ provider: CXProvider) {
        activeCallUUIDs.removeAll()
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        action.fulfill()
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        // Baresip CoreAudio unit starts after CallKit activates AVAudioSession.
    }
}

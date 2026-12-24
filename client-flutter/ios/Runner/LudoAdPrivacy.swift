import AppTrackingTransparency
import CryptoKit
import FBAudienceNetwork
import InMobiCMP
import IronSource
import UIKit

@MainActor
final class LudoAdPrivacy: NSObject, ChoiceCmpDelegate, CCPADelegate {
  var didChange: ((Bool) -> Void)?
  var presenter: (() -> UIViewController?)?

  private static let usChoiceKey = "LudoAdPrivacy.USChoice"
  private static let trackingRetryDelays: [TimeInterval] = [0.75, 1.5, 3]
  private var runtimeAllowed = false
  private(set) var adsAllowed = false
  private var cmpStarted = false
  private var cmpReady = false
  private var gdprApplies: Bool?
  private var gdprAllowed = false
  private var gdprRequest = 0
  private var usApplies = false
  private var formOpen = false
  private var formRequested = false
  private var choosingForm = false
  private var promptedForUSPrivacy = false
  private var trackingAttempts = 0
  private var trackingRequestInFlight = false
  private var trackingRetryScheduled = false
  private var waitingForPresenter = false

  private var cmpCode: String? {
    let code = (Bundle.main.object(forInfoDictionaryKey: "LudoInMobiCMPCode") as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return code?.isEmpty == false ? code : nil
  }

  override init() {
    super.init()
    NotificationCenter.default.addObserver(self, selector: #selector(didBecomeActive(_:)),
      name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  func setRuntimeAllowed(_ allowed: Bool) {
    runtimeAllowed = allowed
    if !allowed {
      formRequested = false
    }
    reconcile()
  }

  func showOptions() -> Bool {
    guard runtimeAllowed, cmpCode != nil,
          ATTrackingManager.trackingAuthorizationStatus == .authorized else { return false }
    formRequested = true
    reconcile()
    return true
  }

  @objc nonisolated private func didBecomeActive(_ notification: Notification) {
    DispatchQueue.main.async { [weak self] in self?.resumePrivacyFlow() }
  }

  private func resumePrivacyFlow() {
    if ATTrackingManager.trackingAuthorizationStatus == .notDetermined,
       !trackingRequestInFlight, !trackingRetryScheduled,
       trackingAttempts > Self.trackingRetryDelays.count {
      trackingAttempts = 0
    }
    refreshCMP()
  }

  private func refreshCMP() {
    if cmpReady && runtimeAllowed && ATTrackingManager.trackingAuthorizationStatus == .authorized {
      let response = ChoiceCmp.shared.ping()
      updateCMP(ready: response.cmpLoaded && response.cmpStatus == .loaded,
        gdpr: response.gdprApplies, us: response.usRegulationApplies, visible: response.displayStatus == .visible)
    }
    reconcile()
  }

  private func reconcile() {
    guard runtimeAllowed, let cmpCode else {
      updateAdsAllowed(false)
      return
    }
    // Complete Apple's request before a regional form can occupy the presenter.
    let tracking = ATTrackingManager.trackingAuthorizationStatus
    guard tracking == .authorized else {
      updateAdsAllowed(false)
      if tracking == .notDetermined { requestTrackingIfReady() }
      return
    }

    // A tracking grant still requires the applicable regional ad consent below.
    if !cmpStarted, readyToPresent() {
      cmpStarted = true
      ChoiceCmp.shared.startChoice(pcode: cmpCode, delegate: self, ccpaDelegate: self, shouldDisplayIDFA: false)
    }
    let needsUSChoice = usApplies && localUSChoice == nil && !promptedForUSPrivacy &&
      (gdprApplies != true || gdprAllowed)
    if cmpReady && !formOpen && !choosingForm && (formRequested || needsUSChoice), readyToPresent() {
      showApplicableForm()
    }

    guard cmpReady, let gdprApplies, !formOpen, !formRequested, !choosingForm,
          (!gdprApplies || gdprAllowed), (!usApplies || localUSChoice == true) else {
      updateAdsAllowed(false)
      return
    }

    updateAdsAllowed(true)
  }

  private func requestTrackingIfReady() {
    guard !trackingRequestInFlight, !trackingRetryScheduled,
          trackingAttempts <= Self.trackingRetryDelays.count, readyToPresent() else { return }
    trackingRequestInFlight = true
    trackingAttempts += 1
    ATTrackingManager.requestTrackingAuthorization { [weak self] status in
      DispatchQueue.main.async { self?.completeTrackingRequest(status) }
    }
  }

  private func completeTrackingRequest(_ status: ATTrackingManager.AuthorizationStatus) {
    trackingRequestInFlight = false
    guard runtimeAllowed, status == .notDetermined,
          trackingAttempts <= Self.trackingRetryDelays.count else {
      reconcile()
      return
    }

    // iOS can return without showing an alert if another permission sheet is pending.
    trackingRetryScheduled = true
    let delay = Self.trackingRetryDelays[trackingAttempts - 1]
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
      guard let self else { return }
      self.trackingRetryScheduled = false
      self.reconcile()
    }
  }

  private func readyToPresent() -> Bool {
    guard UIApplication.shared.applicationState == .active else { return false }
    if presenter?() != nil { return true }
    if !waitingForPresenter {
      waitingForPresenter = true
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
        guard let self else { return }
        self.waitingForPresenter = false
        self.reconcile()
      }
    }
    return false
  }

  private func updateAdsAllowed(_ allowed: Bool) {
    guard adsAllowed != allowed else { return }
    adsAllowed = allowed
    // The mediation-wide GDPR flag follows the all-vendor check below.
    if gdprApplies == true { LPMPrivacySettings.setGDPRConsent(allowed) }
    if usApplies { LPMPrivacySettings.setCCPA(!allowed) }
    FBAdSettings.setDataProcessingOptions(allowed ? [] : ["LDU"])
    if #unavailable(iOS 17.0) {
      FBAdSettings.setAdvertiserTrackingEnabled(allowed)
    }
    didChange?(allowed)
  }

  private func updateCMP(ready: Bool, gdpr: Bool?, us: Bool, visible: Bool) {
    if !ready || gdprApplies != gdpr || usApplies != us {
      updateAdsAllowed(false)
      gdprAllowed = false
    }
    cmpReady = ready
    gdprApplies = gdpr
    usApplies = us
    if visible { formOpen = true }
    refreshGDPR()
  }

  private func refreshGDPR() {
    gdprRequest += 1
    let request = gdprRequest
    guard runtimeAllowed, ATTrackingManager.trackingAuthorizationStatus == .authorized,
          cmpReady, gdprApplies == true else { return }
    ChoiceCmp.shared.getGDPRData { [weak self] data in
      let purposes = data.purpose.consents
      let vendors = data.vendor.consents
      let required = data.gdprApplies == true && data.cmpStatus == .loaded &&
        (data.eventStatus == .tcloaded || data.eventStatus == .useractioncomplete) && !data.tcString.isEmpty &&
        [1, 2, 3, 4, 7].allSatisfy { purposes[String($0)] == true } &&
        vendors["333"] == true && vendors["109"] == true // InMobi and LoopMe
      let liftoff = vendors["667"]
      let chartboost = vendors["1601"]
      DispatchQueue.main.async {
      guard let self, self.runtimeAllowed, ATTrackingManager.trackingAuthorizationStatus == .authorized,
            self.cmpReady, self.gdprRequest == request else { return }
        let additional = ChoiceCmp.shared.getACData()?.additionalVendorConsent
        self.gdprAllowed = required &&
          Self.vendorAllowsAds(liftoff, additional?[1423]) &&
          Self.vendorAllowsAds(chartboost, additional?[2898]) &&
          [89, 2878, 3234].allSatisfy { additional?[$0] == true } // Meta, ironSource, Unity Ads
        self.reconcile()
      }
    }
  }

  private static func vendorAllowsAds(_ tcf: Bool?, _ additional: Bool?) -> Bool {
    tcf != false && additional != false && (tcf == true || additional == true)
  }

  private var localUSChoice: Bool? {
    guard let gpp = UserDefaults.standard.string(forKey: "IABGPP_HDR_GppString"), !gpp.isEmpty,
          let saved = UserDefaults.standard.string(forKey: Self.usChoiceKey) else { return nil }
    let fields = saved.split(separator: ":", maxSplits: 1)
    guard fields.count == 2, fields[1] == Self.digest(gpp) else { return nil }
    return fields[0] == "allowed"
  }

  private static func digest(_ value: String) -> String {
    Data(SHA256.hash(data: Data(value.utf8))).base64EncodedString()
  }

  private func showApplicableForm() {
    let manual = formRequested
    formRequested = false
    if manual && usApplies && gdprApplies == true, let controller = presenter?() {
      choosingForm = true
      let options = UIAlertController(title: NSLocalizedString("Ad privacy choices", comment: "Ad privacy"),
        message: nil, preferredStyle: .alert)
      options.addAction(UIAlertAction(title: NSLocalizedString("Consent preferences", comment: "Ad privacy"),
        style: .default) { [weak self] _ in
          DispatchQueue.main.async { self?.openChosenForm(us: false) }
        })
      options.addAction(UIAlertAction(title: NSLocalizedString("U.S. privacy choices", comment: "Ad privacy"),
        style: .default) { [weak self] _ in
          DispatchQueue.main.async { self?.openChosenForm(us: true) }
        })
      options.addAction(UIAlertAction(title: NSLocalizedString("Cancel", comment: "Cancel"),
        style: .cancel) { [weak self] _ in
          DispatchQueue.main.async {
            self?.choosingForm = false
            self?.reconcile()
          }
        })
      controller.present(options, animated: true)
    } else if usApplies || gdprApplies == true {
      openChosenForm(us: usApplies)
    }
  }

  private func openChosenForm(us: Bool) {
    guard runtimeAllowed, ATTrackingManager.trackingAuthorizationStatus == .authorized,
          UIApplication.shared.applicationState == .active else {
      choosingForm = false
      return
    }
    guard presenter?() != nil else {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.openChosenForm(us: us) }
      return
    }
    choosingForm = false
    formOpen = true
    updateAdsAllowed(false)
    if us {
      promptedForUSPrivacy = true
      ChoiceCmp.shared.showUSRegulations(ccpaDelegate: self)
    } else {
      ChoiceCmp.shared.forceDisplayUI()
    }
  }

  nonisolated func cmpDidLoad(info: PingResponse) {
    let ready = info.cmpLoaded && info.cmpStatus == .loaded
    let gdpr = info.gdprApplies
    let us = info.usRegulationApplies
    let visible = info.displayStatus == .visible
    DispatchQueue.main.async {
      self.updateCMP(ready: ready, gdpr: gdpr, us: us, visible: visible)
      self.reconcile()
    }
  }

  nonisolated func cmpDidError(error: Error) {
    DispatchQueue.main.async {
      self.updateAdsAllowed(false)
      self.cmpStarted = false
      self.cmpReady = false
      self.gdprAllowed = false
      self.formOpen = false
      self.formRequested = false
      self.choosingForm = false
    }
  }

  nonisolated func cmpUIStatusChanged(info: DisplayInfo) {
    let visible = info.displayStatus == .visible
    DispatchQueue.main.async {
      self.formOpen = visible
      if visible {
        self.formRequested = false
        self.gdprAllowed = false
        self.updateAdsAllowed(false)
      }
      self.refreshGDPR()
      self.reconcile()
    }
  }

  nonisolated func didReceiveIABVendorConsent(gdprData: GDPRData, updated: Bool) { gdprDidChange() }
  nonisolated func didReceiveAdditionalConsent(acData: ACData, updated: Bool) { gdprDidChange() }
  nonisolated func didReceiveNonIABVendorConsent(nonIabData: NonIABData, updated: Bool) {}
  nonisolated func didReceiveActionButtonTap(action: ActionButtons) {}

  nonisolated private func gdprDidChange() {
    DispatchQueue.main.async {
      self.gdprAllowed = false
      self.updateAdsAllowed(false)
      self.refreshGDPR()
    }
  }

  nonisolated func didReceiveUSRegulationsConsent(usRegData: USRegulationsData) {
    let gpp = usRegData.gppString
    let fields = [usRegData.SaleOptOut, usRegData.SharingOptOut, usRegData.TargetedAdvertisingOptOut]
    let allowed = usRegData.Version > 0 && fields.contains(2) &&
      fields.allSatisfy { $0 == 0 || $0 == 2 } &&
      [usRegData.PersonalDataConsents, usRegData.AdditionalDataProcessingConsents].allSatisfy { $0 == 0 || $0 == 1 }
    DispatchQueue.main.async {
      if gpp.isEmpty {
        UserDefaults.standard.removeObject(forKey: Self.usChoiceKey)
      } else {
        let choice = allowed ? "allowed" : "denied"
        UserDefaults.standard.set(choice + ":" + Self.digest(gpp), forKey: Self.usChoiceKey)
      }
      self.reconcile()
    }
  }

  nonisolated func didReceiveCCPAConsent(string: String) {
    DispatchQueue.main.async {
      UserDefaults.standard.removeObject(forKey: Self.usChoiceKey)
      self.reconcile()
    }
  }

  nonisolated func userDidMoveToOtherState() {
    DispatchQueue.main.async {
      self.updateAdsAllowed(false)
      UserDefaults.standard.removeObject(forKey: Self.usChoiceKey)
      self.promptedForUSPrivacy = false
      self.refreshCMP()
    }
  }
}

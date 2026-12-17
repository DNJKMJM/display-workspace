import AppKit
import Observation

/// 接続中のディスプレイの一覧を保持し、構成が変わったら作り直す。
@Observable
final class DisplayStore {
    private(set) var displays: [DisplayInfo] = []
    /// 解像度の切り替えに失敗したディスプレイ。次に成功するか構成が変わるまで残す。
    private(set) var failedDisplayIDs: Set<CGDirectDisplayID> = []

    /// 明るさを変えられるディスプレイの、今の明るさ（0〜1）。変えられないディスプレイは入らない。
    private(set) var brightness: [CGDirectDisplayID: Double] = [:]
    /// 明るさを変えられないと分かったディスプレイ（調べている途中のものは入らない）。
    private(set) var brightnessUnsupportedDisplayIDs: Set<CGDirectDisplayID> = []
    /// 明るさの設定に失敗したディスプレイ。次に成功するまで残す。
    private(set) var brightnessFailedDisplayIDs: Set<CGDirectDisplayID> = []

    /// オフにしている画面。アプリを起動し直したら空から始める（保存しない）。
    private(set) var offDisplayIDs: Set<CGDirectDisplayID> = []
    /// オン/オフの切り替えに失敗した画面。次に成功するまで残す。
    private(set) var powerFailedDisplayIDs: Set<CGDirectDisplayID> = []
    /// 明るさを 0 にしてオフにした画面の、オフにする前の明るさ。
    @ObservationIgnored private var brightnessBeforeOff: [CGDirectDisplayID: Double] = [:]

    /// DDC で明るさを変えられる外付けモニター 1 台分。
    private struct DDCDisplay {
        let service: PrivateAPI.DDC.Service
        /// モニターが返した最大値（多くは 100）。
        let max: Int
        /// 今の明るさ（0〜1）。DDC は応答が遅いので読み直さず、最後に読んだ・設定した値を持つ。
        var value: Double
    }

    @ObservationIgnored private var ddcDisplays: [CGDirectDisplayID: DDCDisplay] = [:]
    /// DDC を調べ終えたディスプレイ。構成が変わるまで調べ直さない。
    @ObservationIgnored private var ddcProbedDisplayIDs: Set<CGDirectDisplayID> = []
    @ObservationIgnored private var ddcProbe: Task<Void, Never>?
    /// スライダーを動かしている間の、送信待ちの値と送信中の処理。
    @ObservationIgnored private var ddcPendingValues: [CGDirectDisplayID: Int] = [:]
    @ObservationIgnored private var ddcSenders: [CGDirectDisplayID: Task<Void, Never>] = [:]
    /// DDC の命令を送る間隔の下限。スライダーの動きをそのまま送ると、モニターが処理しきれない。
    private static let ddcSendInterval: Duration = .milliseconds(100)

    @ObservationIgnored private var brightnessPolling: Task<Void, Never>?
    /// パネルを開いている間、明るさを読み直す間隔。キーボードの明るさキーや自動調整での変化を拾う。
    private static let brightnessPollInterval: Duration = .seconds(1)

    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var pendingRefresh: Task<Void, Never>?

    /// 構成変更の通知は短時間に何度も届くので、最後の通知からこの時間だけ待って 1 回だけ作り直す。
    private static let debounce: Duration = .milliseconds(300)

    init() {
        refresh()
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.scheduleRefresh()
            }
        }
    }

    /// 今の構成を読み直す。
    /// - Parameter reprobeDDC: 外付けモニターが DDC に応答するかを調べ直す（つなぎ替えたときなど）。
    func refresh(reprobeDDC: Bool = false) {
        let latest = DisplayProvider.currentDisplays()
        if latest != displays {
            displays = latest
        }
        if reprobeDDC {
            ddcProbedDisplayIDs = []
        }
        refreshBrightness()
        probeDDCIfNeeded()
        reconcilePower()
    }

    // MARK: - オン/オフ

    /// この画面のオン/オフを切り替えられるか（明るさを変えられる画面だけ）。
    func canControlPower(of display: DisplayInfo) -> Bool {
        brightness[display.id] != nil
    }

    /// この画面を今オフにしてよいか。点いている最後の 1 台はオフにさせない。
    func canTurnOff(_ display: DisplayInfo) -> Bool {
        canControlPower(of: display)
            && DisplayPower.canTurnOff(display.id, online: displays.map(\.id), off: offDisplayIDs)
    }

    /// 画面をオン/オフする。
    /// DDC が通る外付けはモニターをスタンバイにし、それ以外（内蔵など）は明るさを 0 にする。
    func setPower(on: Bool, for display: DisplayInfo) {
        let id = display.id
        guard on == offDisplayIDs.contains(id), on || canTurnOff(display) else { return }

        if let ddc = ddcDisplays[id] {
            let service = ddc.service
            Task { [weak self] in
                let sent = await Task.detached {
                    PrivateAPI.DDC.writePower(on: on, to: service)
                }.value
                self?.finishPowerChange(on: on, id: id, succeeded: sent)
            }
            return
        }

        let target: Double
        if on {
            target = DisplayPower.restoredBrightness(saved: brightnessBeforeOff[id])
        } else {
            brightnessBeforeOff[id] = brightness[id]
            target = 0
        }
        let succeeded = PrivateAPI.DisplayServicesBrightness.setBrightness(target, of: id)
        if succeeded {
            brightness[id] = target
        }
        finishPowerChange(on: on, id: id, succeeded: succeeded)
    }

    private func finishPowerChange(on: Bool, id: CGDirectDisplayID, succeeded: Bool) {
        guard succeeded else {
            powerFailedDisplayIDs.insert(id)
            return
        }
        powerFailedDisplayIDs.remove(id)
        if on {
            offDisplayIDs.remove(id)
            brightnessBeforeOff[id] = nil
        } else {
            offDisplayIDs.insert(id)
        }
    }

    /// 抜かれた画面の記録を捨て、つながっている画面がすべてオフになっていたらオンへ戻す。
    private func reconcilePower() {
        let online = displays.map(\.id)
        offDisplayIDs.formIntersection(online)
        powerFailedDisplayIDs.formIntersection(online)
        brightnessBeforeOff = brightnessBeforeOff.filter { online.contains($0.key) }

        for id in DisplayPower.displaysToWake(online: online, off: offDisplayIDs) {
            if let display = displays.first(where: { $0.id == id }) {
                setPower(on: true, for: display)
            }
        }
    }

    /// 明るさを 0 にしてオフにした画面を、元の明るさに戻す。アプリの終了時に呼ぶ。
    func restoreBrightnessOfOffDisplays() {
        for id in offDisplayIDs where ddcDisplays[id] == nil {
            let target = DisplayPower.restoredBrightness(saved: brightnessBeforeOff[id])
            _ = PrivateAPI.DisplayServicesBrightness.setBrightness(target, of: id)
        }
    }

    // MARK: - 明るさ

    /// 明るさを読み直す。
    func refreshBrightness() {
        var latest: [CGDirectDisplayID: Double] = [:]
        var unsupported: Set<CGDirectDisplayID> = []
        for display in displays {
            if PrivateAPI.DisplayServicesBrightness.canChange(display.id) {
                if let value = PrivateAPI.DisplayServicesBrightness.brightness(of: display.id) {
                    latest[display.id] = Brightness.clamped(value)
                    // オフの間に明るさキーなどで明るくされたら、オンに戻ったと扱う。
                    if offDisplayIDs.contains(display.id), value > DisplayPower.wakeThreshold {
                        offDisplayIDs.remove(display.id)
                        brightnessBeforeOff[display.id] = nil
                    }
                } else {
                    unsupported.insert(display.id)
                }
            } else if let ddc = ddcDisplays[display.id] {
                latest[display.id] = ddc.value
            } else if display.isBuiltin || ddcProbedDisplayIDs.contains(display.id) {
                unsupported.insert(display.id)
            }
        }
        if latest != brightness {
            brightness = latest
        }
        if unsupported != brightnessUnsupportedDisplayIDs {
            brightnessUnsupportedDisplayIDs = unsupported
        }
    }

    /// まだ調べていない外付けモニターが DDC に応答するかを、裏で調べる。
    ///
    /// DDC の出口とモニターを確実に対応付けられるのは、外付けが 1 台で出口も 1 つのときだけ。
    /// それ以外では、別のモニターの明るさを変えてしまわないよう「変えられない」として扱う。
    private func probeDDCIfNeeded() {
        let onlineIDs = Set(displays.map(\.id))
        ddcDisplays = ddcDisplays.filter { onlineIDs.contains($0.key) }
        ddcProbedDisplayIDs.formIntersection(onlineIDs)

        let candidates = displays.filter {
            !$0.isBuiltin && !PrivateAPI.DisplayServicesBrightness.canChange($0.id)
        }
        // スタンバイ中のモニターは問い合わせに応答しないので、オフの間は調べ直さない
        // （調べ直すと「変えられない」と判定され、オンに戻せなくなる）。
        let unprobed = candidates.filter {
            !ddcProbedDisplayIDs.contains($0.id) && !offDisplayIDs.contains($0.id)
        }
        guard !unprobed.isEmpty, ddcProbe == nil else { return }

        let targetID = candidates.count == 1 ? candidates[0].id : nil
        let unprobedIDs = unprobed.map(\.id)
        ddcProbe = Task { [weak self] in
            let found = await Task.detached { () -> (PrivateAPI.DDC.Service, Int, Int)? in
                let services = PrivateAPI.DDC.externalServices()
                guard targetID != nil, services.count == 1,
                      let reading = PrivateAPI.DDC.readBrightness(services[0])
                else { return nil }
                return (services[0], reading.current, reading.max)
            }.value
            guard let self else { return }
            self.ddcProbe = nil
            self.ddcProbedDisplayIDs.formUnion(unprobedIDs)
            if let targetID, let (service, current, max) = found {
                self.ddcDisplays[targetID] = DDCDisplay(
                    service: service, max: max,
                    value: Brightness.clamped(Double(current) / Double(max))
                )
            } else if let targetID {
                self.ddcDisplays[targetID] = nil
            }
            self.refreshBrightness()
        }
    }

    /// DDC で明るさを送る。スライダーを動かしている間は、最新の値だけを一定の間隔で送る。
    private func sendDDCBrightness(_ value: Double, to id: CGDirectDisplayID) {
        guard var ddc = ddcDisplays[id] else { return }
        ddc.value = value
        ddcDisplays[id] = ddc
        brightness[id] = value
        ddcPendingValues[id] = Int((value * Double(ddc.max)).rounded())
        guard ddcSenders[id] == nil else { return }

        let service = ddc.service
        ddcSenders[id] = Task { [weak self] in
            while let self, let next = self.ddcPendingValues.removeValue(forKey: id) {
                let sent = await Task.detached {
                    PrivateAPI.DDC.writeBrightness(next, to: service)
                }.value
                if sent {
                    self.brightnessFailedDisplayIDs.remove(id)
                } else {
                    self.brightnessFailedDisplayIDs.insert(id)
                }
                try? await Task.sleep(for: Self.ddcSendInterval)
            }
            self?.ddcSenders[id] = nil
        }
    }

    /// 明るさ（0〜1）を設定する。
    func setBrightness(_ value: Double, for display: DisplayInfo) {
        guard !offDisplayIDs.contains(display.id) else { return }
        let value = Brightness.clamped(value)
        if ddcDisplays[display.id] != nil {
            sendDDCBrightness(value, to: display.id)
            return
        }
        if PrivateAPI.DisplayServicesBrightness.setBrightness(value, of: display.id) {
            brightness[display.id] = value
            brightnessFailedDisplayIDs.remove(display.id)
        } else {
            brightnessFailedDisplayIDs.insert(display.id)
        }
    }

    /// パネルを開いている間だけ、明るさを定期的に読み直す。
    func startBrightnessPolling() {
        brightnessPolling?.cancel()
        brightnessPolling = Task { [weak self] in
            while !Task.isCancelled {
                self?.refreshBrightness()
                try? await Task.sleep(for: Self.brightnessPollInterval)
            }
        }
    }

    func stopBrightnessPolling() {
        brightnessPolling?.cancel()
        brightnessPolling = nil
    }

    /// 解像度を切り替える。失敗したら画面は元のままで、失敗したことだけ覚えておく。
    func setResolution(_ option: ResolutionOption, for display: DisplayInfo) {
        guard !display.isCurrent(option) else { return }
        if DisplayProvider.setResolution(option, for: display.id) {
            failedDisplayIDs.remove(display.id)
        } else {
            failedDisplayIDs.insert(display.id)
        }
        refresh()
    }

    private func scheduleRefresh() {
        pendingRefresh?.cancel()
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(for: Self.debounce)
            guard !Task.isCancelled else { return }
            // 構成が変わった（つなぎ替えた可能性がある）ので、DDC も調べ直す。
            self?.refresh(reprobeDDC: true)
        }
    }
}

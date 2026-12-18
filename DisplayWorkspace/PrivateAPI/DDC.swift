import Foundation
import IOKit

extension PrivateAPI {
    /// 外付けモニターの明るさを、DDC/CI でモニター本体に命令して変える（Apple シリコン用）。
    ///
    /// IOKit の非公開関数（IOAVService…）を、起動後に名前で探して呼ぶ。
    /// 関数が見つからない macOS・命令が届かない接続（ドックや変換アダプタ経由など）・
    /// DDC/CI に対応していないモニターでは「使えない」として返す（落とさない）。
    ///
    /// 通信は 1 回あたり数十ミリ秒かかるので、メインスレッド以外から呼ぶ。
    ///
    /// 動作を確かめた macOS: 26.7（関数があること・命令が届かない接続で「使えない」になることまで。
    /// 命令が届く接続で明るさが変わることは未確認）
    nonisolated enum DDC {
        /// モニターへの出口 1 つ分。
        struct Service: @unchecked Sendable {
            fileprivate let reference: CFTypeRef
        }

        private typealias CreateFunction = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
        private typealias TransferFunction = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn

        private static let createFunction: CreateFunction? = symbol("IOAVServiceCreateWithService")
        private static let readFunction: TransferFunction? = symbol("IOAVServiceReadI2C")
        private static let writeFunction: TransferFunction? = symbol("IOAVServiceWriteI2C")

        private static func symbol<T>(_ name: String) -> T? {
            guard let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY),
                  let pointer = dlsym(handle, name)
            else { return nil }
            return unsafeBitCast(pointer, to: T.self)
        }

        /// 命令を送ってから返事を読むまでの待ち時間。
        private static let replyWait: useconds_t = 50_000
        /// やり直す前の待ち時間。
        private static let retryWait: useconds_t = 100_000
        /// 読み取り・書き込みを試す回数の上限。
        private static let maxAttempts = 3

        /// 外付けモニター向けの出口をすべて返す。
        static func externalServices() -> [Service] {
            guard let createFunction else { return [] }
            var iterator: io_iterator_t = 0
            guard IOServiceGetMatchingServices(
                kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator
            ) == KERN_SUCCESS else { return [] }
            defer { IOObjectRelease(iterator) }

            var services: [Service] = []
            while case let entry = IOIteratorNext(iterator), entry != 0 {
                defer { IOObjectRelease(entry) }
                let location = IORegistryEntryCreateCFProperty(
                    entry, "Location" as CFString, kCFAllocatorDefault, 0
                )?.takeRetainedValue() as? String
                guard location == "External",
                      let reference = createFunction(kCFAllocatorDefault, entry)?.takeRetainedValue()
                else { continue }
                services.append(Service(reference: reference))
            }
            return services
        }

        /// 今の明るさと最大値を読む。モニターが応答しなければ nil。
        static func readBrightness(_ service: Service) -> (current: Int, max: Int)? {
            guard let readFunction, let writeFunction else { return nil }
            for attempt in 1...maxAttempts {
                var request = DDCPacket.readBrightnessRequest()
                let written = writeFunction(
                    service.reference, DDCPacket.chipAddress, DDCPacket.dataAddress,
                    &request, UInt32(request.count)
                )
                if written == KERN_SUCCESS {
                    usleep(replyWait)
                    var reply = [UInt8](repeating: 0, count: DDCPacket.replyLength)
                    let read = readFunction(
                        service.reference, DDCPacket.chipAddress, DDCPacket.dataAddress,
                        &reply, UInt32(reply.count)
                    )
                    if read == KERN_SUCCESS, let result = DDCPacket.parseBrightnessReply(reply) {
                        return result
                    }
                }
                if attempt < maxAttempts { usleep(retryWait) }
            }
            return nil
        }

        /// 明るさを設定する。
        /// - Returns: 命令を送れたら true。
        static func writeBrightness(_ value: Int, to service: Service) -> Bool {
            send(DDCPacket.writeBrightnessRequest(value: value), to: service)
        }

        /// 電源をオン、またはスタンバイにする。
        /// - Returns: 命令を送れたら true（モニターが従ったかどうかは分からない）。
        static func writePower(on: Bool, to service: Service) -> Bool {
            send(DDCPacket.writePowerRequest(on: on), to: service)
        }

        private static func send(_ packet: [UInt8], to service: Service) -> Bool {
            guard let writeFunction else { return false }
            for attempt in 1...maxAttempts {
                var request = packet
                let written = writeFunction(
                    service.reference, DDCPacket.chipAddress, DDCPacket.dataAddress,
                    &request, UInt32(request.count)
                )
                if written == KERN_SUCCESS { return true }
                if attempt < maxAttempts { usleep(retryWait) }
            }
            return false
        }
    }
}

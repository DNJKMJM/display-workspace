import Foundation

/// DDC/CI（モニターに命令を送る規格）の明るさ・電源の命令を組み立て、返事を読み解く。
/// 通信はしない計算だけの部分。
nonisolated enum DDCPacket {
    /// モニターの I2C アドレス。
    static let chipAddress: UInt32 = 0x37
    /// 命令を送る先（ホスト側のアドレス）。
    static let dataAddress: UInt32 = 0x51
    /// 明るさを表す番号（VCP コード）。
    static let brightnessCode: UInt8 = 0x10
    /// 電源の状態を表す番号（VCP コード）。
    static let powerCode: UInt8 = 0xD6
    /// 電源の値: オン。
    static let powerOn = 1
    /// 電源の値: スタンバイ。完全なオフ（4・5）は、本体のボタンを押すまで
    /// 命令を受け付けなくなるモニターがあるので使わない。
    static let powerStandby = 2
    /// 返事の長さ。
    static let replyLength = 11

    /// 「今の明るさを教えて」の命令。
    static func readBrightnessRequest() -> [UInt8] {
        withChecksum([0x82, 0x01, brightnessCode])
    }

    /// 「明るさをこの値にして」の命令。
    static func writeBrightnessRequest(value: Int) -> [UInt8] {
        writeRequest(code: brightnessCode, value: value)
    }

    /// 「電源をオンにして」「スタンバイにして」の命令。
    static func writePowerRequest(on: Bool) -> [UInt8] {
        writeRequest(code: powerCode, value: on ? powerOn : powerStandby)
    }

    private static func writeRequest(code: UInt8, value: Int) -> [UInt8] {
        let value = UInt16(clamping: max(value, 0))
        return withChecksum([0x84, 0x03, code, UInt8(value >> 8), UInt8(value & 0xFF)])
    }

    /// 返事から、今の値と最大値を取り出す。明るさの返事として読めなければ nil。
    static func parseBrightnessReply(_ reply: [UInt8]) -> (current: Int, max: Int)? {
        guard reply.count >= replyLength,
              reply[2] == 0x02,           // 「値の返事」である
              reply[3] == 0x00,           // エラーなし
              reply[4] == brightnessCode  // 明るさについての返事である
        else { return nil }
        let maxValue = Int(reply[6]) << 8 | Int(reply[7])
        let current = Int(reply[8]) << 8 | Int(reply[9])
        guard maxValue > 0, current <= maxValue else { return nil }
        return (current, maxValue)
    }

    /// 末尾に検査用の 1 バイトを足す。
    private static func withChecksum(_ body: [UInt8]) -> [UInt8] {
        let seed = UInt8(chipAddress << 1) ^ UInt8(dataAddress)
        return body + [body.reduce(seed, ^)]
    }
}

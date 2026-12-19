import Testing
@testable import DisplayWorkspace

struct DDCPacketTests {
    @Test func readRequestMatchesTheStandard() {
        // DDC/CI の「VCP の値を取得」: 長さ 0x82、命令 0x01、番号 0x10（明るさ）、検査用 1 バイト。
        #expect(DDCPacket.readBrightnessRequest() == [0x82, 0x01, 0x10, 0xAC])
    }

    @Test func writeRequestCarriesValueAsTwoBytes() {
        // 「VCP の値を設定」: 長さ 0x84、命令 0x03、番号 0x10、値の上位・下位、検査用 1 バイト。
        #expect(DDCPacket.writeBrightnessRequest(value: 50) == [0x84, 0x03, 0x10, 0x00, 0x32, 0x9A])
        #expect(DDCPacket.writeBrightnessRequest(value: 300).dropLast() == [0x84, 0x03, 0x10, 0x01, 0x2C])
    }

    @Test func writeRequestNeverSendsNegativeOrOversizedValues() {
        #expect(DDCPacket.writeBrightnessRequest(value: -5)[3...4] == [0x00, 0x00])
        #expect(DDCPacket.writeBrightnessRequest(value: 1_000_000)[3...4] == [0xFF, 0xFF])
    }

    @Test func powerRequestsUseOnAndStandby() {
        // 番号 0xD6（電源）。オンは 1、オフはスタンバイの 2（完全なオフの 4・5 は送らない）。
        #expect(DDCPacket.writePowerRequest(on: true) == [0x84, 0x03, 0xD6, 0x00, 0x01, 0x6F])
        #expect(DDCPacket.writePowerRequest(on: false) == [0x84, 0x03, 0xD6, 0x00, 0x02, 0x6C])
    }

    @Test func parsesCurrentAndMaxFromReply() {
        let reply: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x32, 0x00]
        let result = DDCPacket.parseBrightnessReply(reply)
        #expect(result?.current == 50)
        #expect(result?.max == 100)
    }

    @Test func rejectsRepliesThatAreNotABrightnessValue() {
        // 何も返ってこなかった（全部 0）。
        #expect(DDCPacket.parseBrightnessReply([UInt8](repeating: 0, count: 11)) == nil)
        // 短すぎる。
        #expect(DDCPacket.parseBrightnessReply([0x6E, 0x88, 0x02]) == nil)
        // モニターがエラーを返した（4 バイト目が 0 以外）。
        #expect(DDCPacket.parseBrightnessReply([0x6E, 0x88, 0x02, 0x01, 0x10, 0, 0, 0x64, 0, 0x32, 0]) == nil)
        // 別の番号（コントラスト 0x12）への返事。
        #expect(DDCPacket.parseBrightnessReply([0x6E, 0x88, 0x02, 0x00, 0x12, 0, 0, 0x64, 0, 0x32, 0]) == nil)
        // 最大値が 0、または今の値が最大値を超えている。
        #expect(DDCPacket.parseBrightnessReply([0x6E, 0x88, 0x02, 0x00, 0x10, 0, 0, 0x00, 0, 0x00, 0]) == nil)
        #expect(DDCPacket.parseBrightnessReply([0x6E, 0x88, 0x02, 0x00, 0x10, 0, 0, 0x64, 0, 0x65, 0]) == nil)
    }
}

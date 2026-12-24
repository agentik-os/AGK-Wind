import Foundation
import IOKit

/// Minimal access to the Apple SMC: read any key, write only what `FanControl` asks for.
final class SMC {
    struct Failure: Error, CustomStringConvertible { let description: String }

    private var connection: io_connect_t = 0

    init() throws {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { throw Failure(description: "AppleSMC not found") }
        defer { IOObjectRelease(service) }
        let result = IOServiceOpen(service, mach_task_self_, 0, &connection)
        guard result == kIOReturnSuccess else { throw Failure(description: "AppleSMC open failed \(result)") }
    }

    deinit { IOServiceClose(connection) }

    // The kernel's 80-byte SMCParamStruct, addressed by offset:
    // key 0, info.size 28, info.type 32, result 40, command 42, bytes 48...79
    private func call(_ key: String, command: UInt8, size: UInt32 = 0, bytes: [UInt8] = []) throws -> [UInt8] {
        var input = [UInt8](repeating: 0, count: 80)
        var output = [UInt8](repeating: 0, count: 80)
        let code = key.utf8.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        withUnsafeBytes(of: code) { input.replaceSubrange(0..<4, with: $0) }
        withUnsafeBytes(of: size) { input.replaceSubrange(28..<32, with: $0) }
        input[42] = command
        input.replaceSubrange(48..<48 + bytes.count, with: bytes)
        var outputSize = 80
        let result = IOConnectCallStructMethod(connection, 2, input, 80, &output, &outputSize)
        guard result == kIOReturnSuccess else {
            throw Failure(description: "\(key): kernel error 0x\(String(UInt32(bitPattern: result), radix: 16))")
        }
        guard output[40] == 0 else {
            throw Failure(description: "\(key): SMC result 0x\(String(output[40], radix: 16))")
        }
        return output
    }

    private func size(of key: String) throws -> UInt32 {
        let info = try call(key, command: 9)
        return info[28..<32].enumerated().reduce(0) { $0 | UInt32($1.element) << (8 * UInt32($1.offset)) }
    }

    func read(_ key: String) throws -> [UInt8] {
        let size = try size(of: key)
        return Array(try call(key, command: 5, size: size)[48..<48 + min(Int(size), 32)])
    }

    func write(_ key: String, _ bytes: [UInt8]) throws {
        let size = try size(of: key)
        guard Int(size) == bytes.count else { throw Failure(description: "\(key): unexpected size \(size)") }
        _ = try call(key, command: 6, size: size, bytes: bytes)
    }

    func float(_ key: String) throws -> Float {
        let b = try read(key)
        guard b.count == 4 else { throw Failure(description: "\(key): not a float") }
        return Float(bitPattern: b.enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << (8 * UInt32($1.offset)) })
    }

    func write(_ key: String, float value: Float) throws {
        try write(key, withUnsafeBytes(of: value.bitPattern.littleEndian) { Array($0) })
    }
}

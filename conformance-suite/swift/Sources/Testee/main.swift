import Foundation
import ProtoMorphic

// The conformance_test_runner testee: reads length-prefixed (4-byte little-endian)
// ConformanceRequests from stdin and answers each with a ConformanceResponse on stdout.

func codec(_ messageType: String) -> ((Data) throws -> Data)? {
    switch messageType {
    case "protobuf_test_messages.proto3.TestAllTypesProto3":
        return { try ProtobufTestMessages_Proto3_TestAllTypesProto3(serializedData: $0).serializedData() }
    case "protobuf_test_messages.editions.proto3.TestAllTypesProto3":
        return { try ProtobufTestMessages_Editions_Proto3_TestAllTypesProto3(serializedData: $0).serializedData() }
    default:
        return nil
    }
}

func respond(_ request: Conformance_ConformanceRequest) -> Conformance_ConformanceResponse.Result {
    guard let codec = codec(request.messageType) else {
        return .skipped("\(request.messageType) is not generated (proto2 and groups are unsupported)")
    }
    guard case .protobufPayload(let payload)? = request.payload, request.requestedOutputFormat == .PROTOBUF else {
        return .skipped("only the binary format is supported")
    }
    do {
        return .protobufPayload(try codec(payload))
    } catch {
        return .parseError("\(error)")
    }
}

private func read(_ count: Int) -> Data? {
    let data = FileHandle.standardInput.readData(ofLength: count)
    return data.count == count ? data : nil
}

while let size = read(4) {
    let length = size.enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
    guard let bytes = read(length) else { break }
    let result: Conformance_ConformanceResponse.Result
    do {
        result = respond(try Conformance_ConformanceRequest(serializedData: bytes))
    } catch {
        result = .runtimeError("cannot decode the request: \(error)")
    }
    let response = Conformance_ConformanceResponse(result: result).serializedData()
    var header = Data()
    for shift in stride(from: 0, to: 32, by: 8) { header.append(UInt8(truncatingIfNeeded: response.count >> shift)) }
    FileHandle.standardOutput.write(header + response)
}

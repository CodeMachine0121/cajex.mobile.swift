import Foundation

struct ProtoInt64Wire: Decodable {
    let value: Int64

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        // protobuf-JSON encodes int64 either as a number or a string; each failed attempt just tries the other form.
        if let intValue = try? container.decode(Int64.self) {
            self.value = intValue
        } else if let stringValue = try? container.decode(String.self), let parsed = Int64(stringValue) {
            self.value = parsed
        } else {
            self.value = 0
        }
    }
}

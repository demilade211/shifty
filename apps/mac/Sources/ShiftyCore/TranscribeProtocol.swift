import Foundation

/// Builds the request that turns speech into text, and reads the response.
public enum TranscribeProtocol {
    public static func requestBody(wav: Data, boundary: String) -> Data {
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        field("model", ModelPricing.transcriptionModel)
        field("prompt", "Someone asking an assistant called Shifty about what is on their computer screen. They may spell a name letter by letter; write each spelled letter as a capital joined by hyphens, like F-I-S-A-Y-O. Spelled letters can sound like short words, such as “if” for F, “is” for S or “why” for Y: write them as letters.")
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"question.wav\"\r\nContent-Type: audio/wav\r\n\r\n".utf8))
        body.append(wav)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        return body
    }

    /// The words that were said. Empty when nothing was heard, nil when the response is unreadable.
    public static func text(from data: Data) -> String? {
        struct Response: Decodable { let text: String }
        return (try? JSONDecoder().decode(Response.self, from: data))?.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

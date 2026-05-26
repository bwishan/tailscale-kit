import Foundation
import TailnetKit

enum SampleRuntime {
    static func makeEngine() -> EmbeddedTailscaleEngine {
        LibtailscaleEngine()
    }

    static func makeHTTPClient(for client: TailnetClient) throws -> TailnetHTTPClient {
        try TailnetHTTPClient(tailnetClient: client)
    }
}

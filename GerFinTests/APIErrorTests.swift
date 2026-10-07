import Foundation
import Testing
@testable import GerFin

struct APIErrorTests {
    @Test func mapsErrorsToUserMessages() {
        #expect(APIError.unauthorized.userMessage == "Invalid email or password")
        #expect(APIError.server(status: 409, message: "email already exists").userMessage == "email already exists")
        #expect(APIError.network(.timedOut).userMessage == "Connection timeout. Please check your internet connection.")
        #expect(APIError.network(.notConnectedToInternet).userMessage == "Connection error. Please check your internet connection.")
        #expect(APIError.decoding("x").userMessage == "An unexpected error occurred")
        #expect(APIError.invalidResponse.userMessage == "An unexpected error occurred")
    }
}

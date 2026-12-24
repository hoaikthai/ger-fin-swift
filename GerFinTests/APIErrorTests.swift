import Foundation
import Testing
@testable import GerFin

struct APIErrorTests {
    @Test func mapsErrorsToUserMessages() {
        #expect(APIError.unauthorized.userMessage == "Invalid email or password")
        #expect(APIError.server(status: 409, message: "email already exists").userMessage == "This conflicts with existing data")
        #expect(APIError.network(.timedOut).userMessage == "Connection timeout. Please check your internet connection.")
        #expect(APIError.network(.notConnectedToInternet).userMessage == "Connection error. Please check your internet connection.")
        #expect(APIError.decoding("x").userMessage == "An unexpected error occurred")
        #expect(APIError.invalidResponse.userMessage == "An unexpected error occurred")
    }

    @Test(arguments: [
        (400, "The server rejected this request"), (422, "The server rejected this request"),
        (403, "You are not allowed to do this"), (404, "This item no longer exists"),
        (409, "This conflicts with existing data"), (410, "This item was deleted"),
        (429, "Too many requests. Please try again later."), (500, "The server had a problem. Please try again later."),
        (503, "The server had a problem. Please try again later."), (418, "An unexpected error occurred"),
    ])
    func mapsServerStatusToLocalizedMessage(status: Int, expected: String) {
        #expect(APIError.server(status: status, message: "raw server text").userMessage == expected)
    }

    @Test func exposesRawServerMessage() {
        #expect(APIError.server(status: 400, message: "raw server text").serverMessage == "raw server text")
        #expect(APIError.unauthorized.serverMessage == nil)
        #expect(APIError.network(.timedOut).serverMessage == nil)
    }
}

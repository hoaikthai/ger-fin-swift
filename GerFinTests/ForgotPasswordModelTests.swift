import Foundation
import Testing

@testable import GerFin

@MainActor
struct ForgotPasswordModelTests {
    private let api = StubAPIClient()

    private func makeModel(email: String = "") -> ForgotPasswordModel {
        ForgotPasswordModel(api: api, email: email)
    }

    private func newPassword() -> String {
        UUID().uuidString + "x"
    }

    private func modelAtResetStep() async -> ForgotPasswordModel {
        let model = makeModel(email: "  demo@gerfin.app ")
        await model.submitRequest()
        return model
    }

    private func body(of request: StubAPIClient.Request) throws -> [String: String] {
        let object = try JSONSerialization.jsonObject(with: try #require(request.body))
        return try #require(object as? [String: String])
    }

    @Test func startsAtRequestStepWithGivenEmail() {
        let model = makeModel(email: "demo@gerfin.app")
        #expect(model.step == .request)
        #expect(model.email == "demo@gerfin.app")
        #expect(model.isLoading == false)
        #expect(model.noticeMessage == nil)
        #expect(model.bannerMessage == nil)
    }

    @Test func requestValidationBlocksRequest() async {
        let model = makeModel(email: "bad")
        await model.submitRequest()
        #expect(model.fieldErrors == [.email: .emailInvalid])
        #expect(model.step == .request)
        #expect(api.requests.isEmpty)
    }

    @Test func requestValidationReportsMissingEmail() async {
        let model = makeModel()
        await model.submitRequest()
        #expect(model.fieldErrors == [.email: .emailRequired])
        #expect(api.requests.isEmpty)
    }

    @Test func requestSendsTrimmedEmailAndMovesToReset() async throws {
        let model = await modelAtResetStep()

        #expect(api.requests.map(\.path) == ["auth/password/forgot"])
        #expect(try body(of: api.requests[0]) == ["email": "demo@gerfin.app"])
        #expect(model.step == .reset)
        #expect(model.noticeMessage == "We sent a code to your email.")
        #expect(model.bannerMessage == nil)
        #expect(model.isLoading == false)
    }

    @Test func requestFailureShowsBannerAndKeepsStep() async {
        api.setReply(.failure(.network(.timedOut)), for: "auth/password/forgot")
        let model = makeModel(email: "demo@gerfin.app")

        await model.submitRequest()

        #expect(model.step == .request)
        #expect(model.bannerMessage == "Connection timeout. Please check your internet connection.")
        #expect(model.noticeMessage == nil)
        #expect(model.isLoading == false)
    }

    @Test func resendKeepsStepClearsCodeAndShowsNotice() async throws {
        let model = await modelAtResetStep()
        model.code = "123456"
        model.noticeMessage = nil

        await model.resendCode()

        #expect(api.requests.map(\.path) == ["auth/password/forgot", "auth/password/forgot"])
        #expect(try body(of: api.requests[1]) == ["email": "demo@gerfin.app"])
        #expect(model.step == .reset)
        #expect(model.code.isEmpty)
        #expect(model.noticeMessage == "We sent a code to your email.")
    }

    @Test func resendFailureShowsBannerAndClearsNotice() async {
        let model = await modelAtResetStep()
        api.setReply(.failure(.network(.timedOut)), for: "auth/password/forgot")

        await model.resendCode()

        #expect(model.step == .reset)
        #expect(model.bannerMessage == "Connection timeout. Please check your internet connection.")
        #expect(model.noticeMessage == nil)
    }

    @Test func resetValidationReportsEveryFieldAndBlocksRequest() async {
        let model = await modelAtResetStep()
        model.code = "12a"
        model.newPassword = "short"
        model.confirmPassword = "other"

        await model.submitReset()

        #expect(
            model.fieldErrors == [
                .code: .codeInvalid,
                .newPassword: .passwordTooShort,
                .confirmPassword: .passwordsDoNotMatch,
            ])
        #expect(api.requests.map(\.path) == ["auth/password/forgot"])
        #expect(model.step == .reset)
    }

    @Test func resetValidationReportsMissingFields() async {
        let model = await modelAtResetStep()

        await model.submitReset()

        #expect(
            model.fieldErrors == [
                .code: .codeRequired,
                .newPassword: .passwordRequired,
                .confirmPassword: .confirmPasswordRequired,
            ])
    }

    @Test func resetSendsTrimmedEmailAndCodeAndMovesToDone() async throws {
        let model = await modelAtResetStep()
        let password = " " + newPassword()
        model.code = " 123456 "
        model.newPassword = password
        model.confirmPassword = password

        await model.submitReset()

        #expect(api.requests.map(\.path) == ["auth/password/forgot", "auth/password/reset"])
        #expect(
            try body(of: api.requests[1]) == ["email": "demo@gerfin.app", "code": "123456", "password": password])
        #expect(model.step == .done)
        #expect(model.bannerMessage == nil)
        #expect(model.noticeMessage == nil)
        #expect(model.isLoading == false)
    }

    @Test func resetFailureShowsBannerAndKeepsStep() async {
        let model = await modelAtResetStep()
        api.setReply(.failure(.server(status: 400, message: "invalid code")), for: "auth/password/reset")
        let password = newPassword()
        model.code = "123456"
        model.newPassword = password
        model.confirmPassword = password

        await model.submitReset()

        #expect(model.step == .reset)
        #expect(model.bannerMessage == String(localized: "auth.forgot.invalidCode"))
        #expect(model.bannerMessage == "Invalid or expired code. Check the code or send a new one.")
        #expect(model.noticeMessage == nil)
        #expect(model.isLoading == false)
    }

    @Test func resetServerErrorShowsUserMessage() async {
        let model = await modelAtResetStep()
        let error = APIError.server(status: 500, message: "boom")
        api.setReply(.failure(error), for: "auth/password/reset")
        let password = newPassword()
        model.code = "123456"
        model.newPassword = password
        model.confirmPassword = password

        await model.submitReset()

        #expect(model.step == .reset)
        #expect(model.bannerMessage == error.userMessage)
        #expect(model.isLoading == false)
    }

    @Test func changeEmailReturnsToRequestStep() async {
        let model = await modelAtResetStep()
        model.code = "123456"

        model.changeEmail()

        #expect(model.step == .request)
        #expect(model.email == "  demo@gerfin.app ")
        #expect(model.code.isEmpty)
        #expect(model.noticeMessage == nil)
        #expect(model.bannerMessage == nil)
        #expect(model.fieldErrors.isEmpty)
    }

    @Test func clearErrorRemovesOnlyThatField() async {
        let model = await modelAtResetStep()
        await model.submitReset()

        model.clearError(for: .code)

        #expect(model.fieldErrors == [.newPassword: .passwordRequired, .confirmPassword: .confirmPasswordRequired])
    }
}

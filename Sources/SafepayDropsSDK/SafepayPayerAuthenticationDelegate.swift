public protocol SafepayPayerAuthenticationDelegate: AnyObject {
    func onPayerAuthenticationSuccess(data: PayerAuthenticationSuccessData)
    func onPayerAuthenticationFailure(data: PayerAuthenticationErrorData)
    func onPayerAuthenticationRequired(data: PayerAuthenticationData)
    func onPayerAuthenticationFrictionless(data: PayerAuthenticationData)
    func onPayerAuthenticationUnavailable(data: PayerAuthenticationData)
    func onSafepayError(error: SafepayErrorData)
}

public extension SafepayPayerAuthenticationDelegate {
    func onPayerAuthenticationSuccess(data: PayerAuthenticationSuccessData) {}
    func onPayerAuthenticationFailure(data: PayerAuthenticationErrorData) {}
    func onPayerAuthenticationRequired(data: PayerAuthenticationData) {}
    func onPayerAuthenticationFrictionless(data: PayerAuthenticationData) {}
    func onPayerAuthenticationUnavailable(data: PayerAuthenticationData) {}
    func onSafepayError(error: SafepayErrorData) {}
}

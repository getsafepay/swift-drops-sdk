public final class SafepayPayerAuthenticationController {

    public let view: SafepayPayerAuthenticationView

    public var delegate: SafepayPayerAuthenticationDelegate? {
        get { view.delegate }
        set { view.delegate = newValue }
    }

    public init(view: SafepayPayerAuthenticationView) {
        self.view = view
    }

    public func configure(_ configuration: SafepayPayerAuthenticationConfiguration) {
        view.configure(configuration)
    }

    public func destroy() {
        view.dispose()
    }
}

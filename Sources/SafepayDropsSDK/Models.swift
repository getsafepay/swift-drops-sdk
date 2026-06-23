public struct BillingAddress {
    public let street1: String
    public let street2: String?
    public let city: String
    public let state: String?
    public let postalCode: String?
    public let country: String

    public init(
        street1: String,
        street2: String? = nil,
        city: String,
        state: String? = nil,
        postalCode: String? = nil,
        country: String
    ) {
        self.street1 = street1
        self.street2 = street2
        self.city = city
        self.state = state
        self.postalCode = postalCode
        self.country = country
    }
}

public struct AuthorizationOptions {
    public let doCapture: Bool
    public let doCardOnFile: Bool

    public init(doCapture: Bool = false, doCardOnFile: Bool = false) {
        self.doCapture = doCapture
        self.doCardOnFile = doCardOnFile
    }
}

public struct SafepayPayerAuthenticationConfiguration {
    public let environment: SafepayEnvironment
    public let authToken: String
    public let tracker: String
    public let deviceDataCollectionJWT: String
    public let deviceDataCollectionURL: String
    public let billing: BillingAddress?
    public let authorizationOptions: AuthorizationOptions
    public let user: String?

    public init(
        environment: SafepayEnvironment,
        authToken: String,
        tracker: String,
        deviceDataCollectionJWT: String,
        deviceDataCollectionURL: String,
        billing: BillingAddress? = nil,
        authorizationOptions: AuthorizationOptions = AuthorizationOptions(),
        user: String? = nil
    ) {
        self.environment = environment
        self.authToken = authToken
        self.tracker = tracker
        self.deviceDataCollectionJWT = deviceDataCollectionJWT
        self.deviceDataCollectionURL = deviceDataCollectionURL
        self.billing = billing
        self.authorizationOptions = authorizationOptions
        self.user = user
    }
}

public struct PayerAuthenticationData {
    public let tracker: String
    public let requestId: String?
    public let errorMessage: String?
}

public struct PayerAuthenticationErrorData {
    public let tracker: String
    public let requestId: String?
    public let error: String
}

public struct PayerAuthenticationSuccessData {
    public let tracker: String
    public let requestId: String?
    public let paymentMethod: String?
    public let authorization: String?
}

public struct SafepayErrorData {
    public let message: String?
    public let status: Int?
    public let raw: String
}

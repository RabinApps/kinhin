/// An id a forge's answer supplied, checked before it is put into a request path as it is: ids are UUIDs or numbers,
/// and anything else could aim the request, which carries the token, at another endpoint (`../`, `?`) or make
/// `URLComponents.percentEncodedPath` trap (a space, a stray `%`).
enum ForgePathID {
    static func checked(_ id: String, _ what: String, forge: ForgeID) throws -> String {
        guard GitHubScaleSetEndpointPolicy.isSafeSegment(id) else {
            throw ForgeAPIError.decoding(forge: forge, what: "the \(what) id is not a plain identifier")
        }
        return id
    }
}

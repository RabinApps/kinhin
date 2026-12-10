#if !canImport(Security)
    import KinhinKit

    /// The status tests inject for a store that cannot be reached; Linux has no Security framework to define it.
    let errSecInteractionNotAllowed: OSStatus = -25308
#endif

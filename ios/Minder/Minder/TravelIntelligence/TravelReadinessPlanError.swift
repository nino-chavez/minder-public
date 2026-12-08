enum TravelReadinessPlanError: Error, Equatable {
    case occurrenceMismatch
    case destinationMismatch
    case evidenceMismatch
    case milestoneMismatch
    case missingSourceEvidence
    case duplicateSourceEvidence
    case staleReadinessEvidence
    case arrivalTargetMismatch
    case staleEstimate
}

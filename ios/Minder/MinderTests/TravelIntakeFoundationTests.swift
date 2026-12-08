import Foundation
import Testing
@testable import Minder

struct TravelIntakeFoundationTests {
    @Test func americanFlightProducesReviewableFactsButProductionCatalogFailsClosed() throws {
        let text = """
        American Airlines
        Flight AA 4321
        ORD → EWR
        Wed, Aug 26, 1:15 PM - Wed, Aug 26, 4:39 PM
        Duration 2h 24m
        Confirmation: ZZTEST
        Seat: 3C
        Terminal: 3
        Gate: H12
        Baggage: 1 checked bag
        """

        let proposal = try #require(TravelIntakeParser.parse(text: text, explicitSourceURL: nil))
        guard case .flight(let flight) = proposal.segment else { Issue.record("Expected flight"); return }

        #expect(flight.provider == .american)
        #expect(flight.flightNumber == "AA 4321")
        #expect(flight.originAirportCode == "ORD")
        #expect(flight.destinationAirportCode == "EWR")
        #expect(flight.scheduledDepartureText?.contains("1:15 PM") == true)
        #expect(flight.scheduledArrivalText?.contains("4:39 PM") == true)
        #expect(flight.durationText == "2h 24m")
        #expect(flight.confirmationCode == "ZZTEST")
        #expect(flight.seat == "3C")
        #expect(flight.terminal == "3")
        #expect(flight.gate == "H12")
        #expect(flight.baggage == "1 checked bag")
        #expect(proposal.source.action == .none)
        #expect(proposal.source.fallback == .copyProviderAndConfirmation)
        #expect(proposal.uncertainties.contains(.sourceLinkUnavailable))
        #expect(TravelIntakeParser.capability(for: .american) == nil)
        let productionEntry = try #require(TravelProviderCapabilityCatalog.production.entry(for: .american))
        #expect(productionEntry.evidenceState == .implementedOnly)
        #expect(productionEntry.lastValidatedAt == nil)
        #expect(productionEntry.reviewDueAt == nil)
    }

    @Test func unitedFlightUsesExactSharedURLOverNonActionableGenericEntry() throws {
        let url = try #require(URL(string: "https://www.united.com/en/us/trip-details"))
        let proposal = try #require(TravelIntakeParser.parse(
            text: "United\nFlight UA 661\nORD -> EWR\nAug 26, 2026 9:00 AM - Aug 26, 2026 12:15 PM",
            explicitSourceURL: url
        ))

        guard case .flight(let flight) = proposal.segment else { Issue.record("Expected flight"); return }
        #expect(flight.provider == .united)
        #expect(proposal.source.sharedURL == url)
        #expect(proposal.source.action == .exactSharedURL(url))
    }

    @Test func unitedFlightWithoutAnExactHTTPSURLSurfacesUnavailableSourceLink() throws {
        let proposal = try #require(TravelIntakeParser.parse(
            text: "United\nFlight UA 661\nORD -> EWR\nAug 26, 2026 9:00 AM - Aug 26, 2026 12:15 PM",
            explicitSourceURL: nil
        ))

        #expect(proposal.source.action == .none)
        #expect(proposal.source.fallback == .copyProviderAndConfirmation)
        #expect(proposal.uncertainties.contains(.sourceLinkUnavailable))
        #expect(TravelIntakeParser.capability(for: .united) == nil)
    }

    @Test func printedAmericanURLIsNotAnExactSourceLinkWithoutAnExplicitSharedURL() throws {
        let proposal = try #require(TravelIntakeParser.parse(
            text: "American Airlines\nFlight AA 4321\nORD -> EWR\nSee https://www.aa.com/travel-information\nAug 26, 2026 1:15 PM - Aug 26, 2026 4:39 PM",
            explicitSourceURL: nil
        ))

        #expect(proposal.source.sharedURL == nil)
        #expect(proposal.source.action == .none)
        #expect(proposal.uncertainties.contains(.sourceLinkUnavailable))
    }

    @Test func printedUnitedURLIsNotAnExactSourceLinkWithoutAnExplicitSharedURL() throws {
        let proposal = try #require(TravelIntakeParser.parse(
            text: "United\nFlight UA 661\nORD -> EWR\nSee https://www.united.com/en/us/fly\nAug 26, 2026 9:00 AM - Aug 26, 2026 12:15 PM",
            explicitSourceURL: nil
        ))

        #expect(proposal.source.sharedURL == nil)
        #expect(proposal.source.action == .none)
        #expect(proposal.uncertainties.contains(.sourceLinkUnavailable))
    }

    @Test func validatedFixedEntryRequiresMatchingInputAndCurrentPhysicalEvidence() throws {
        let entryURL = try #require(URL(string: "https://example.com/trips"))
        let now = Date(timeIntervalSince1970: 1_788_000_000)
        let catalog = TravelProviderCapabilityCatalog(entries: [
            .init(
                provider: .american,
                supportedInputs: [.manualPaste],
                action: .fixedGenericEntry(entryURL),
                fallback: .copyProviderAndConfirmation,
                owner: "Minder iOS",
                evidenceState: .validated,
                lastValidatedAt: now.addingTimeInterval(-60),
                reviewDueAt: now.addingTimeInterval(60)
            )
        ])

        let validated = TravelIntakeParser.sourceReference(
            provider: .american,
            explicitSourceURL: nil,
            inputRepresentation: .manualPaste,
            catalog: catalog,
            now: now
        )
        #expect(validated.action == .providerEntry(.init(provider: .american, entryURL: entryURL, opensInBrowserWhenAppUnavailable: true)))

        let mismatchedInput = TravelIntakeParser.sourceReference(
            provider: .american,
            explicitSourceURL: nil,
            inputRepresentation: .share,
            catalog: catalog,
            now: now
        )
        #expect(mismatchedInput.action == .none)
        #expect(mismatchedInput.fallback == .copyProviderAndConfirmation)

        let expired = TravelIntakeParser.sourceReference(
            provider: .american,
            explicitSourceURL: nil,
            inputRepresentation: .manualPaste,
            catalog: catalog,
            now: now.addingTimeInterval(61)
        )
        #expect(expired.action == .none)
        #expect(expired.fallback == .copyProviderAndConfirmation)

        let failedCatalog = TravelProviderCapabilityCatalog(entries: [
            .init(
                provider: .american,
                supportedInputs: [.manualPaste],
                action: .fixedGenericEntry(entryURL),
                fallback: .copyProviderAndConfirmation,
                owner: "Minder iOS",
                evidenceState: .failed,
                lastValidatedAt: now.addingTimeInterval(-60),
                reviewDueAt: now.addingTimeInterval(60)
            )
        ])
        let failed = TravelIntakeParser.sourceReference(
            provider: .american,
            explicitSourceURL: nil,
            inputRepresentation: .manualPaste,
            catalog: failedCatalog,
            now: now
        )
        #expect(failed.action == .none)
        #expect(failed.fallback == .copyProviderAndConfirmation)
    }

    @Test func exactSharedHTTPSURLWinsEvenWhenCatalogEntryIsUnsupported() throws {
        let url = try #require(URL(string: "https://mail.example.com/message/42"))
        let source = TravelIntakeParser.sourceReference(
            provider: .gmail,
            explicitSourceURL: url,
            inputRepresentation: .sharedHTTPSURL,
            catalog: .production,
            now: .now
        )

        #expect(source.action == .exactSharedURL(url))
        #expect(source.fallback == nil)
    }

    @Test func hiltonLodgingProducesReviewableStayWithoutSyntheticDeepLink() throws {
        let text = """
        Watt Hotel Rahway, Tapestry Collection by Hilton
        Stay: Wed, Aug 26 - Thu, Aug 27
        Check-in: 3:00 PM
        Check-out: 11:00 AM
        Address: 1403 Irving Street, Rahway, NJ
        Phone: 555-0100
        Confirmation: HOTEL123
        Room: King room
        Guests: 1
        """
        let proposal = try #require(TravelIntakeParser.parse(text: text, explicitSourceURL: nil))
        guard case .lodging(let lodging) = proposal.segment else { Issue.record("Expected lodging"); return }

        #expect(lodging.provider == .hilton)
        #expect(lodging.propertyName == "Watt Hotel Rahway, Tapestry Collection by Hilton")
        #expect(lodging.arrivalText == "Wed, Aug 26")
        #expect(lodging.departureText == "Thu, Aug 27")
        #expect(lodging.checkInText == "3:00 PM")
        #expect(lodging.checkOutText == "11:00 AM")
        #expect(lodging.address == "1403 Irving Street, Rahway, NJ")
        #expect(lodging.phone == "555-0100")
        #expect(lodging.confirmationCode == "HOTEL123")
        #expect(lodging.room == "King room")
        #expect(lodging.guestCount == "1")
        #expect(proposal.source.action == .none)
        #expect(proposal.uncertainties.contains(.sourceLinkUnavailable))
    }

    @Test func incompleteOrConflictingInputDoesNotInventTravel() {
        #expect(TravelIntakeParser.parse(text: "American Airlines\nFlight AA 4321", explicitSourceURL: nil) == nil)
        #expect(TravelIntakeParser.parse(text: "Hotel\nCheck-in: 3:00 PM", explicitSourceURL: nil) == nil)
        #expect(TravelIntakeParser.parse(text: "AA 4321 ORD -> EWR\nUA 661 ORD -> EWR", explicitSourceURL: nil) == nil)
    }

    @Test func proposalEncodingNeverContainsInputDocumentText() throws {
        let secret = "Source body that must not become a travel record"
        let proposal = try #require(TravelIntakeParser.parse(
            text: "\(secret)\nAmerican Airlines\nAA 4321\nORD -> EWR\nAug 26, 2026 1:15 PM - Aug 26, 2026 4:39 PM",
            explicitSourceURL: nil
        ))
        let data = try JSONEncoder().encode(proposal)
        #expect(!String(decoding: data, as: UTF8.self).contains(secret))
    }
}

// Builds the DOI finder chain, the metadata source chain and the live Crossref lookup.
import Foundation

enum MetadataChain {
    static func doiFinder() -> any DOIFinding {
        AttributesDOIHandler(next: FirstPageDOIHandler(next: nil))
    }

    static func sources(
        lookup: (any MetadataLookup)?,
        inspector: any PDFFileInspecting
    ) -> any MetadataSourceHandler {
        let local = PDFAttributesMetadataHandler(inspector: inspector, next: FileNameMetadataHandler())
        guard let lookup else { return local }
        return CrossrefMetadataHandler(lookup: lookup, next: local)
    }

    static func liveLookup(projectURL: String? = nil) -> any MetadataLookup {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        return CrossrefClient(userAgent: CrossrefClient.userAgent(version: version, projectURL: projectURL))
    }
}

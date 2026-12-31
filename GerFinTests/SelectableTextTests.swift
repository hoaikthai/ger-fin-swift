import Testing
import UIKit

@testable import GerFin

@MainActor
struct SelectableTextTests {
    @Test func fontScalesOnceFromTheLargeBaseSize() {
        let large = UITraitCollection(preferredContentSizeCategory: .large)
        let accessibility = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        let base = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: large).pointSize
        let system = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: accessibility).pointSize

        let scaledAtLarge = SelectableText.font(compatibleWith: large).pointSize
        let scaledAtAccessibility = SelectableText.font(compatibleWith: accessibility).pointSize

        #expect(scaledAtLarge == base)
        #expect(scaledAtAccessibility > base)
        #expect(scaledAtAccessibility <= system)
    }

    @Test func fontIsMonospaced() {
        #expect(SelectableText.font().fontDescriptor.symbolicTraits.contains(.traitMonoSpace))
    }
}

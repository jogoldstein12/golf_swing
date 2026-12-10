// The pro reference set the app compares swings against, when one ships in the bundle.
//
// Nothing is bundled yet: a reference must be measured by our own pipeline on pro footage
// we have the right to use (`swingctl reference`, see docs/VALIDATION.md). Drop the
// resulting `pro_reference.json` into SwingThrough/ and XcodeGen bundles it. With no file,
// no tour comparison is shown — never a placeholder range.
import Foundation
import SwingKit

enum ProReferenceStore {
    static let resourceName = "pro_reference"

    static let bundled: ProReferenceSet? = load(from: Bundle.main)

    static func load(from bundle: Bundle) -> ProReferenceSet? {
        guard let url = bundle.url(forResource: resourceName, withExtension: "json") else { return nil }
        do {
            return try ProReferenceSet.load(from: url)
        } catch {
            NSLog("SwingThrough: pro reference unreadable, tour comparison disabled: %@",
                  error.localizedDescription)
            return nil
        }
    }
}

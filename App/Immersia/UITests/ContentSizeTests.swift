import XCTest
import class Vision.VNImageRequestHandler
import class Vision.VNRecognizeTextRequest

/// Measures that every text element the accessibility audits show follows the person's text size, in the simulator's
/// light or dark appearance: the empty Journal, the Camera catalog, the Super 8, 16mm and 6×6 Load Film screens (the 16mm
/// with its Film Stock choice, the control the 6×6 shows too, and its look line on either stock), the low-storage
/// warning a Load Film screen shows while free space reads under 2 GB, and Settings in
/// landscape. It stands in for Xcode's
/// Dynamic Type audit, which grows the text in place and flagged correctly resizing text from run to run
/// (Evidence/NativeApp/qa13-audit-exceptions-052.md and Evidence/NativeApp/scroll-indicator-drag-053.md). Each element's
/// text must grow by at least 4 percent at every step from L to AX XXXL, never shrink below L, and never be clipped by
/// its frame or the screen. Navigation titles are not measured; the Film Journal's and Choose a Camera's, and the dial's
/// capacity lines below XXL, are read back from a screenshot to check they draw whole.
/// The introduction's five steps are not measured for growth: each text is brought whole between the bars and read back.
@MainActor
final class ContentSizeTests: ScreenTestCase {
    /// A text element to measure, found in an accessibility snapshot by type and identifier, exact label or label prefix.
    private struct Target {
        let name: String
        let type: XCUIElement.ElementType
        var identifier: String? = nil
        var label: String? = nil
        /// For text whose label carries a value that varies, such as a permission state or an error.
        var labelPrefix: String? = nil
        /// Whether the text itself is tinted. Otherwise only neutral pixels count as text, so a tinted icon
        /// beside it, such as the entitlement ticket, which the list keeps near one size, is not measured.
        var tinted = false
        /// A section header, which spans its row; a control's own text with the same label is narrower.
        var header = false
        /// Text that is shown only in some states, such as a Trial error, and is not required to appear.
        var optional = false
        /// A label the element shows only until the app has read some state, such as "Checking Trial status": the
        /// screen is held where it is until the label changes, so the settled text is measured.
        var unsettled: String? = nil
        /// For the Camera names, set in the serif display face: the label of the capacity line below, 5 pt down.
        /// At XS the "p" descender of "Disposable" ends exactly on the name's own line box, its 3 px foot fully drawn
        /// and nothing beyond it, which reads as clipping against the line box; so the bottom edge is judged against
        /// the gap above the capacity line, where text cut by its row still fails.
        var clearance: String? = nil
        /// A symbol drawn inside the element's frame, which the list keeps near one size: the text is measured
        /// below it (`above`) or beside it (`leading`), by the symbol's accessibility identifier.
        var symbol: (identifier: String, side: SymbolSide)? = nil
        /// The width at the row's end that holds a symbol growing with the text and hidden from accessibility, left out so
        /// the symbol cannot stand for words that do not grow.
        var trailing: CGFloat = 0
        /// The identifier of a text element above whose line box this element's taller frame reaches: the text is
        /// measured below that element's frame.
        var below: String? = nil
        /// The least height of the element's frame, the area that takes a tap, at every size.
        var minimumHeight: CGFloat? = nil

        @MainActor func find(in root: XCUIElementSnapshot) -> XCUIElementSnapshot? {
            var matches: [XCUIElementSnapshot] = []
            func visit(_ element: XCUIElementSnapshot) {
                if element.elementType == type, identifier.map({ element.identifier == $0 }) ?? true,
                   label.map({ element.label == $0 }) ?? true, labelPrefix.map({ element.label.hasPrefix($0) }) ?? true {
                    matches.append(element)
                }
                element.children.forEach(visit)
            }
            visit(root)
            // A symbol and text can combine in a label; the inner text element is the narrower match.
            return header ? matches.max { $0.frame.width < $1.frame.width } : matches.min { $0.frame.width < $1.frame.width }
        }

        /// The area that holds the element's text: its frame, less its symbol's side when it has one.
        @MainActor func textFrame(in root: XCUIElementSnapshot) -> CGRect? {
            guard var frame = find(in: root)?.frame else { return nil }
            if let below, let above = Target(name: "", type: .staticText, identifier: below).find(in: root)?.frame {
                frame = CGRect(x: frame.minX, y: max(frame.minY, above.maxY), width: frame.width,
                               height: frame.maxY - max(frame.minY, above.maxY))
            }
            frame.size.width -= trailing
            guard let symbol else { return frame }
            var images: [CGRect] = []
            func visit(_ element: XCUIElementSnapshot) {
                if element.elementType == .image, element.identifier == symbol.identifier, element.frame.intersects(frame) {
                    images.append(element.frame)
                }
                element.children.forEach(visit)
            }
            visit(root)
            guard let image = images.first else { return nil }
            switch symbol.side {
            case .above: return CGRect(x: frame.minX, y: image.maxY, width: frame.width, height: frame.maxY - image.maxY)
            case .leading: return CGRect(x: image.maxX, y: frame.minY, width: frame.maxX - image.maxX, height: frame.height)
            }
        }
    }

    private enum SymbolSide { case above, leading }

    private struct Sample {
        let frame: CGRect
        let ink: Int
        let navigation: CGFloat
    }

    private static let superEight: [Target] = [
        Target(name: "Capacity", type: .staticText, label: "Capacity, 3 minutes 20 seconds of film"),
        Target(name: "Reveal", type: .staticText, label: "One Movie after Development"),
        Target(name: "Sound", type: .staticText,
               label: "Sound: Recorded while filming when microphone access is allowed. The first request appears when you open the Camera."),
        Target(name: "Controls", type: .staticText,
               label: "Handheld; Focus switch: Auto / Fixed; tap to focus in Auto; automatic exposure, 18 frames per second"),
        Target(name: "Look", type: .staticText,
               label: "1960s home-movie camera: muted color, a warm glow, fine grain, an unsteady frame, flicker, dust and hair"),
        Target(name: "Movie Orientation", type: .staticText, label: "Movie Orientation"),
        Target(name: "Portrait", type: .button, label: "Portrait"),
        Target(name: "Landscape", type: .button, label: "Landscape"),
    ]

    private static let superEightTitleAndLoad: [Target] = [
        Target(name: "Film title", type: .staticText, identifier: "film-title-heading"),
        // The field's frame is at least 44 points tall, centered on its text, so at the smaller sizes it reaches over
        // the heading's line box (Evidence/NativeApp/title-field-hit-area-056.md).
        Target(name: "Title field", type: .textField, identifier: "film-title", below: "film-title-heading", minimumHeight: 44),
        Target(name: "Entitlement", type: .staticText, identifier: "load-entitlement", unsettled: "Checking Trial status"),
        Target(name: "Note", type: .staticText, identifier: "load-note"),
        Target(name: "Subscription", type: .button, label: "Subscription"),
        Target(name: "Load Film", type: .button, identifier: "load-film", tinted: true),
    ]

    /// At accessibility XXXL on the SE, the Super 8 form is too tall to measure all its title, access and action rows
    /// in one three-minute screen test. Keep the same measurement for every row, split into the three visible groups.
    private static let superEightTitle: [Target] = Array(superEightTitleAndLoad.prefix(2))
    private static let superEightAccess: [Target] = Array(superEightTitleAndLoad[2..<4])
    private static let superEightActions: [Target] = Array(superEightTitleAndLoad.suffix(2))

    private static let sixteenMillimeter: [Target] = [
        Target(name: "16mm Capacity", type: .staticText, label: "Capacity, 2 minutes 47 seconds of film"),
        Target(name: "16mm Sound", type: .staticText,
               label: "Sound: Recorded while filming when microphone access is allowed. The first request appears when you open the Camera."),
        Target(name: "16mm Controls", type: .staticText,
               label: "Auto focus with tap to focus; deliberate framing, 24 frames per second"),
        Target(name: "16mm Look", type: .staticText, label: "Visible grain, a red highlight glow, minor jitter and weave, soft dark edges"),
        Target(name: "Film Stock", type: .staticText, label: "Film Stock"),
        Target(name: "Color", type: .button, label: "Color"),
        Target(name: "Black and white", type: .button, label: "Black and white"),
    ]

    /// The 6×6 Load screen's own text: its controls line and its look lines, one per Film Stock. The Film Stock choice is
    /// the control the 16mm screen shows and is measured there.
    private static let sixBySix: [Target] = [
        Target(name: "6×6 Controls", type: .staticText,
               label: "Square framing; Focus switch: Auto / Manual; tap to focus in Auto; Focus slider in Manual; deliberate exposure; optical focus only"),
        Target(name: "6×6 Picture", type: .staticText, label: "Borderless square picture"),
        Target(name: "6×6 Color look", type: .staticText, label: "Color: natural, warm color, very fine grain and gentle contrast"),
        Target(name: "6×6 Black and white look", type: .staticText, label: "Black and white: high contrast and distinct grain"),
    ]

    /// The 16mm look line once Black and white is chosen, which names the glow that stock develops.
    private static let sixteenMillimeterBlackAndWhite: [Target] = [
        Target(name: "16mm Black and white look", type: .staticText,
               label: "Visible grain, a neutral highlight glow, minor jitter and weave, soft dark edges"),
    ]

    /// The low-storage warning on the Disposable Load screen, shown only while free space reads under 2 GB. Its
    /// symbol is tinted and its text is not, so only the text is measured.
    private static let lowStorage: [Target] = [
        Target(name: "Low storage warning", type: .staticText, identifier: "low-storage-warning"),
    ]

    /// The empty state's line, under its orbit drawing (A02).
    private static let journal: [Target] = [
        Target(name: "Empty Journal", type: .staticText, label: "Your Journal begins here"),
    ]

    private static let catalog: [Target] = [
        Target(name: "Photo header", type: .staticText, label: "Photo", header: true),
        Target(name: "Disposable", type: .staticText, label: "Disposable", clearance: "27 exposures"),
        Target(name: "Disposable capacity", type: .staticText, label: "27 exposures"),
        Target(name: "Instant", type: .staticText, label: "Instant", clearance: "10 exposures"),
        Target(name: "Instant capacity", type: .staticText, label: "10 exposures"),
        Target(name: "6×6", type: .staticText, label: "6×6", clearance: "12 exposures"),
        Target(name: "6×6 capacity", type: .staticText, label: "12 exposures"),
        Target(name: "Movie header", type: .staticText, label: "Movie", header: true),
        Target(name: "Super 8", type: .staticText, label: "Super 8", clearance: "3 minutes 20 seconds of film"),
        Target(name: "Super 8 capacity", type: .staticText, label: "3 minutes 20 seconds of film"),
        Target(name: "16mm", type: .staticText, label: "16mm", clearance: "2 minutes 47 seconds of film"),
        Target(name: "16mm capacity", type: .staticText, label: "2 minutes 47 seconds of film"),
        Target(name: "Camera line", type: .staticText, identifier: "camera-line"),
    ]

    /// Settings as a Debug build shows it with the testing unlock off, including the testing section, in two halves:
    /// at the largest sizes the whole screen takes longer to scroll through than one test may run. The top half is the
    /// testing switches and Privacy (A04); the bottom half is the Films rows, opened to their full words, and the
    /// version.
    private static let settingsTop: [Target] = [
        Target(name: "Debug testing header", type: .staticText, label: "Debug testing", header: true),
        Target(name: "Testing unlock", type: .staticText, label: "Testing unlock - Debug build"),
        Target(name: "Testing unlock note", type: .staticText, labelPrefix: "Debug builds only."),
        Target(name: "Develop at once", type: .staticText, label: "Develop at once - Debug build"),
        Target(name: "Develop at once note", type: .staticText, labelPrefix: "While on, each capture"),
        Target(name: "Privacy header", type: .staticText, label: "Privacy", header: true),
        Target(name: "Camera permission", type: .staticText, labelPrefix: "Camera, "),
        Target(name: "Photos permission", type: .staticText, labelPrefix: "Photos (add only), "),
        Target(name: "Microphone", type: .staticText, labelPrefix: "Microphone, "),
        Target(name: "No accounts", type: .staticText, labelPrefix: "No Accounts, sign-in"),
        Target(name: "Open iPhone Settings", type: .button, label: "Open iPhone Settings"),
    ]

    private static let settingsBottom: [Target] = [
        Target(name: "Films header", type: .staticText, label: "Films", header: true),
        Target(name: "Trial error", type: .staticText, labelPrefix: "Trial status unavailable:", optional: true),
        Target(name: "Trial row", type: .button, identifier: "settings-Trial"),
        Target(name: "Trial rule", type: .staticText, labelPrefix: "One complete Film per iPhone, with any Camera"),
        Target(name: "Trial record", type: .staticText, labelPrefix: "The Trial record stays"),
        Target(name: "Settings Subscription", type: .button, label: "Subscription"),
        Target(name: "Storage row", type: .button, identifier: "settings-Storage and backup"),
        Target(name: "Backup", type: .staticText, labelPrefix: "Films, sealed captures"),
        Target(name: "Photos row", type: .button, identifier: "settings-Saving to Photos"),
        Target(name: "Photos exports", type: .staticText, labelPrefix: "Exports are optional."),
        Target(name: "Introduction row", type: .button, identifier: "show-introduction", trailing: 80),
        Target(name: "Version", type: .staticText, label: "Immersia 1.0"),
    ]

    private static let sizes = ["XS", "S", "M", "L", "XL", "XXL", "XXXL",
                                "AccessibilityM", "AccessibilityL", "AccessibilityXL", "AccessibilityXXL", "AccessibilityXXXL"]

    /// Samples by target and then by size and appearance, from every size measured in this run. Each test
    /// measures one size of one group of text, to stay inside the per-test time allowance, and checks growth
    /// against whichever neighboring sizes are already here, so a full run checks every step from XS to AX XXXL
    /// in any order.
    private static var measured: [String: [String: Sample]] = [:]

    /// The simulator's appearance, which the run sets (`xcrun simctl ui <device> appearance`); setting
    /// `XCUIDevice.shared.appearance` from the test did not change the app's rendering on iOS 26.5.
    private static var appearance: String { XCUIDevice.shared.appearance == .dark ? "dark" : "light" }

    func testSuperEightLoadScreenInfoTextAtExtraSmall() throws { check("XS") }
    func testSuperEightLoadScreenInfoTextAtSmall() throws { check("S") }
    func testSuperEightLoadScreenInfoTextAtMedium() throws { check("M") }
    func testSuperEightLoadScreenInfoTextAtLarge() throws { check("L") }
    func testSuperEightLoadScreenInfoTextAtExtraLarge() throws { check("XL") }
    func testSuperEightLoadScreenInfoTextAtExtraExtraLarge() throws { check("XXL") }
    func testSuperEightLoadScreenInfoTextAtExtraExtraExtraLarge() throws { check("XXXL") }
    func testSuperEightLoadScreenInfoTextAtAccessibilityMedium() throws { check("AccessibilityM") }
    func testSuperEightLoadScreenInfoTextAtAccessibilityLarge() throws { check("AccessibilityL") }
    func testSuperEightLoadScreenInfoTextAtAccessibilityExtraLarge() throws { check("AccessibilityXL") }
    func testSuperEightLoadScreenInfoTextAtAccessibilityExtraExtraLarge() throws { check("AccessibilityXXL") }
    func testSuperEightLoadScreenInfoTextAtAccessibilityExtraExtraExtraLarge() throws { check("AccessibilityXXXL") }

    func testSuperEightLoadScreenTitleAndLoadTextAtExtraSmall() throws { checkSuperEightTitleAndLoad("XS") }
    func testSuperEightLoadScreenTitleAndLoadTextAtSmall() throws { checkSuperEightTitleAndLoad("S") }
    func testSuperEightLoadScreenTitleAndLoadTextAtMedium() throws { checkSuperEightTitleAndLoad("M") }
    func testSuperEightLoadScreenTitleAndLoadTextAtLarge() throws { checkSuperEightTitleAndLoad("L") }
    func testSuperEightLoadScreenTitleAndLoadTextAtExtraLarge() throws { checkSuperEightTitleAndLoad("XL") }
    func testSuperEightLoadScreenTitleAndLoadTextAtExtraExtraLarge() throws { checkSuperEightTitleAndLoad("XXL") }
    func testSuperEightLoadScreenTitleAndLoadTextAtExtraExtraExtraLarge() throws { checkSuperEightTitleAndLoad("XXXL") }
    func testSuperEightLoadScreenTitleAndLoadTextAtAccessibilityMedium() throws { checkSuperEightTitleAndLoad("AccessibilityM") }
    func testSuperEightLoadScreenTitleAndLoadTextAtAccessibilityLarge() throws { checkSuperEightTitleAndLoad("AccessibilityL") }
    func testSuperEightLoadScreenTitleAndLoadTextAtAccessibilityExtraLarge() throws { checkSuperEightTitleAndLoad("AccessibilityXL") }
    func testSuperEightLoadScreenTitleAndLoadTextAtAccessibilityExtraExtraLarge() throws { checkSuperEightTitleAndLoad("AccessibilityXXL") }
    func testSuperEightLoadScreenTitleTextAtAccessibilityExtraExtraExtraLarge() throws {
        checkSuperEightTitleAndLoad("AccessibilityXXXL", targets: Self.superEightTitle)
    }
    func testSuperEightLoadScreenAccessTextAtAccessibilityExtraExtraExtraLarge() throws {
        checkSuperEightTitleAndLoad("AccessibilityXXXL", targets: Self.superEightAccess)
    }
    func testSuperEightLoadScreenActionsTextAtAccessibilityExtraExtraExtraLarge() throws {
        checkSuperEightTitleAndLoad("AccessibilityXXXL", targets: Self.superEightActions)
    }

    func testSixteenMillimeterLoadScreenTextAtExtraSmall() throws { checkSixteenMillimeter("XS") }
    func testSixteenMillimeterLoadScreenTextAtSmall() throws { checkSixteenMillimeter("S") }
    func testSixteenMillimeterLoadScreenTextAtMedium() throws { checkSixteenMillimeter("M") }
    func testSixteenMillimeterLoadScreenTextAtLarge() throws { checkSixteenMillimeter("L") }
    func testSixteenMillimeterLoadScreenTextAtExtraLarge() throws { checkSixteenMillimeter("XL") }
    func testSixteenMillimeterLoadScreenTextAtExtraExtraLarge() throws { checkSixteenMillimeter("XXL") }
    func testSixteenMillimeterLoadScreenTextAtExtraExtraExtraLarge() throws { checkSixteenMillimeter("XXXL") }
    func testSixteenMillimeterLoadScreenTextAtAccessibilityMedium() throws { checkSixteenMillimeter("AccessibilityM") }
    func testSixteenMillimeterLoadScreenTextAtAccessibilityLarge() throws { checkSixteenMillimeter("AccessibilityL") }
    func testSixteenMillimeterLoadScreenTextAtAccessibilityExtraLarge() throws { checkSixteenMillimeter("AccessibilityXL") }
    func testSixteenMillimeterLoadScreenTextAtAccessibilityExtraExtraLarge() throws { checkSixteenMillimeter("AccessibilityXXL") }
    func testSixteenMillimeterLoadScreenTextAtAccessibilityExtraExtraExtraLarge() throws { checkSixteenMillimeter("AccessibilityXXXL") }

    func testFilmStockLoadScreenTextAtExtraSmall() throws { checkFilmStockScreens("XS") }
    func testFilmStockLoadScreenTextAtSmall() throws { checkFilmStockScreens("S") }
    func testFilmStockLoadScreenTextAtMedium() throws { checkFilmStockScreens("M") }
    func testFilmStockLoadScreenTextAtLarge() throws { checkFilmStockScreens("L") }
    func testFilmStockLoadScreenTextAtExtraLarge() throws { checkFilmStockScreens("XL") }
    func testFilmStockLoadScreenTextAtExtraExtraLarge() throws { checkFilmStockScreens("XXL") }
    func testFilmStockLoadScreenTextAtExtraExtraExtraLarge() throws { checkFilmStockScreens("XXXL") }
    func testFilmStockLoadScreenTextAtAccessibilityMedium() throws { checkFilmStockScreens("AccessibilityM") }
    func testFilmStockLoadScreenTextAtAccessibilityLarge() throws { checkFilmStockScreens("AccessibilityL") }
    func testFilmStockLoadScreenTextAtAccessibilityExtraLarge() throws { checkFilmStockScreens("AccessibilityXL") }
    func testFilmStockLoadScreenTextAtAccessibilityExtraExtraLarge() throws { checkFilmStockScreens("AccessibilityXXL") }
    func testFilmStockLoadScreenTextAtAccessibilityExtraExtraExtraLarge() throws { checkFilmStockScreens("AccessibilityXXXL") }

    func testLowStorageWarningTextAtExtraSmall() throws { checkLowStorageWarning("XS") }
    func testLowStorageWarningTextAtSmall() throws { checkLowStorageWarning("S") }
    func testLowStorageWarningTextAtMedium() throws { checkLowStorageWarning("M") }
    func testLowStorageWarningTextAtLarge() throws { checkLowStorageWarning("L") }
    func testLowStorageWarningTextAtExtraLarge() throws { checkLowStorageWarning("XL") }
    func testLowStorageWarningTextAtExtraExtraLarge() throws { checkLowStorageWarning("XXL") }
    func testLowStorageWarningTextAtExtraExtraExtraLarge() throws { checkLowStorageWarning("XXXL") }
    func testLowStorageWarningTextAtAccessibilityMedium() throws { checkLowStorageWarning("AccessibilityM") }
    func testLowStorageWarningTextAtAccessibilityLarge() throws { checkLowStorageWarning("AccessibilityL") }
    func testLowStorageWarningTextAtAccessibilityExtraLarge() throws { checkLowStorageWarning("AccessibilityXL") }
    func testLowStorageWarningTextAtAccessibilityExtraExtraLarge() throws { checkLowStorageWarning("AccessibilityXXL") }
    func testLowStorageWarningTextAtAccessibilityExtraExtraExtraLarge() throws { checkLowStorageWarning("AccessibilityXXXL") }

    func testJournalAndCatalogTextAtExtraSmall() throws { checkJournalAndCatalog("XS") }
    func testJournalAndCatalogTextAtSmall() throws { checkJournalAndCatalog("S") }
    func testJournalAndCatalogTextAtMedium() throws { checkJournalAndCatalog("M") }
    func testJournalAndCatalogTextAtLarge() throws { checkJournalAndCatalog("L") }
    func testJournalAndCatalogTextAtExtraLarge() throws { checkJournalAndCatalog("XL") }
    func testJournalAndCatalogTextAtExtraExtraLarge() throws { checkJournalAndCatalog("XXL") }
    func testJournalAndCatalogTextAtExtraExtraExtraLarge() throws { checkJournalAndCatalog("XXXL") }
    func testJournalAndCatalogTextAtAccessibilityMedium() throws { checkJournalAndCatalog("AccessibilityM") }
    func testJournalAndCatalogTextAtAccessibilityLarge() throws { checkJournalAndCatalog("AccessibilityL") }
    func testJournalAndCatalogTextAtAccessibilityExtraLarge() throws { checkJournalAndCatalog("AccessibilityXL") }
    func testJournalAndCatalogTextAtAccessibilityExtraExtraLarge() throws { checkJournalAndCatalog("AccessibilityXXL") }
    func testJournalAndCatalogTextAtAccessibilityExtraExtraExtraLarge() throws { checkJournalAndCatalog("AccessibilityXXXL") }

    func testLandscapeSettingsTopTextAtExtraSmall() throws { checkLandscapeSettings("XS", fromEnd: false) }
    func testLandscapeSettingsTopTextAtSmall() throws { checkLandscapeSettings("S", fromEnd: false) }
    func testLandscapeSettingsTopTextAtMedium() throws { checkLandscapeSettings("M", fromEnd: false) }
    func testLandscapeSettingsTopTextAtLarge() throws { checkLandscapeSettings("L", fromEnd: false) }
    func testLandscapeSettingsTopTextAtExtraLarge() throws { checkLandscapeSettings("XL", fromEnd: false) }
    func testLandscapeSettingsTopTextAtExtraExtraLarge() throws { checkLandscapeSettings("XXL", fromEnd: false) }
    func testLandscapeSettingsTopTextAtExtraExtraExtraLarge() throws { checkLandscapeSettings("XXXL", fromEnd: false) }
    func testLandscapeSettingsTopTextAtAccessibilityMedium() throws { checkLandscapeSettings("AccessibilityM", fromEnd: false) }
    func testLandscapeSettingsTopTextAtAccessibilityLarge() throws { checkLandscapeSettings("AccessibilityL", fromEnd: false) }
    func testLandscapeSettingsTopTextAtAccessibilityExtraLarge() throws { checkLandscapeSettings("AccessibilityXL", fromEnd: false) }
    func testLandscapeSettingsTopTextAtAccessibilityExtraExtraLarge() throws { checkLandscapeSettings("AccessibilityXXL", fromEnd: false) }
    func testLandscapeSettingsTopTextAtAccessibilityExtraExtraExtraLarge() throws { checkLandscapeSettings("AccessibilityXXXL", fromEnd: false) }

    func testLandscapeSettingsBottomTextAtExtraSmall() throws { checkLandscapeSettings("XS", fromEnd: true) }
    func testLandscapeSettingsBottomTextAtSmall() throws { checkLandscapeSettings("S", fromEnd: true) }
    func testLandscapeSettingsBottomTextAtMedium() throws { checkLandscapeSettings("M", fromEnd: true) }
    func testLandscapeSettingsBottomTextAtLarge() throws { checkLandscapeSettings("L", fromEnd: true) }
    func testLandscapeSettingsBottomTextAtExtraLarge() throws { checkLandscapeSettings("XL", fromEnd: true) }
    func testLandscapeSettingsBottomTextAtExtraExtraLarge() throws { checkLandscapeSettings("XXL", fromEnd: true) }
    func testLandscapeSettingsBottomTextAtExtraExtraExtraLarge() throws { checkLandscapeSettings("XXXL", fromEnd: true) }
    func testLandscapeSettingsBottomTextAtAccessibilityMedium() throws { checkLandscapeSettings("AccessibilityM", fromEnd: true) }
    func testLandscapeSettingsBottomTextAtAccessibilityLarge() throws { checkLandscapeSettings("AccessibilityL", fromEnd: true) }
    func testLandscapeSettingsBottomTextAtAccessibilityExtraLarge() throws { checkLandscapeSettings("AccessibilityXL", fromEnd: true) }
    func testLandscapeSettingsBottomTextAtAccessibilityExtraExtraLarge() throws { checkLandscapeSettings("AccessibilityXXL", fromEnd: true) }
    func testLandscapeSettingsBottomTextAtAccessibilityExtraExtraExtraLarge() throws { checkLandscapeSettings("AccessibilityXXXL", fromEnd: true) }

    func testIntroductionTextAtExtraSmall() throws { checkIntroduction("XS") }
    func testIntroductionTextAtSmall() throws { checkIntroduction("S") }
    func testIntroductionTextAtMedium() throws { checkIntroduction("M") }
    func testIntroductionTextAtLarge() throws { checkIntroduction("L") }
    func testIntroductionTextAtExtraLarge() throws { checkIntroduction("XL") }
    func testIntroductionTextAtExtraExtraLarge() throws { checkIntroduction("XXL") }
    func testIntroductionTextAtExtraExtraExtraLarge() throws { checkIntroduction("XXXL") }
    func testIntroductionTextAtAccessibilityMedium() throws { checkIntroduction("AccessibilityM") }
    func testIntroductionTextAtAccessibilityLarge() throws { checkIntroduction("AccessibilityL") }
    func testIntroductionTextAtAccessibilityExtraLarge() throws { checkIntroduction("AccessibilityXL") }
    func testIntroductionTextAtAccessibilityExtraExtraLarge() throws { checkIntroduction("AccessibilityXXL") }
    func testIntroductionTextAtAccessibilityExtraExtraExtraLarge() throws { checkIntroduction("AccessibilityXXXL") }

    /// The introduction's five screens (PRD 2.1 FR-02): every word and button comes whole between the screen's edges and
    /// its bars, scrolling where it has to, and reads to its last word as drawn.
    private func checkIntroduction(_ category: String) {
        let app = launchFirst(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(category)"])
        let accessibility = Self.sizes.firstIndex(of: category)! >= Self.sizes.firstIndex(of: "AccessibilityM")!
        func read(_ words: [String], action: String, pinned: Bool, _ screen: String) {
            // The step fades in.
            XCTAssertTrue(app.staticTexts[words[0]].exists(within: 15), "\(screen) \(category) shows")
            Thread.sleep(forTimeInterval: 0.6)
            attach(XCUIScreen.main.uprightScreenshot(), "\(category) introduction \(screen)")
            let button = app.buttons[action]
            // Over the top bar's way out, where the step has one, and over the action that stays on the home area.
            let leave = app.buttons["introduction-leave"]
            let top = leave.exists ? leave.frame.maxY : 50
            for text in words.map({ app.staticTexts[$0].firstMatch }) + (action.isEmpty ? [] : [button]) {
                let bottom = pinned && text != button ? button.frame.minY : app.frame.maxY
                // Nothing is tapped before the opening step scrolls, so its first drag is the launch's first touch.
                scrollUp(app, by: 100, holding: screen == "opening" ? launchDragHold : 0.3) {
                    text.frame.maxY <= bottom && text.isHittable
                }
                let frame = text.frame, name = "\(text.label) on \(screen) at \(category)"
                XCTAssertLessThanOrEqual(frame.maxY, bottom, name)
                XCTAssertGreaterThanOrEqual(frame.minX, 0, name)
                XCTAssertLessThanOrEqual(frame.maxX, app.frame.maxX, name)
                // The shutter is drawn, not worded.
                if text.label == "Take the practice picture" { continue }
                XCTAssertGreaterThanOrEqual(frame.minY, top, name)
                let drawn = readText(in: XCUIScreen.main.uprightScreenshot(), frame.insetBy(dx: -4, dy: -2), window: app.frame)
                // Vision reads a letter for another now and then ("off." as "oft."), and a button's icon as a
                // mark of its own, so the words are counted, and the last one's letters, which a line cut short has fewer of.
                let shown = drawn.split(whereSeparator: \.isWhitespace).filter { $0.contains { $0.isLetter || $0.isNumber } }
                let expected = text.label.split(whereSeparator: \.isWhitespace)
                XCTAssertTrue(shown.count == expected.count && shown.last?.count == expected.last?.count && !drawn.contains("…")
                              && !drawn.contains("..."), "\(name), read as \"\(drawn)\"")
            }
            if accessibility { attach(XCUIScreen.main.uprightScreenshot(), "\(category) introduction \(screen) end") }
            if !action.isEmpty { button.tap() }
        }
        read(["Your journal begins here.", "Take one practice picture.\nIt develops in 6 seconds."], action: "introduction-begin",
             pinned: !accessibility, "opening")
        read(["Every exposure is intentional.", "A sample scene. Your camera is off."], action: "introduction-shutter", pinned: true,
             "practice")
        read(["Your picture is sealed", "You cannot see it yet. A real Film stays sealed until you finish it and develop it."],
             action: "introduction-develop", pinned: !accessibility, "sealed")
        read(["Developing"], action: "", pinned: false, "developing")
        XCTAssertTrue(app.images["introduction-print"].waitForExistence(timeout: 20), "The print \(category)")
        read(["6×6 in color", "Natural, warm color, very fine grain and gentle contrast", "The same picture on every Camera"],
             action: "introduction-choose", pinned: !accessibility, "print")
        XCTAssertTrue(app.navigationBars["Choose a Camera"].exists(within: 10), "Catalog \(category)")
    }

    /// Super 8's description and orientation rows are measured in one case; its title and access rows are separate so
    /// the longest copy at accessibility sizes stays inside the three-minute per-test allowance.
    private func check(_ category: String) {
        var rows: [String] = []
        let app = launch(category)
        openCameraCatalog(app)
        openLoadScreen("super8HomeMovie", titled: "Super 8", app, category)
        rows += record(measure(app, Self.superEight, category, below: "Super 8"))
        app.terminate()
        finish(category, rows, Self.superEight)
    }

    private func checkSuperEightTitleAndLoad(_ category: String) {
        checkSuperEightTitleAndLoad(category, targets: Self.superEightTitleAndLoad)
    }

    private func checkSuperEightTitleAndLoad(_ category: String, targets: [Target]) {
        var rows: [String] = []
        let app = launch(category)
        openCameraCatalog(app)
        openLoadScreen("super8HomeMovie", titled: "Super 8", app, category)
        rows += record(measure(app, targets, category, below: "Super 8"))
        app.terminate()
        finish(category, rows, targets)
    }

    private func checkSixteenMillimeter(_ category: String) {
        var rows: [String] = []
        let app = launch(category)
        openCameraCatalog(app)
        openLoadScreen("cinema16mm", titled: "16mm", app, category)
        rows += record(measure(app, Self.sixteenMillimeter, category, below: "16mm"))
        app.terminate()
        finish(category, rows, Self.sixteenMillimeter)
    }

    /// The 6×6 Load screen, and the 16mm Load screen's look line with Black and white chosen, in tests of their own so
    /// the Super 8 and 16mm tests stay inside the per-test time allowance.
    private func checkFilmStockScreens(_ category: String) {
        var rows: [String] = []
        let app = launch(category)
        openCameraCatalog(app)
        openLoadScreen("mediumFormat6x6", titled: "6×6", app, category)
        rows += record(measure(app, Self.sixBySix, category, below: "6×6"))
        goBack(app, from: "6×6", to: "Choose a Camera")

        openLoadScreen("cinema16mm", titled: "16mm", app, category)
        let blackAndWhite = app.buttons["Black and white"]
        tapWhole(app, blackAndWhite)
        XCTAssertTrue(blackAndWhite.isSelected, "Black and white \(category)")
        // Back to the top, so the line is measured scrolling down to it as every other line is. The loop stops asking
        // once the line shows, where a `where` clause goes on asking on every remaining pass.
        let capacity = app.staticTexts["Capacity, 2 minutes 47 seconds of film"]
        for _ in 0..<8 {
            if capacity.isHittable { break }
            drag(app, by: 300)
        }
        Thread.sleep(forTimeInterval: 0.5)
        rows += record(measure(app, Self.sixteenMillimeterBlackAndWhite, category, below: "16mm"))
        app.terminate()
        finish(category, rows, Self.sixBySix + Self.sixteenMillimeterBlackAndWhite)
    }

    /// The Disposable Load screen with the free-space reading set just under 2 GB, in tests of their own so the other
    /// Load screen tests measure the screen as it is with room.
    private func checkLowStorageWarning(_ category: String) {
        let app = launch(category, arguments: ["-ImmersiaDebugFreeSpace", "1999999999"])
        openCameraCatalog(app)
        openLoadScreen("disposable1990s", titled: "Disposable", app, category)
        let rows = record(measure(app, Self.lowStorage, category, below: "Disposable"))
        app.terminate()
        finish(category, rows, Self.lowStorage)
    }

    private func checkJournalAndCatalog(_ category: String) {
        var rows: [String] = []
        let app = launch(category, onEmptyJournal: true)
        checkTitleWords("Film Journal", app, category)
        rows += record(measure(app, Self.journal, category, below: "Film Journal"))
        openCameraCatalog(app)
        XCTAssertTrue(app.navigationBars["Choose a Camera"].exists(within: 5), "Catalog \(category)")
        // Let the sheet finish rising, so the first rows are measured where they rest.
        Thread.sleep(forTimeInterval: 1)
        checkTitleWords("Choose a Camera", app, category)
        if Self.sizes.firstIndex(of: category)! < Self.sizes.firstIndex(of: "XXL")! { checkDialWords(app, category) }
        checkCameraTapAreas(app, category)
        rows += record(measure(app, Self.catalog, category, below: "Choose a Camera"))
        app.terminate()
        finish(category, rows, Self.journal + Self.catalog)
    }

    /// Each of the five Cameras is at least 44 points to tap and none lies over another, on the dial, whose tap areas grow
    /// downward with their words, and in the column (the drawn Cameras' approved plan, 2026-12-24).
    private func checkCameraTapAreas(_ app: XCUIApplication, _ category: String) {
        var areas: [(id: String, frame: CGRect)] = []
        func visit(_ element: XCUIElementSnapshot) {
            if element.elementType == .button && element.identifier.hasPrefix("camera-") {
                areas.append((element.identifier, element.frame))
            }
            element.children.forEach(visit)
        }
        do { visit(try app.snapshot()) } catch { XCTFail("Catalog \(category): \(error)") }
        XCTAssertEqual(Set(areas.map(\.id)).count, 5, "The five Cameras, \(category)")
        for (index, area) in areas.enumerated() {
            XCTAssertGreaterThanOrEqual(min(area.frame.width, area.frame.height), 44, "\(area.id) \(category)")
            for other in areas[(index + 1)...] {
                XCTAssertFalse(area.frame.insetBy(dx: 0.5, dy: 0.5).intersects(other.frame),
                               "\(area.id) \(area.frame) and \(other.id) \(other.frame) overlap, \(category)")
            }
        }
    }

    /// The dial's capacity lines (B01, the sizes below XXL) read whole as drawn, never cut short with an ellipsis: their
    /// accessibility labels and ink stay whole either way, so the text drawn on the screen is read back.
    private func checkDialWords(_ app: XCUIApplication, _ category: String) {
        let shown = ["27 exposures": "27 exposures", "10 exposures": "10 exposures", "12 exposures": "12 exposures",
                     "3 minutes 20 seconds of film": "3:20 of film", "2 minutes 47 seconds of film": "2:47 of film"]
        let shot = XCUIScreen.main.uprightScreenshot()
        attach(shot, "\(category) \(Self.appearance) dial")
        for (label, words) in shown {
            let line = app.staticTexts[label].firstMatch
            XCTAssertTrue(line.exists, "\(words) \(category) is on the dial")
            let read = readText(in: shot, line.frame.insetBy(dx: -6, dy: -3), window: app.frame)
            XCTAssertTrue(readsWhole(read, words), "\(words) \(category) reads whole on the dial, read as \"\(read)\"")
        }
    }

    /// A screen's title reads whole as drawn in its navigation bar, never cut short with an ellipsis beside the bar's
    /// buttons: its accessibility label stays whole either way, so the text drawn on the screen is read back.
    private func checkTitleWords(_ title: String, _ app: XCUIApplication, _ category: String) {
        let bar = app.navigationBars[title]
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "\(title) \(category) has its bar")
        let shot = XCUIScreen.main.uprightScreenshot()
        attach(shot, "\(category) \(Self.appearance) \(title) title")
        let label = bar.staticTexts[title].firstMatch
        XCTAssertTrue(label.exists, "\(title) \(category) is in its bar")
        XCTAssertEqual(readText(in: shot, label.frame.insetBy(dx: -8, dy: -4), window: app.frame), title,
                       "\(title) \(category) reads whole in its bar")
    }

    /// Whether text read back from the screen is `words` drawn whole: every letter after the number, the number's place
    /// taken, and no ellipsis. Vision can misread a small digit (CI read the dial's "27 exposures" at XS as "21
    /// exposures") and lose the narrow space between two words (CI read "2:47 of film" as "2:47 offilm"; the same picture
    /// reads either way with a few pixels more around it), and neither says the line was cut short, so digits and spaces
    /// are not compared.
    private func readsWhole(_ read: String, _ words: String) -> Bool {
        let shown = read.filter { $0 != " " }, letters = words.split(separator: " ").dropFirst().joined()
        return !read.contains("…") && !read.contains("...") && shown.count > letters.count && shown.hasSuffix(letters)
    }

    /// The text Vision reads in an area of a screenshot, its lines joined by spaces.
    private func readText(in screenshot: UIImage, _ frame: CGRect, window: CGRect) -> String {
        guard let full = screenshot.cgImage else { return "" }
        let scale = CGFloat(full.width) / window.width
        let crop = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale,
                          height: frame.height * scale).integral
        guard let image = full.cropping(to: crop) else { return "" }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    }

    /// Settings in landscape, where the audit checks it at the largest size. Some paragraphs are taller than the
    /// landscape screen there, so each edge of an element is checked in a pose where that edge is on screen. The top
    /// half is measured scrolling down from the top, and the bottom half scrolling up from the end, which swipes
    /// reach quickly because the list stops there. Only the bottom half waits for the Trial status first: the Trial
    /// error it adds is in the Films section, below every row of the top half.
    private func checkLandscapeSettings(_ category: String, fromEnd: Bool) {
        let targets = fromEnd ? Self.settingsBottom : Self.settingsTop
        let app = launch(category)
        defer { XCUIDevice.shared.orientation = .portrait }
        if fromEnd {
            openCameraCatalog(app)
            chooseCamera("disposable1990s", app)
            waitForTrialStatus(app)
            goBack(app, from: "Disposable", to: "Choose a Camera")
            app.buttons["Cancel"].tap()
        }
        app.buttons["Settings"].tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.navigationBars["Settings"].exists(within: 5), "Settings \(category)")
        let settled = NSPredicate { _, _ in app.windows.firstMatch.frame.width > app.windows.firstMatch.frame.height }
        // An expectation first asks about a second after it starts, so a window that has already turned is not waited for.
        if !settled.evaluate(with: nil) {
            wait(for: [XCTNSPredicateExpectation(predicate: settled, object: nil)], timeout: 10)
        }
        Thread.sleep(forTimeInterval: 1)
        if fromEnd {
            // Flicks that coast reach the end quickly; `swipeUp()` did not scroll this list in landscape.
            let version = app.staticTexts["Immersia 1.0"]
            func toTheEnd() {
                for _ in 0..<20 {
                    if version.exists && version.frame.maxY <= app.frame.maxY - 34 { break }
                    let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.8))
                    start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -300)),
                                withVelocity: .fast, thenHoldForDuration: 0)
                }
            }
            // The Films rows open in place to their full words (A04), which are measured with the rows.
            toTheEnd()
            // Each row is tapped once it is whole below the navigation bar, where a tap opens it.
            let bar = app.navigationBars["Settings"]
            // The loop stops asking once the row is whole: a `where` clause goes on asking on every remaining pass, a
            // fifth of the largest size's test on CI (Evidence/NativeApp/ui-text-margin-097.md).
            for row in ["settings-Saving to Photos", "settings-Storage and backup", "settings-Trial"] {
                let button = app.buttons[row]
                for _ in 0..<16 {
                    if button.isHittable && button.frame.minY >= bar.frame.maxY + 4 && button.frame.maxY <= app.frame.maxY - 34 {
                        break
                    }
                    drag(app, by: button.exists && button.frame.minY > app.frame.midY ? -120 : 120, landscape: true)
                }
                button.tap()
            }
            toTheEnd()
        }
        let rows = record(measure(app, targets, category, below: "Settings", upward: fromEnd))
        app.terminate()
        finish(category, rows, targets)
    }

    /// Launches at the text size in portrait, whatever orientation an earlier test that ran out of time left, and on
    /// an empty Journal for a test that measures it, whatever Film an earlier test that ran out of time left.
    private func launch(_ category: String, arguments: [String] = [], onEmptyJournal: Bool = false) -> XCUIApplication {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication.shippingGate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(category)"] + arguments
        if onEmptyJournal {
            launchWithEmptyJournal(app)
        } else {
            app.launch()
            XCTAssertTrue(app.buttons["start-film"].exists(within: 10))
        }
        return app
    }

    /// Chooses the Camera on the open catalog and waits until its Load screen has finished coming in, so the first rows
    /// are measured where they rest rather than mid-transition. Choose leaves the accessibility tree only once the push
    /// has ended (Evidence/NativeApp/push-audit-055.md), so its absence says the push is over, where a fixed sleep would
    /// only guess; the tap, which waits for the app to be idle, usually leaves it gone already
    /// (Evidence/NativeApp/ui-text-margin-097.md).
    private func openLoadScreen(_ id: String, titled title: String, _ app: XCUIApplication, _ category: String) {
        chooseCamera(id, app)
        XCTAssertTrue(app.navigationBars[title].exists(within: 5), "\(title) \(category)")
        XCTAssertTrue(app.buttons["choose-camera"].isGone(within: 5), "The push to \(title) \(category) ended")
    }

    /// Waits until the app has read this iPhone's Trial status, which it does after launch. Settings shows no sign
    /// meanwhile and adds the Trial error that an unsigned build shows only afterwards, so the status is read where
    /// a Load screen shows it, as "Checking Trial status" until then.
    private func waitForTrialStatus(_ app: XCUIApplication) {
        let line = app.staticTexts["load-entitlement"]
        // At the larger sizes the line starts below the screen, and the lazy list adds it only once shown.
        for _ in 0..<10 {
            if line.exists { break }
            app.swipeUp()
        }
        if line.exists && line.label != "Checking Trial status" { return }
        let settled = NSPredicate(format: "exists == true AND label != %@", "Checking Trial status")
        wait(for: [XCTNSPredicateExpectation(predicate: settled, object: line)], timeout: 30)
    }

    private func record(_ results: [((name: String, variant: String), Sample)]) -> [String] {
        results.map { tag, sample in
            Self.measured[tag.name, default: [:]][tag.variant] = sample
            return "\(tag.variant) \(tag.name) frame=\(sample.frame) ink=\(sample.ink) navigation=\(sample.navigation)"
        }
    }

    private func finish(_ category: String, _ rows: [String], _ targets: [Target]) {
        let summary = XCTAttachment(string: rows.joined(separator: "\n"))
        summary.name = "measurements"
        summary.lifetime = .keepAlways
        add(summary)

        // Every text style grows at each step from L up, by at least 6.3 percent in measured text height here, so a
        // 4 percent minimum also catches text clipped by a container, whose visible slice gains only a pixel or two.
        // Below L, Apple's Dynamic Type table keeps some styles at one size (footnote is 12 points at XS, S and M),
        // so there the text must only never shrink. Where the frame height is unchanged, 1 px less is allowed, in case
        // the text's position on the pixel grid moves an edge row (decision `raster-rules`); measured from the frames'
        // exact edges, the catalog capacities are 24 px and the Settings testing note 76 px at XS, S and M, in light
        // and dark. A shorter frame, or any larger loss, still fails.
        let index = Self.sizes.firstIndex(of: category)!
        let neighbors = [index - 1, index + 1].filter { Self.sizes.indices.contains($0) }
        for neighbor in neighbors {
            let (smaller, larger) = (Self.sizes[min(index, neighbor)], Self.sizes[max(index, neighbor)])
            for target in targets {
                guard let from = Self.measured[target.name]?["\(smaller) \(Self.appearance)"],
                      let to = Self.measured[target.name]?["\(larger) \(Self.appearance)"] else { continue }
                if Self.sizes.firstIndex(of: smaller)! >= Self.sizes.firstIndex(of: "L")! {
                    XCTAssertGreaterThanOrEqual(to.ink * 100, from.ink * 104,
                                                "\(target.name) text grows from \(smaller) (\(from.ink) px) to \(larger) (\(to.ink) px)")
                } else {
                    let sameSize = abs(to.frame.height - from.frame.height) < 0.001
                    XCTAssertGreaterThanOrEqual(to.ink + (sameSize ? 1 : 0), from.ink,
                                                "\(target.name) text never shrinks from \(smaller) (\(from.ink) px) to \(larger) (\(to.ink) px)")
                }
                // Frames are compared in layout points, which differ only by floating-point rounding at one size.
                XCTAssertGreaterThanOrEqual(to.frame.height, from.frame.height - 0.001,
                                            "\(target.name) frame keeps growing from \(smaller) to \(larger)")
            }
        }
    }

    /// Scrolls the screen down, or up from its end, in held drags, between the named navigation bar and the home
    /// indicator. An element's top edge is checked once it is on screen with the text below it, and its bottom edge
    /// once that is on screen with the text above it; an element that fits is checked in one pose. Each drag is
    /// short enough that every edge reaches such a pose, and a drag that carries an edge past the window before it is
    /// checked is undone. Each edge keeps the text's distance from the frame's exact edge in pixels, so the text height
    /// is the frame's height less those two, from one pose or two. Text that comes within half a pixel of an edge, or of
    /// the line below a Camera name, is clipped.
    private func measure(_ app: XCUIApplication, _ targets: [Target], _ category: String,
                         below bar: String, upward: Bool = false) -> [((name: String, variant: String), Sample)] {
        let tag = "\(category) \(Self.appearance)"
        var tops: [String: CGFloat] = [:], bottoms: [String: CGFloat] = [:], frames: [String: CGRect] = [:], seen: Set<String> = []
        var results: [((name: String, variant: String), Sample)] = []
        var navigation: CGFloat = 0
        func pending(_ root: XCUIElementSnapshot) -> Target? {
            targets.first { $0.unsettled != nil && $0.find(in: root)?.label == $0.unsettled }
        }
        // The edge the text must stay clear of at the bottom: its frame, or the line below it once that is listed.
        func bottomEdge(of target: Target, _ frame: CGRect, in root: XCUIElementSnapshot) -> CGFloat? {
            guard let label = target.clearance else { return frame.maxY }
            return Target(name: "", type: .staticText, label: label).find(in: root)?.frame.minY
        }
        for _ in 0..<60 {
            guard var root = try? app.snapshot() else { continue }
            for _ in 0..<60 where pending(root) != nil {
                Thread.sleep(forTimeInterval: 0.5)
                if let next = try? app.snapshot() { root = next }
            }
            if let target = pending(root) { XCTFail("\(target.name) \(category) still reads \(target.unsettled!)") }
            let window = root.frame
            navigation = Target(name: "", type: .navigationBar, identifier: bar).find(in: root)?.frame.maxY ?? window.minY
            // At the top the bar's edge and the first row meet at the same point, give or take rounding.
            let (top, bottom) = (navigation - 1, window.maxY - 34)
            // An edge is checked with at least this much of its element, more than the space between a frame's edge
            // and its text at the largest size (about 25 pt above a section header).
            let context = min(50, (bottom - top) / 3)
            var due: [(Target, CGRect, floor: CGFloat, edges: (top: Bool, bottom: Bool))] = []
            for target in targets where results.allSatisfy({ $0.0.name != target.name }) {
                guard let frame = target.textFrame(in: root), !frame.isEmpty else { continue }
                seen.insert(target.name)
                if let minimum = target.minimumHeight, let element = target.find(in: root) {
                    XCTAssertGreaterThanOrEqual(element.frame.height, minimum, "\(target.name) \(tag) frame is at least \(Int(minimum)) points tall")
                }
                let needed = min(frame.height, context)
                let floor = bottomEdge(of: target, frame, in: root)
                let checkTop = tops[target.name] == nil && frame.minY >= top && min(frame.maxY, bottom) - frame.minY >= needed
                let checkBottom = bottoms[target.name] == nil && floor.map { $0 <= bottom && $0 - max(frame.minY, top) >= needed } ?? false
                if checkTop || checkBottom { due.append((target, frame, floor ?? frame.maxY, (checkTop, checkBottom))) }
            }
            if !due.isEmpty {
                let shot = XCUIScreen.main.uprightScreenshot()
                for (target, frame, floor, edges) in due {
                    XCTAssertGreaterThanOrEqual(frame.minX, window.minX, "\(target.name) \(tag) starts on screen")
                    XCTAssertLessThanOrEqual(frame.maxX, window.maxX, "\(target.name) \(tag) ends on screen")
                    if let previous = frames[target.name] {
                        XCTAssertEqual(previous.height, frame.height, accuracy: 0.5, "\(target.name) \(tag) keeps its height while scrolled")
                    }
                    frames[target.name] = frame
                    let visible = CGRect(x: frame.minX, y: max(frame.minY, top), width: frame.width,
                                         height: min(frame.maxY, bottom) - max(frame.minY, top))
                    let ink = inkExtent(shot, visible, in: window, tinted: target.tinted)
                    XCTAssertLessThanOrEqual(ink.top, ink.bottom, "\(target.name) \(tag) text is found in its frame")
                    if edges.top {
                        let inset = CGFloat(ink.origin + ink.top) - frame.minY * shot.scale
                        XCTAssertGreaterThanOrEqual(inset, 0.5, "\(target.name) \(tag) text is not clipped at the top")
                        tops[target.name] = inset
                    }
                    if edges.bottom {
                        let above = target.clearance == nil ? ink : inkExtent(
                            shot, CGRect(x: frame.minX, y: visible.minY, width: frame.width, height: floor - visible.minY),
                            in: window, tinted: target.tinted)
                        let end = CGFloat(above.origin + above.bottom + 1)
                        XCTAssertGreaterThanOrEqual(floor * shot.scale - end, 0.5, "\(target.name) \(tag) text is not clipped at the bottom")
                        // How far the text ends above the frame's bottom; negative where a descender reaches past it.
                        bottoms[target.name] = frame.maxY * shot.scale - end
                    }
                    if let inset = tops[target.name], let outset = bottoms[target.name] {
                        let height = Int((frame.height * shot.scale - inset - outset).rounded())
                        results.append(((target.name, tag), Sample(frame: frame, ink: height, navigation: navigation)))
                    }
                }
                attach(shot, "\(tag) \(due.map(\.0.name).joined(separator: ", "))")
            }
            // Optional text appears above the last required element when it is shown at all.
            if targets.allSatisfy({ target in
                results.contains { $0.0.name == target.name } || (target.optional && !seen.contains(target.name))
            }) { break }
            let step = min(380, bottom - top - context)
            // A drag can carry the list further than its own length. On a loaded CI runner (run 38473025368) one drag
            // of 262 points carried landscape Settings about 330, so the top edge of "Trial record" went from the
            // window's bottom, too little of it shown to check, to under the navigation bar, and every later drag moved
            // further from it until the test ran out of time. An edge that has passed the window unchecked is dragged
            // back toward the window's middle, at most a step at a time.
            let missed = targets.lazy.filter { target in results.allSatisfy { $0.0.name != target.name } }
                .compactMap { target -> CGFloat? in
                    guard let frame = target.textFrame(in: root), !frame.isEmpty else { return nil }
                    let needed = min(frame.height, context)
                    if tops[target.name] == nil, upward ? frame.minY > bottom - needed : frame.minY < top { return frame.minY }
                    if bottoms[target.name] == nil, let floor = bottomEdge(of: target, frame, in: root),
                       upward ? floor > bottom : floor < top + needed { return floor }
                    return nil
                }.first
            let distance = missed.map { max(-step, min(step, (top + bottom) / 2 - $0)) } ?? (upward ? step : -step)
            let leaving = ["Subscription", "Show the introduction again"]
                .compactMap { Target(name: "", type: .button, label: $0).find(in: root)?.frame }
            drag(app, by: distance, landscape: window.width > window.height, clearOf: leaving, within: top ... bottom)
        }
        for target in targets where !results.contains(where: { $0.0.name == target.name }) {
            if target.optional && !seen.contains(target.name) { continue }
            XCTFail("\(target.name) \(category) was never checked at both edges below the navigation bar")
        }
        return results
    }

    /// A slow drag that ends held, so the list does not coast; negative distances scroll toward the end, from 70 percent
    /// of the height, and positive ones toward the start, from 25 percent. It runs
    /// in the left margin, outside the rows' controls and away from the scroll indicator: on the right edge a drag
    /// that starts while the indicator still shows from the previous one grabs it and scrubs the list back toward
    /// its start (Evidence/NativeApp/scroll-indicator-drag-053.md). In landscape the margin includes the safe area
    /// beside the Dynamic Island, where a drag 17 pt from the edge did not scroll, so it starts 44 pt in.
    ///
    /// In landscape that margin holds Settings' full-width rows. The list follows the finger, so a drag that began on a row
    /// lifts on it, and on iOS 27.2 one begun on Subscription opened it. A drag that would begin on one of `rows`, which
    /// leave Settings, begins in the space below it instead, or above it where that space is off the list, and is
    /// shortened to end within `list`: one that ended 4 points from the screen's bottom edge did not scroll.
    private func drag(_ app: XCUIApplication, by distance: CGFloat, landscape: Bool = false, clearOf rows: [CGRect] = [],
                      within list: ClosedRange<CGFloat> = -.infinity ... .infinity) {
        let (dx, dy) = (landscape ? 0.05 : 0.02, distance < 0 ? 0.7 : 0.25)
        var start = app.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: dy))
        var distance = distance
        if !rows.isEmpty {
            // Not `start.screenPoint`, which stays in portrait coordinates while the interface is landscape.
            let window = app.frame
            let point = CGPoint(x: window.width * dx, y: window.height * dy)
            if let row = rows.first(where: { $0.contains(point) }) {
                let y = row.maxY + 6 < list.upperBound ? row.maxY + 6 : row.minY - 6
                start = start.withOffset(CGVector(dx: 0, dy: y - point.y))
                distance = max(list.lowerBound - y, min(list.upperBound - y, distance))
            }
        }
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)),
                    withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    /// Rows of an element's area in a screen screenshot that hold text: pixels far from the area's most common
    /// color, and unless the text is tinted, neutral ones only. They count from the first row of the area's crop,
    /// which `CGRect.integral` widens to whole pixels; `origin` is that row in the screenshot.
    private func inkExtent(_ screenshot: UIImage, _ frame: CGRect, in window: CGRect,
                           tinted: Bool) -> (top: Int, bottom: Int, origin: Int) {
        guard let full = screenshot.cgImage else { return (0, 0, 0) }
        let scale = CGFloat(full.width) / window.width
        let crop = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale).integral
        guard let image = full.cropping(to: crop) else { return (0, 0, Int(crop.minY)) }
        let width = image.width, height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return (0, 0, Int(crop.minY)) }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        // The pixels are read through buffer pointers in `while` loops: test code builds unoptimized, where an array
        // subscript and a `stride` each cost calls of their own, and the same answer took three times as long
        // (Evidence/NativeApp/ui-text-margin-097.md).
        return data.withUnsafeBufferPointer { pixels in
            // Colors in 8-level steps per channel, so antialiasing does not split the background. A flat table, since a
            // landscape paragraph's area holds about two million pixels.
            var counts = [Int](repeating: 0, count: 32 * 32 * 32)
            counts.withUnsafeMutableBufferPointer { counts in
                var i = 0
                while i < pixels.count {
                    counts[Int(pixels[i] / 8) * 1024 + Int(pixels[i + 1] / 8) * 32 + Int(pixels[i + 2] / 8)] += 1
                    i += 4
                }
            }
            let mode = counts.indices.max { counts[$0] < counts[$1] }!
            let background = (mode / 1024 * 8 + 4, mode / 32 % 32 * 8 + 4, mode % 32 * 8 + 4)
            var top = height, bottom = -1
            for y in 0..<height {
                var i = y * width * 4
                while i < (y + 1) * width * 4 {
                    let (r, g, b) = (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
                    let distance = abs(r - background.0) + abs(g - background.1) + abs(b - background.2)
                    // Text is antialiased in gray steps; a tinted icon's pale edges differ across channels.
                    let neutral = max(r, g, b) - min(r, g, b) < 12
                    if distance > 200, tinted || neutral { top = min(top, y); bottom = max(bottom, y); break }
                    i += 4
                }
            }
            return (top, bottom, Int(crop.minY))
        }
    }

    private func attach(_ screenshot: UIImage, _ name: String) {
        let attachment = XCTAttachment(image: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

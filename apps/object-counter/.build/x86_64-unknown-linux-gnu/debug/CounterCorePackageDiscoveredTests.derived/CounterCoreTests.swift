import XCTest
@testable import CounterCoreTests

fileprivate extension CountSheetTests {
    @available(*, deprecated, message: "Not actually deprecated. Marked as deprecated to allow inclusion of deprecated tests (which test deprecated functionality) without warnings")
    static nonisolated(unsafe) let __allTests__CountSheetTests = [
        ("testConfirmAndRemoveAllUncertain", testConfirmAndRemoveAllUncertain),
        ("testNumbersFollowReadingOrder", testNumbersFollowReadingOrder),
        ("testRemovingManualDotUndoesAddition", testRemovingManualDotUndoesAddition),
        ("testTapOnDotRemovesIt", testTapOnDotRemovesIt),
        ("testTapOnEmptyAddsManualDotAndKeepsReadingOrder", testTapOnEmptyAddsManualDotAndKeepsReadingOrder)
    ]
}

fileprivate extension DetectionAccuracyTests {
    @available(*, deprecated, message: "Not actually deprecated. Marked as deprecated to allow inclusion of deprecated tests (which test deprecated functionality) without warnings")
    static nonisolated(unsafe) let __allTests__DetectionAccuracyTests = [
        ("testDenseHexRebarBundleIsCountedAccurately", testDenseHexRebarBundleIsCountedAccurately),
        ("testDetectionsAreInReadingOrder", testDetectionsAreInReadingOrder),
        ("testDifferentColourItemsAreRejected", testDifferentColourItemsAreRejected),
        ("testDifferentSizedDistractorsAreRejected", testDifferentSizedDistractorsAreRejected),
        ("testExtraCandidatesAreScoredAndDeduplicated", testExtraCandidatesAreScoredAndDeduplicated),
        ("testHollowPipeBundle", testHollowPipeBundle),
        ("testLargeImageIsDownscaledAndStillAccurate", testLargeImageIsDownscaledAndStillAccurate),
        ("testNoisyAndUnevenlyLitBundle", testNoisyAndUnevenlyLitBundle),
        ("testROIRestrictsCounting", testROIRestrictsCounting),
        ("testRadiusOverrideWorksWithoutEdgeDetection", testRadiusOverrideWorksWithoutEdgeDetection),
        ("testRectangularSolidBundle", testRectangularSolidBundle),
        ("testRoundConduitBundle", testRoundConduitBundle),
        ("testSensitivityChangesTolerance", testSensitivityChangesTolerance),
        ("testSquarePackedSolidBundle", testSquarePackedSolidBundle),
        ("testTapOnBackgroundFailsGracefully", testTapOnBackgroundFailsGracefully)
    ]
}

fileprivate extension GeometryTests {
    @available(*, deprecated, message: "Not actually deprecated. Marked as deprecated to allow inclusion of deprecated tests (which test deprecated functionality) without warnings")
    static nonisolated(unsafe) let __allTests__GeometryTests = [
        ("testAccuracyReport", testAccuracyReport),
        ("testCircleFit", testCircleFit),
        ("testNonMaxSuppressionIsDeterministicForTies", testNonMaxSuppressionIsDeterministicForTies),
        ("testNonMaxSuppressionKeepsHighestAndRespectsDistance", testNonMaxSuppressionKeepsHighestAndRespectsDistance),
        ("testReadingOrderGroupsRows", testReadingOrderGroupsRows),
        ("testSampleEstimatorHollow", testSampleEstimatorHollow),
        ("testSampleEstimatorRejectsUniformArea", testSampleEstimatorRejectsUniformArea),
        ("testSampleEstimatorSolid", testSampleEstimatorSolid),
        ("testSyntheticGeneratorIsDeterministic", testSyntheticGeneratorIsDeterministic)
    ]
}

fileprivate extension ImagingAndMaskTests {
    @available(*, deprecated, message: "Not actually deprecated. Marked as deprecated to allow inclusion of deprecated tests (which test deprecated functionality) without warnings")
    static nonisolated(unsafe) let __allTests__ImagingAndMaskTests = [
        ("testColorSimilarityMask", testColorSimilarityMask),
        ("testComponentsAndBorderFlag", testComponentsAndBorderFlag),
        ("testCropAndScale", testCropAndScale),
        ("testDistanceTransformOfDiscPeaksAtRadius", testDistanceTransformOfDiscPeaksAtRadius),
        ("testDistanceTransformTreatsImageBorderAsBackground", testDistanceTransformTreatsImageBorderAsBackground),
        ("testFillingHolesOnlyFillsMatchingInteriorHoles", testFillingHolesOnlyFillsMatchingInteriorHoles),
        ("testMedianColourIgnoresOutliers", testMedianColourIgnoresOutliers),
        ("testNormalizedRectFromDrag", testNormalizedRectFromDrag),
        ("testOpeningRemovesSpecks", testOpeningRemovesSpecks),
        ("testPixelRectClamping", testPixelRectClamping),
        ("testRGBDistanceIsZeroForSameColourAndSymmetric", testRGBDistanceIsZeroForSameColourAndSymmetric)
    ]
}

fileprivate extension QuotaTests {
    @available(*, deprecated, message: "Not actually deprecated. Marked as deprecated to allow inclusion of deprecated tests (which test deprecated functionality) without warnings")
    static nonisolated(unsafe) let __allTests__QuotaTests = [
        ("testFreeLimitIsTenThenBlocked", testFreeLimitIsTenThenBlocked),
        ("testPaywallPolicy", testPaywallPolicy),
        ("testProAndSamplesDoNotConsume", testProAndSamplesDoNotConsume),
        ("testQuotaPersists", testQuotaPersists)
    ]
}

fileprivate extension RobustnessTests {
    @available(*, deprecated, message: "Not actually deprecated. Marked as deprecated to allow inclusion of deprecated tests (which test deprecated functionality) without warnings")
    static nonisolated(unsafe) let __allTests__RobustnessTests = [
        ("testHeavySensorNoiseAndStrongLightFalloffOnHollowItems", testHeavySensorNoiseAndStrongLightFalloffOnHollowItems),
        ("testManySeedsStayAccurate", testManySeedsStayAccurate),
        ("testMixedDiametersWithinTwelvePercent", testMixedDiametersWithinTwelvePercent),
        ("testTouchingItemsWithoutExtraGap", testTouchingItemsWithoutExtraGap),
        ("testVerySmallCrossSections", testVerySmallCrossSections)
    ]
}

fileprivate extension SessionAndCSVTests {
    @available(*, deprecated, message: "Not actually deprecated. Marked as deprecated to allow inclusion of deprecated tests (which test deprecated functionality) without warnings")
    static nonisolated(unsafe) let __allTests__SessionAndCSVTests = [
        ("testCSVInjectionGuardAndNewlines", testCSVInjectionGuardAndNewlines),
        ("testCSVLayoutAndTotalRow", testCSVLayoutAndTotalRow),
        ("testFileName", testFileName),
        ("testPhotoCountFromSheet", testPhotoCountFromSheet),
        ("testSessionTotals", testSessionTotals)
    ]
}
@available(*, deprecated, message: "Not actually deprecated. Marked as deprecated to allow inclusion of deprecated tests (which test deprecated functionality) without warnings")
func __CounterCoreTests__allTests() -> [XCTestCaseEntry] {
    return [
        testCase(CountSheetTests.__allTests__CountSheetTests),
        testCase(DetectionAccuracyTests.__allTests__DetectionAccuracyTests),
        testCase(GeometryTests.__allTests__GeometryTests),
        testCase(ImagingAndMaskTests.__allTests__ImagingAndMaskTests),
        testCase(QuotaTests.__allTests__QuotaTests),
        testCase(RobustnessTests.__allTests__RobustnessTests),
        testCase(SessionAndCSVTests.__allTests__SessionAndCSVTests)
    ]
}
/// What the last checkup says about the Mac, for the status on the Checkup screen.
///
/// `good` is only used when every check ran and found nothing, so the app never reassures without a reason.
public enum CheckupStatus: Equatable, Sendable {
    /// No checkup has finished yet.
    case notChecked
    /// Areas with something worth a look, in display order.
    case review(areas: [String])
    /// Nothing was found, but these areas could not be checked.
    case failed(areas: [String])
    /// Nothing was found, but some places can't be read without Full Disk Access.
    case limitedAccess
    case good

    public init(hasResults: Bool, toReview: [String], failed: [String], hasFullDiskAccess: Bool) {
        self = if !hasResults {
            .notChecked
        } else if !toReview.isEmpty {
            .review(areas: toReview)
        } else if !failed.isEmpty {
            .failed(areas: failed)
        } else if !hasFullDiskAccess {
            .limitedAccess
        } else {
            .good
        }
    }
}

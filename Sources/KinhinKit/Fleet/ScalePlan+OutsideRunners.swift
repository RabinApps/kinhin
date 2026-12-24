import Foundation

// ScalePlan — accounts whose runners stay outside the guest (`OutsideRunner`): only the Tart images `strict` does not
// refuse them (`KinhinConfig.outsideRefusedImages`) serve them, and Apple or Docker containers once `strict` serves
// their steps there (`outsideRunnersInContainers`, `outsideRunnersOnDocker`).
extension ScalePlan.Input {
    /// The attached accounts a new instance of `runtime` (and, for Tart, of `image`) may be registered with. All of
    /// them when none may: the spawn then drops the slot.
    func accounts(servedBy runtime: RuntimeID, image: String) -> Set<String> {
        guard !outsideRunners.isEmpty else { return attached }
        let able = attached.filter { account in
            guard let refused = outsideRunners[account] else { return true }
            switch runtime {
            case .tart: return !refused.contains(image)
            case .appleContainer: return outsideRunnersInContainers
            case .docker: return outsideRunnersOnDocker
            case .host: return false
            }
        }
        return able.isEmpty ? attached : able
    }

    /// Takes `account`'s queued jobs for the Tart `image` ("" = the base image, which has those no other image claimed)
    /// out of the demand.
    mutating func exclude(tartImage image: String, account: String) {
        guard let jobs = demand[account]?[.tart] else { return }
        let byImage = perAccount.images[account] ?? [:]
        let dropped: Int
        if image.isEmpty {
            let named = byImage.filter { !$0.key.isEmpty }.values.reduce(0, +)
            dropped = max(jobs - named, byImage[""] ?? 0)
        } else {
            dropped = byImage[image] ?? 0
        }
        guard dropped > 0 else { return }
        if let counted = byImage[image] {
            perAccount.images[account]?[image] = nil
            if let total = imageDemand[image] { imageDemand[image] = max(0, total - counted) }
        }
        demand[account]?[.tart] = jobs > dropped ? jobs - dropped : nil
    }
}

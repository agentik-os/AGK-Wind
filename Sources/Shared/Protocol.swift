import Foundation

let helperName = "com.agentik.wind.helper"

enum Mode: String, CaseIterable {
    case auto = "Auto", silent = "Silent", blast = "Blast"
}

/// The only order the root helper accepts: a mode by name. The reply is nil on success, else what went wrong.
@objc protocol WindHelper {
    func setMode(_ name: String, reply: @escaping (String?) -> Void)
}

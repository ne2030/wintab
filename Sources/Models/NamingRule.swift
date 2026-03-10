import Foundation

protocol NamingRule {
    var supportedBundleIDs: [String] { get }
    func apply(to title: String) -> String?
}

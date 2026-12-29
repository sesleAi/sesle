import Foundation
import CryptoKit

let info = NSDictionary(contentsOfFile: "Resources/Info.plist")!
let version = info["CFBundleShortVersionString"] as! String
let build = info["CFBundleVersion"] as! String
let file = "Sesle-\(version).dmg"
let feed = try XMLDocument(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let enclosure = try feed.nodes(forXPath: "//item/enclosure").first as! XMLElement
func attribute(_ name: String) -> String { enclosure.attribute(forName: name)!.stringValue! }
let url = "https://github.com/\(ProcessInfo.processInfo.environment["SESLE_REPO"] ?? "")/releases/download/v\(version)/\(file)"
let data = try Data(contentsOf: URL(fileURLWithPath: "dist/\(file)"))
let key = try Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: info["SUPublicEDKey"] as! String)!)
let signature = Data(base64Encoded: attribute("sparkle:edSignature"))!
let feedBuild = try feed.nodes(forXPath: "//item/*[local-name()='version']").first?.stringValue
guard feedBuild == build, attribute("url") == url, Int(attribute("length")) == data.count,
      key.isValidSignature(signature, for: data) else {
    print("Update failed verification")
    exit(1)
}
print("Verified update URL, build, length and Ed25519 signature for \(file)")

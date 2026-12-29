import Foundation
import CryptoKit

let key = Curve25519.Signing.PrivateKey()
let publicKey = key.publicKey.rawRepresentation.base64EncodedString()
try publicKey.write(toFile: "public", atomically: true, encoding: .utf8)
while !FileManager.default.fileExists(atPath: "ready") { Thread.sleep(forTimeInterval: 0.1) }
let data = try Data(contentsOf: URL(fileURLWithPath: "feed/update.dmg"))
let signature = try key.signature(for: data).base64EncodedString()
let xml = """
<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" version="2.0">
<channel><title>Test</title><item><title>2</title><sparkle:version>2</sparkle:version>
<enclosure url="http://127.0.0.1:48372/update.dmg" length="\(data.count)" type="application/octet-stream" sparkle:edSignature="\(signature)"/>
</item></channel></rss>
"""
try xml.write(toFile: "feed/appcast.xml", atomically: true, encoding: .utf8)

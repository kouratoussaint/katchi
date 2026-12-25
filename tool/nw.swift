import Foundation
import Network
let b = NWBrowser(for: .bonjourWithTXTRecord(type: "_katchi._tcp", domain: "local."), using: .tcp)
b.stateUpdateHandler = { print("NW etat", $0) }
b.browseResultsChangedHandler = { r, _ in print("NW resultats", r.count, r.map { "\($0.endpoint) \($0.interfaces)" }) }
b.start(queue: .main)
let m = NWPathMonitor()
m.pathUpdateHandler = { print("NW chemin", $0.status, $0.availableInterfaces) }
m.start(queue: .main)
DispatchQueue.main.asyncAfter(deadline: .now() + 10) { exit(0) }
setbuf(stdout, nil)
RunLoop.main.run()

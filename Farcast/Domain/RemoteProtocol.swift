import Foundation

enum RemoteProtocol: String, Codable, CaseIterable, Identifiable {
    case ssh = "SSH"
    case rdp = "RDP"
    case vnc = "VNC"
    case ftp = "FTP"
    case ftps = "FTPS"
    var isFTP: Bool { self == .ftp || self == .ftps }
    static let editorChoices: [RemoteProtocol] = [.ssh, .rdp, .vnc, .ftps]
    var editorChoice: RemoteProtocol { isFTP ? .ftps : self }
    var editorTitle: String { isFTP ? "FTP/FTPS" : rawValue }
    var isDesktop: Bool { self == .rdp || self == .vnc }
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .ftp: return "externaldrive"
        case .ftps: return "lock.fill"
        case .ssh: return "terminal"
        case .rdp: return "display"
        case .vnc: return "rectangle.on.rectangle"
        }
    }
    var defaultPort: Int {
        switch self {
        case .ftp, .ftps: return 21
        case .ssh: return 22
        case .rdp: return 3389
        case .vnc: return 5900
        }
    }
}

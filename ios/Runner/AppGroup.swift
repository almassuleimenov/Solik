import Foundation

/// Общая папка приложения и виджета.
///
/// SideStore при подписи дописывает к имени группы идентификатор команды,
/// поэтому имя из кода может не существовать. Настоящее берём из профиля
/// подписи, который лежит внутри установленного приложения.
enum AppGroup {
  static let baseIdentifier = "group.com.almas.system"

  /// nil: подпись не дала App Group, виджет работать не может.
  static func resolve() -> String? {
    let signed = groupsInProfile().filter { $0.hasPrefix(baseIdentifier) }
    return (signed + [baseIdentifier]).first {
      FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil
    }
  }

  private static func groupsInProfile() -> [String] {
    guard
      let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
      let data = try? Data(contentsOf: url),
      // Профиль — подписанный контейнер, внутри которого обычный plist.
      let start = data.range(of: Data("<?xml".utf8)),
      let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
      let plist = try? PropertyListSerialization.propertyList(
        from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil
      ) as? [String: Any],
      let entitlements = plist["Entitlements"] as? [String: Any]
    else { return [] }
    return entitlements["com.apple.security.application-groups"] as? [String] ?? []
  }
}

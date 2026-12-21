import SwiftUI
import WidgetKit

// Собирается только при ENABLE_WIDGET=true: цель добавляет
// tool/ios/add_widget.rb. Ключи совпадают с HomeWidgetService в Dart.

struct PlayerEntry: TimelineEntry {
  let date: Date
  let level: Int
  let rank: String
  let streak: Int
  let left: Int
  let progress: Double
  let isAvailable: Bool

  static let preview = PlayerEntry(
    date: .now, level: 12, rank: "D", streak: 5, left: 3, progress: 0.6, isAvailable: true
  )

  static let empty = PlayerEntry(
    date: .now, level: 0, rank: "", streak: 0, left: 0, progress: 0, isAvailable: false
  )

  var questsText: String { left == 0 ? "День закрыт" : "Осталось квестов: \(left)" }
}

struct PlayerProvider: TimelineProvider {
  func placeholder(in context: Context) -> PlayerEntry { .preview }

  func getSnapshot(in context: Context, completion: @escaping (PlayerEntry) -> Void) {
    completion(context.isPreview ? .preview : entries().first ?? .empty)
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<PlayerEntry>) -> Void) {
    completion(Timeline(entries: entries(), policy: .never))
  }

  /// Вторая запись включается в момент смены дня: квесты снова не закрыты,
  /// даже если приложение ещё не открывали.
  private func entries() -> [PlayerEntry] {
    guard
      let group = AppGroup.resolve(),
      let store = UserDefaults(suiteName: group),
      store.object(forKey: "level") != nil
    else { return [.empty] }

    func entry(at date: Date, left: Int) -> PlayerEntry {
      PlayerEntry(
        date: date,
        level: store.integer(forKey: "level"),
        rank: store.string(forKey: "rank") ?? "",
        streak: store.integer(forKey: "streak"),
        left: left,
        progress: store.double(forKey: "progress"),
        isAvailable: true
      )
    }

    let total = store.integer(forKey: "total")
    let dayEnds = Date(timeIntervalSince1970: store.double(forKey: "dayEnds"))
    if dayEnds <= .now { return [entry(at: .now, left: total)] }
    return [
      entry(at: .now, left: store.integer(forKey: "left")),
      entry(at: dayEnds, left: total),
    ]
  }
}

private enum Palette {
  static let system = Color(red: 0xBD / 255, green: 0xE3 / 255, blue: 1)
  static let water = Color(red: 0, green: 0x66 / 255, blue: 0xD6 / 255)
  static let slate = Color(red: 0x19 / 255, green: 0x1E / 255, blue: 0x29 / 255)
}

struct PlayerView: View {
  @Environment(\.widgetFamily) private var family
  let entry: PlayerEntry

  var body: some View {
    switch family {
    case .accessoryInline:
      Text(entry.isAvailable ? "Ур. \(entry.level), \(entry.questsText)" : "Открой Систему")
    case .accessoryCircular:
      Gauge(value: entry.progress) {
        Text(entry.rank)
      } currentValueLabel: {
        Text("\(entry.level)")
      }
      .gaugeStyle(.accessoryCircular)
    case .accessoryRectangular:
      VStack(alignment: .leading, spacing: 2) {
        Text("Уровень \(entry.level), ранг \(entry.rank)").font(.headline)
        Text(entry.questsText)
        Text("Стрик: \(entry.streak)")
      }
    default:
      home
    }
  }

  @ViewBuilder private var home: some View {
    if entry.isAvailable {
      VStack(alignment: .leading, spacing: 6) {
        HStack(alignment: .firstTextBaseline) {
          Text("\(entry.level)").font(.system(size: 40, weight: .light))
          Spacer()
          Text(entry.rank).font(.title2.weight(.semibold)).foregroundColor(Palette.system)
        }
        GeometryReader { box in
          ZStack(alignment: .leading) {
            Palette.slate
            Palette.water.frame(width: box.size.width * min(max(entry.progress, 0), 1))
          }
        }
        .frame(height: 8)
        Spacer(minLength: 0)
        Text(entry.questsText).font(.footnote.weight(.semibold))
        Text("Стрик: \(entry.streak)").font(.footnote).foregroundColor(.secondary)
      }
      .foregroundColor(.white)
    } else {
      Text("Открой Систему, чтобы виджет получил данные.")
        .font(.footnote)
        .foregroundColor(.white)
    }
  }
}

private extension View {
  /// iOS 17 требует явный фон, на iOS 16 отступы и фон задаём сами.
  @ViewBuilder func systemBackground() -> some View {
    if #available(iOS 17.0, *) {
      containerBackground(Color.black, for: .widget)
    } else {
      padding().frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black)
    }
  }
}

@main
struct SistemaWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "SistemaWidget", provider: PlayerProvider()) { entry in
      PlayerView(entry: entry).systemBackground()
    }
    .configurationDisplayName("Система")
    .description("Уровень, ранг, стрик и оставшиеся квесты.")
    .supportedFamilies([
      .systemSmall, .systemMedium,
      .accessoryInline, .accessoryCircular, .accessoryRectangular,
    ])
  }
}

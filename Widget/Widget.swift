// Home- und Sperrbildschirm, Dynamic Island und Kontrollzentrum. Zeigt nur Namen und Prozente, nie Inhalte.
import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

private let grund = Color(red: 0x0D / 255, green: 0x0A / 255, blue: 0x09 / 255)
private let gold = Color(red: 0xE9 / 255, green: 0xB8 / 255, blue: 0x66 / 255)
private let hell = Color(red: 0xF1 / 255, green: 0xEB / 255, blue: 0xE3 / 255)
private let leise = Color(red: 0xB5 / 255, green: 0xA8 / 255, blue: 0x98 / 255)

private extension Color {
  init(hex: String) {
    let n = UInt32(hex.dropFirst(), radix: 16) ?? 0xE9B866
    self.init(red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
  }
}

struct Eintrag: TimelineEntry {
  let date: Date
  let stand: Stand?
  /// Von wann die Zahlen sind, wenn der PC gerade nicht antwortet.
  var von: Date?
}

struct Quelle: TimelineProvider {
  private struct Gemerkt: Codable { let stand: Stand, um: Date }
  func placeholder(in: Context) -> Eintrag { Eintrag(date: .now, stand: .beispiel) }

  private func hole() async -> Eintrag {
    if let s = try? await Stand.hole() {
      UserDefaults.standard.set(try? JSONEncoder().encode(Gemerkt(stand: s, um: .now)), forKey: "stand")
      return Eintrag(date: .now, stand: s)
    }
    let g = UserDefaults.standard.data(forKey: "stand").flatMap { try? JSONDecoder().decode(Gemerkt.self, from: $0) }
    return Eintrag(date: .now, stand: g?.stand, von: g?.um)
  }

  func getSnapshot(in c: Context, completion: @escaping (Eintrag) -> Void) {
    if c.isPreview { return completion(Eintrag(date: .now, stand: .beispiel)) }
    Task { completion(await hole()) }
  }

  func getTimeline(in: Context, completion: @escaping (Timeline<Eintrag>) -> Void) {
    Task { completion(Timeline(entries: [await hole()], policy: .after(.now + 15 * 60))) }
  }
}

private struct Balken: View {
  let k: Stand.Konto
  var body: some View {
    HStack(spacing: 6) {
      Text(k.kurz).font(.caption2.bold()).foregroundStyle(grund).frame(width: 18, height: 18).background(Color(hex: k.farbe), in: .rect(cornerRadius: 5))
      ProgressView(value: Double(min(100, max(0, k.prozent))), total: 100).tint(Color(hex: k.farbe))
      Text("\(k.prozent) %").font(.caption.monospacedDigit()).foregroundStyle(k.alt ? leise : hell).fixedSize()
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(k.name): \(k.prozent) Prozent verbraucht")
  }
}

private struct Lage: View {
  let e: Eintrag
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      if let s = e.stand {
        Label(s.braucht.isEmpty ? "Büro" : "Braucht dich", systemImage: s.braucht.isEmpty ? "building.2" : "hand.raised.fill").font(.caption.bold()).foregroundStyle(gold)
        Text(s.kurztext).font(.headline).foregroundStyle(hell).minimumScaleFactor(0.8)
        if s.braucht.count > 1 { Text(s.braucht.joined(separator: ", ")).font(.caption).foregroundStyle(leise).lineLimit(2) }
        else if !s.braucht.isEmpty, s.arbeiten > 0 { Text("\(s.arbeiten) arbeiten").font(.caption).foregroundStyle(leise) }
      } else { Text("Büro nicht erreichbar").font(.headline).foregroundStyle(hell) }
      Spacer(minLength: 0)
      if let v = e.von { Text("PC aus, Stand \(v, style: .time)").font(.caption2).foregroundStyle(leise) }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct Ansicht: View {
  @Environment(\.widgetFamily) private var art
  let e: Eintrag
  var body: some View {
    Group {
      switch art {
      case .accessoryInline: Label(e.stand?.kurztext ?? "Büro nicht erreichbar", systemImage: e.stand?.braucht.isEmpty == false ? "hand.raised.fill" : "building.2")
      case .accessoryCircular:
        ZStack {
          AccessoryWidgetBackground()
          VStack(spacing: 0) {
            Image(systemName: e.stand?.braucht.isEmpty == false ? "hand.raised.fill" : "building.2").font(.caption)
            Text(e.stand.map { "\($0.braucht.isEmpty ? $0.arbeiten : $0.braucht.count)" } ?? "–").font(.title3.bold())
          }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(e.stand?.kurztext ?? "Büro nicht erreichbar")
      case .accessoryRectangular:
        VStack(alignment: .leading) {
          Text(e.stand?.kurztext ?? "Büro nicht erreichbar").font(.headline)
          Text((e.stand?.konten ?? []).map { "\($0.kurz) \($0.prozent) %" }.joined(separator: "  ")).font(.caption)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      case .systemMedium:
        HStack(spacing: 16) {
          Lage(e: e)
          VStack(spacing: 6) { ForEach((e.stand?.konten ?? []).prefix(4)) { Balken(k: $0) } }.frame(maxWidth: .infinity)
        }
      default: Lage(e: e)
      }
    }
    .containerBackground(for: .widget) { LinearGradient(colors: [Color(red: 0.24, green: 0.12, blue: 0.07), grund], startPoint: .topTrailing, endPoint: .bottomLeading) }
    .widgetURL(URL(string: "vanillasky://buero"))
  }
}

struct BueroWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "de.vanillasky.buero", provider: Quelle()) { Ansicht(e: $0) }
      .configurationDisplayName("Büro")
      .description("Wer dich braucht und wie viel Kontingent verbraucht ist.")
      .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
  }
}

struct BueroInsel: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: BueroAktivitaet.self) { c in
      HStack(spacing: 14) {
        Lage(e: Eintrag(date: c.state.um, stand: c.state.stand))
        VStack(alignment: .trailing, spacing: 5) {
          ForEach(c.state.stand.konten.prefix(3)) { Balken(k: $0) }
          Alter(c: c)
        }
        .frame(width: 150)
      }
      .padding(16)
      .activityBackgroundTint(grund)
      .activitySystemActionForegroundColor(gold)
      .widgetURL(URL(string: "vanillasky://buero"))
    } dynamicIsland: { c in
      let s = c.state.stand
      let hand = !s.braucht.isEmpty
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) { Image(systemName: hand ? "hand.raised.fill" : "building.2").font(.title2).foregroundStyle(gold) }
        DynamicIslandExpandedRegion(.trailing) { Alter(c: c) }
        DynamicIslandExpandedRegion(.center) { Text(s.kurztext).font(.headline) }
        DynamicIslandExpandedRegion(.bottom) { HStack(spacing: 12) { ForEach(s.konten.prefix(3)) { Balken(k: $0) } } }
      } compactLeading: {
        Image(systemName: hand ? "hand.raised.fill" : "building.2").foregroundStyle(gold)
      } compactTrailing: {
        Text("\(hand ? s.braucht.count : s.arbeiten)").bold().foregroundStyle(c.isStale ? leise : gold)
      } minimal: {
        Text("\(hand ? s.braucht.count : s.arbeiten)").bold().foregroundStyle(gold)
      }
      .widgetURL(URL(string: "vanillasky://buero"))
      .keylineTint(gold)
    }
  }
}

private struct Alter: View {
  let c: ActivityViewContext<BueroAktivitaet>
  var body: some View { Text(c.isStale ? "Stand \(c.state.um, style: .time)" : "live").font(.caption2).foregroundStyle(leise) }
}

private func knopf(_ kind: String, _ titel: LocalizedStringResource, _ symbol: String, _ ziel: BereichWahl) -> some ControlWidgetConfiguration {
  StaticControlConfiguration(kind: "de.vanillasky.knopf.\(kind)") {
    ControlWidgetButton(action: OeffneBereich(ziel)) { Label(titel, systemImage: symbol) }
  }
  .displayName(titel)
}

struct BueroKnopf: ControlWidget { var body: some ControlWidgetConfiguration { knopf("buero", "Büro", "building.2", .buero) } }
struct AssistentKnopf: ControlWidget { var body: some ControlWidgetConfiguration { knopf("assistent", "Assistent", "bubble.left.and.text.bubble.right", .assistent) } }
struct SpieleKnopf: ControlWidget { var body: some ControlWidgetConfiguration { knopf("spiele", "Spiele", "gamecontroller", .spiele) } }

@main
struct Alle: WidgetBundle {
  var body: some Widget {
    BueroWidget()
    BueroInsel()
    BueroKnopf()
    AssistentKnopf()
    SpieleKnopf()
  }
}

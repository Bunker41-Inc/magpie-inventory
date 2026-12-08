import SwiftUI
import UIKit
import WidgetKit

// Magpie's widgets (ADR-059): stock health, changes waiting to send and what's running low, on the Home Screen and
// the Lock Screen. Each only reads the snapshot the app keeps in the App Group (`Shared/WidgetSnapshot.swift`); the
// app asks WidgetKit to draw them again whenever it changes, so the timeline never asks for more.

@main
struct MagpieWidgets: WidgetBundle {
    var body: some Widget {
        StockHealthWidget()
        WaitingWidget()
        RunningLowWidget()
    }
}

// MARK: Timeline

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry { SnapshotEntry(date: Date(), snapshot: .preview) }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: Date(), snapshot: context.isPreview ? .preview : WidgetStore.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        completion(Timeline(entries: [SnapshotEntry(date: Date(), snapshot: WidgetStore.read())], policy: .never))
    }
}

// MARK: Colours (application.css: --accent, --warning, --danger, --muted)

extension Color {
    static let magpieAccent = Color(light: 0x00675E, dark: 0x3DDBC3)
    static let magpieWarning = Color(light: 0x9A3B06, dark: 0xFFB547)
    static let magpieDanger = Color(light: 0xB42318, dark: 0xFF7B72)
    static let magpieMuted = Color(light: 0x4A5361, dark: 0xA3AEBF)

    init(light: UInt32, dark: UInt32) {
        func color(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? color(dark) : color(light) })
    }
}

// MARK: Shared pieces

/// Signed out, or never opened: what to do, and nobody's numbers.
struct SignedOutView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "shippingbox").font(.title3).foregroundStyle(Color.magpieAccent)
            Spacer(minLength: 0)
            Text("Magpie").font(.headline)
            Text("Open Magpie and sign in to see your stock here.").font(.caption).foregroundStyle(Color.magpieMuted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// "Updated 4 min ago": the numbers are the server's when the app last fetched them.
struct UpdatedLabel: View {
    let date: Date?
    var body: some View {
        if let date {
            (Text("Updated ") + Text(date, style: .relative) + Text(" ago"))
                .font(.caption2).foregroundStyle(Color.magpieMuted).lineLimit(1)
        }
    }
}

private func count(_ number: Int) -> String { number.formatted(.number) }

// MARK: Stock health

struct StockHealthWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StockHealth", provider: SnapshotProvider()) { entry in
            StockHealthView(snapshot: entry.snapshot)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(entry.snapshot.link("/"))
        }
        .configurationDisplayName("Stock health")
        .description("How much of your stock is healthy, low or out, as on Home.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct StockHealthView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: WidgetSnapshot

    var body: some View {
        if let health = snapshot.health, snapshot.signedIn {
            switch family {
            case .accessoryCircular:
                Gauge(value: Double(health.healthyPercent), in: 0...100) { Text("Healthy") } currentValueLabel: { Text("\(health.healthyPercent)") }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .accessibilityLabel("Stock \(health.healthyPercent) percent healthy")
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text("Stock \(health.healthyPercent)% healthy").font(.headline).widgetAccentable()
                    Text("\(count(health.low)) low · \(count(health.out)) out").font(.caption)
                    if let name = snapshot.organizationName { Text(name).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                }
            case .accessoryInline:
                Text("\(health.healthyPercent)% healthy · \(count(health.low)) low")
            default:
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center, spacing: 10) {
                        Gauge(value: Double(health.healthyPercent), in: 0...100) { EmptyView() } currentValueLabel: {
                            Text("\(health.healthyPercent)%").font(.system(.callout, design: .rounded, weight: .bold))
                        }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .tint(Color.magpieAccent)
                        Text("healthy").font(.caption).foregroundStyle(Color.magpieMuted)
                    }
                    Spacer(minLength: 0)
                    Label("\(count(health.low)) low", systemImage: "arrow.down.circle.fill").foregroundStyle(Color.magpieWarning).font(.caption.weight(.semibold))
                    Label("\(count(health.out)) out", systemImage: "xmark.circle.fill").foregroundStyle(Color.magpieDanger).font(.caption.weight(.semibold))
                    UpdatedLabel(date: snapshot.updatedAt)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        } else if family == .systemSmall {
            SignedOutView()
        } else {
            Text("Open Magpie to sign in")
        }
    }
}

// MARK: Waiting to send

struct WaitingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Waiting", provider: SnapshotProvider()) { entry in
            WaitingView(snapshot: entry.snapshot)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(entry.snapshot.link("/"))
        }
        .configurationDisplayName("Waiting to send")
        .description("Changes kept on this phone until there's a connection.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryInline])
    }
}

struct WaitingView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: WidgetSnapshot

    private var line: String {
        switch snapshot.pending {
        case 0: "Everything's sent"
        case 1: "1 change waiting to send"
        default: "\(count(snapshot.pending)) changes waiting to send"
        }
    }

    var body: some View {
        if !snapshot.signedIn {
            if family == .systemSmall { SignedOutView() } else { Text("Open Magpie to sign in") }
        } else {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: snapshot.pending == 0 ? "checkmark.icloud" : "icloud.and.arrow.up").font(.caption)
                        Text(snapshot.pending == 0 ? "Sent" : count(snapshot.pending)).font(.system(.headline, design: .rounded))
                    }
                }
                .accessibilityLabel(line)
            case .accessoryInline:
                Text(line)
            default:
                VStack(alignment: .leading, spacing: 4) {
                    Image(systemName: snapshot.pending == 0 ? "checkmark.icloud.fill" : "icloud.and.arrow.up.fill")
                        .font(.title2).foregroundStyle(snapshot.pending == 0 ? Color.magpieAccent : Color.magpieWarning)
                    Spacer(minLength: 0)
                    Text(snapshot.pending == 0 ? "All sent" : count(snapshot.pending))
                        .font(.system(.title, design: .rounded, weight: .bold))
                    Text(snapshot.pending == 0 ? "Nothing waiting on this phone." : (snapshot.pending == 1 ? "change waiting to send" : "changes waiting to send"))
                        .font(.caption).foregroundStyle(Color.magpieMuted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: Running low

struct RunningLowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RunningLow", provider: SnapshotProvider()) { entry in
            RunningLowView(snapshot: entry.snapshot)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(entry.snapshot.link("/items?stock=low"))
        }
        .configurationDisplayName("Running low")
        .description("What's out of stock or low, out first.")
        .supportedFamilies([.systemMedium, .accessoryRectangular])
    }
}

struct RunningLowView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: WidgetSnapshot

    var body: some View {
        if !snapshot.signedIn {
            if family == .systemMedium { SignedOutView() } else { Text("Open Magpie to sign in") }
        } else if family == .accessoryRectangular {
            VStack(alignment: .leading, spacing: 1) {
                Text(snapshot.runningLow.isEmpty ? "Nothing running low" : "Running low").font(.headline).widgetAccentable()
                ForEach(snapshot.runningLow.prefix(2)) { item in
                    Text("\(item.status == "out" ? "Out" : "Low"): \(item.name)").font(.caption).lineLimit(1)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Running low").font(.headline)
                    Spacer()
                    if let health = snapshot.health {
                        Text("\(count(health.low)) low · \(count(health.out)) out").font(.caption).foregroundStyle(Color.magpieMuted)
                    }
                }
                if snapshot.runningLow.isEmpty {
                    Spacer(minLength: 0)
                    Label("Nothing's running low.", systemImage: "checkmark.circle.fill").font(.callout).foregroundStyle(Color.magpieAccent)
                    Spacer(minLength: 0)
                } else {
                    ForEach(snapshot.runningLow.prefix(4)) { item in
                        HStack(spacing: 8) {
                            Text(item.status == "out" ? "OUT" : "LOW")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(item.status == "out" ? Color.magpieDanger : Color.magpieWarning)
                                .frame(width: 30, alignment: .leading)
                            Text(item.name).font(.caption).lineLimit(1)
                            Spacer(minLength: 4)
                            Text([item.quantityOnHand, item.unit].compactMap { $0 }.joined(separator: " "))
                                .font(.caption.monospacedDigit()).foregroundStyle(Color.magpieMuted)
                        }
                    }
                    Spacer(minLength: 0)
                }
                UpdatedLabel(date: snapshot.updatedAt)
            }
        }
    }
}

#Preview("Stock health", as: .systemSmall) { StockHealthWidget() } timeline: { SnapshotEntry(date: .now, snapshot: .preview) }
#Preview("Running low", as: .systemMedium) { RunningLowWidget() } timeline: { SnapshotEntry(date: .now, snapshot: .preview) }

import SwiftUI

enum PickerScope: String, CaseIterable, Identifiable {
    case all = "All"
    case enabled = "Enabled"
    case order = "Order"
    var id: String { rawValue }
}

struct TimeZonePickerView: View {
    // Country rows measure ~31pt (16pt flag + 6pt vertical padding each side).
    private static let rowHeight: CGFloat = 31
    private static let visibleRows: CGFloat = 5

    @EnvironmentObject var zones: ZoneStore
    @EnvironmentObject var prefs: PreferencesStore

    @State private var query: String = ""
    @State private var scope: PickerScope = .all
    @State private var expandedISO: String?

    private var results: [CountryEntry] {
        let base = TimeZoneCatalog.shared.search(query)
        switch scope {
        case .all:
            return base
        case .enabled, .order:
            return base.compactMap { country in
                let kept = country.zones.filter { zones.isEnabled($0) }
                return kept.isEmpty ? nil : country.narrowed(to: kept)
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if scope == .order {
                    sortToggle
                } else {
                    searchField
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 6)

            Divider()

            if scope == .order {
                orderList
            } else {
                list
            }

            Divider()

            footer
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
        }
        .frame(width: 320)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search", text: $query)
                .textFieldStyle(.plain)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 1.5)
        )
    }

    private var sortToggle: some View {
        Toggle(isOn: $prefs.sortByTimeZone) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Sort by Time Zone")
                Text("Earliest on the left. Drag to set your own order.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .padding(.vertical, 2)
    }

    private var orderList: some View {
        let order = zones.ordered(sortByTimeZone: prefs.sortByTimeZone)
        return Group {
            if order.isEmpty {
                Text("No zones enabled")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(order, id: \.self) { identifier in
                        orderRow(identifier)
                    }
                    .onMove { source, destination in
                        var newOrder = order
                        newOrder.move(fromOffsets: source, toOffset: destination)
                        // A manual drag takes over from automatic sorting,
                        // starting from the order the user was looking at.
                        prefs.sortByTimeZone = false
                        zones.setOrder(newOrder)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .frame(height: Self.rowHeight * Self.visibleRows + 8)
    }

    private func orderRow(_ identifier: String) -> some View {
        let tz = TimeZone(identifier: identifier) ?? .current
        let opts = ClockFormatOptions(useAMPM: prefs.useAMPM, showDate: false, showDay: false)
        let time = ClockFormatter.format(.now, in: tz, options: opts)
        let flag = FlagEmoji.from(isoCode: TimeZoneCatalog.shared.iso(for: identifier) ?? "")
        let city = (identifier.split(separator: "/").last.map(String.init) ?? identifier)
            .replacingOccurrences(of: "_", with: " ")

        return HStack(spacing: 8) {
            Text(flag).font(.system(size: 16))
            Text(city)
            Spacer()
            Text(time)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    private var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if results.isEmpty {
                    Text("No matches")
                        .foregroundStyle(.secondary)
                        .padding()
                } else {
                    ForEach(results) { country in
                        countrySection(country)
                    }
                }
            }
            .padding(.vertical, 4)
        }
        .frame(height: Self.rowHeight * Self.visibleRows + 8)
    }

    @ViewBuilder
    private func countrySection(_ country: CountryEntry) -> some View {
        let isExpanded = expandedISO == country.iso || country.isSingleZone || !query.isEmpty

        Button {
            if country.isSingleZone {
                zones.toggle(country.zones[0])
            } else if expandedISO == country.iso {
                expandedISO = nil
            } else {
                expandedISO = country.iso
            }
        } label: {
            HStack(spacing: 8) {
                Text(country.flag).font(.system(size: 16))
                Text(country.localizedName)
                    .foregroundStyle(.primary)
                Spacer()
                if country.isSingleZone {
                    Toggle("", isOn: Binding(
                        get: { zones.isEnabled(country.zones[0]) },
                        set: { _ in zones.toggle(country.zones[0]) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                } else {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

        if isExpanded && !country.isSingleZone {
            ForEach(country.zones, id: \.self) { zone in
                zoneRow(zone)
            }
        }
    }

    private func zoneRow(_ identifier: String) -> some View {
        let tz = TimeZone(identifier: identifier) ?? .current
        let opts = ClockFormatOptions(useAMPM: prefs.useAMPM, showDate: false, showDay: false)
        let time = ClockFormatter.format(.now, in: tz, options: opts)
        let pretty = identifier.replacingOccurrences(of: "_", with: " ")
        let enabled = zones.isEnabled(identifier)

        return Button {
            zones.toggle(identifier)
        } label: {
            HStack {
                // Accent-colored text washes out on the translucent popover;
                // selection reads through weight and the checkbox instead.
                Text("\(pretty) (\(time))")
                    .foregroundStyle(enabled ? .primary : .secondary)
                    .font(.system(size: 12, weight: enabled ? .semibold : .regular))
                Spacer()
                Image(systemName: enabled ? "checkmark.square.fill" : "square")
                    .foregroundStyle(enabled ? Color.accentColor : Color.secondary)
                    .font(.system(size: 13))
            }
            .padding(.leading, 36)
            .padding(.trailing, 12)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var footer: some View {
        HStack {
            Menu {
                PreferencesMenuContent()
            } label: {
                Image(systemName: "gearshape")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()

            Spacer()

            Picker("", selection: $scope) {
                ForEach(PickerScope.allCases) { scope in
                    Text(scope.rawValue).tag(scope)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 200)
            .onChange(of: scope) { newScope in
                if newScope != .all { query = "" }
            }
        }
    }
}

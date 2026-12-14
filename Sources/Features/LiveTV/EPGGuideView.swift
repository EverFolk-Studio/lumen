import LumenCore
import SwiftUI

/// EPG schedule with "Ahora y Siguiente" and a six-hour timeline.
struct EPGGuideView: View {
    let viewModel: LiveTVViewModel
    let onSelectChannel: (XtreamChannel) -> Void

    private let hourWidth: CGFloat = 150
    private let windowHours = 6

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: LumenTheme.Spacing.lg) {
                    nowNextSection(at: context.date)
                    timelineSection(at: context.date)
                }
                .padding(.vertical, LumenTheme.Spacing.md)
            }
        }
        .task(id: viewModel.epgRequestKey) {
            await viewModel.ensureEPG(for: viewModel.filteredChannels)
        }
    }

    // MARK: - Now & Next

    private func nowNextSection(at date: Date) -> some View {
        let channels = Array(viewModel.filteredChannels.prefix(30))
        return VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
            sectionHeader("Ahora y Siguiente", symbol: "clock")

            if channels.isEmpty {
                Text("No hay canales para esta selección.")
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                    .padding(.horizontal, LumenTheme.Spacing.lg)
            } else {
                VStack(spacing: LumenTheme.Spacing.xs) {
                    ForEach(channels) { channel in
                        let pair = viewModel.nowAndNext(for: channel, at: date)
                        Button {
                            onSelectChannel(channel)
                        } label: {
                            NowNextRow(channel: channel, pair: pair, date: date)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, LumenTheme.Spacing.lg)
            }
        }
    }

    // MARK: - Timeline

    private func timelineSection(at date: Date) -> some View {
        let windowStart = Self.windowStart(for: date)
        let channels = Array(viewModel.filteredChannels.prefix(24))
        return VStack(alignment: .leading, spacing: LumenTheme.Spacing.sm) {
            sectionHeader("Línea temporal", symbol: "rectangle.split.3x1")

            if channels.isEmpty {
                Text("La línea temporal aparecerá cuando haya canales disponibles.")
                    .font(.caption)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                    .padding(.horizontal, LumenTheme.Spacing.lg)
            } else {
                ScrollView(.horizontal, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: LumenTheme.Spacing.xs) {
                        TimelineRuler(
                            windowStart: windowStart,
                            hourWidth: hourWidth,
                            hours: windowHours
                        )

                        ForEach(channels) { channel in
                            Button {
                                onSelectChannel(channel)
                            } label: {
                                TimelineChannelRow(
                                    channel: channel,
                                    programs: viewModel.programs(for: channel),
                                    windowStart: windowStart,
                                    hourWidth: hourWidth,
                                    hours: windowHours,
                                    date: date
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, LumenTheme.Spacing.lg)
                }
            }
        }
    }

    private func sectionHeader(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(LumenTheme.Typography.sectionTitle)
            .foregroundStyle(LumenTheme.Colors.primaryText)
            .padding(.horizontal, LumenTheme.Spacing.lg)
    }

    private static func windowStart(for date: Date) -> Date {
        let slot: TimeInterval = 30 * 60
        let seconds = date.timeIntervalSince1970
        return Date(timeIntervalSince1970: (seconds / slot).rounded(.down) * slot)
    }
}

// MARK: - Now & Next row

private struct NowNextRow: View {
    let channel: XtreamChannel
    let pair: LiveTVViewModel.NowAndNext
    let date: Date

    var body: some View {
        HStack(spacing: LumenTheme.Spacing.sm) {
            ChannelLogo(url: channel.streamIconURL, size: 40)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(channel.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                        .lineLimit(1)
                    if pair.current != nil {
                        LiveBadge()
                    }
                }

                if let current = pair.current {
                    Text(current.title)
                        .font(.caption)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                        .lineLimit(1)
                    LumenProgressBar(value: current.progress(at: date))
                } else {
                    Text("Sin EPG")
                        .font(.caption)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                }

                if let next = pair.next {
                    Text("Después: \(next.title) · \(next.start.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(LumenTheme.Spacing.sm)
        .background(
            LumenTheme.Colors.surface,
            in: RoundedRectangle(cornerRadius: LumenTheme.Radius.small, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: LumenTheme.Radius.small, style: .continuous)
                .stroke(LumenTheme.Colors.separator, lineWidth: 1)
        }
    }
}

// MARK: - Timeline

private struct TimelineRuler: View {
    let windowStart: Date
    let hourWidth: CGFloat
    let hours: Int

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<hours, id: \.self) { index in
                let hour = windowStart.addingTimeInterval(TimeInterval(index) * 3600)
                Text(hour.formatted(date: .omitted, time: .shortened))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                    .frame(width: hourWidth, alignment: .leading)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(LumenTheme.Colors.separator)
                            .frame(width: 1)
                    }
            }
        }
        .frame(height: 18)
    }
}

private struct TimelineChannelRow: View {
    let channel: XtreamChannel
    let programs: [XtreamEPGProgram]
    let windowStart: Date
    let hourWidth: CGFloat
    let hours: Int
    let date: Date

    private var totalWidth: CGFloat {
        hourWidth * CGFloat(hours)
    }

    private var windowEnd: Date {
        windowStart.addingTimeInterval(TimeInterval(hours) * 3600)
    }

    private var visiblePrograms: [XtreamEPGProgram] {
        programs.filter { $0.end > windowStart && $0.start < windowEnd }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                ChannelLogo(url: channel.streamIconURL, size: 24)
                Text(channel.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LumenTheme.Colors.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(width: totalWidth, alignment: .leading)

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: LumenTheme.Radius.small, style: .continuous)
                    .fill(LumenTheme.Colors.elevatedSurface)
                    .frame(width: totalWidth, height: 52)

                ForEach(visiblePrograms) { program in
                    ProgramBlock(program: program, date: date)
                        .frame(width: blockWidth(for: program), height: 52)
                        .offset(x: blockOffset(for: program))
                }
            }
            .frame(width: totalWidth, height: 52, alignment: .leading)
            .clipped()
        }
    }

    private func blockOffset(for program: XtreamEPGProgram) -> CGFloat {
        let start = max(program.start, windowStart)
        return CGFloat(start.timeIntervalSince(windowStart) / 3600) * hourWidth
    }

    private func blockWidth(for program: XtreamEPGProgram) -> CGFloat {
        let start = max(program.start, windowStart)
        let end = min(program.end, windowEnd)
        return max(40, CGFloat(end.timeIntervalSince(start) / 3600) * hourWidth - 2)
    }
}

private struct ProgramBlock: View {
    let program: XtreamEPGProgram
    let date: Date

    private var isLive: Bool {
        program.isLive(at: date)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                if isLive {
                    Circle()
                        .fill(LumenTheme.Colors.live)
                        .frame(width: 5, height: 5)
                }
                Text(program.title)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
            }
            Text(program.timeRangeLabel)
                .font(.system(size: 9))
                .foregroundStyle(LumenTheme.Colors.secondaryText)
                .lineLimit(1)
        }
        .foregroundStyle(LumenTheme.Colors.primaryText)
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            isLive ? LumenTheme.Colors.live.opacity(0.18) : LumenTheme.Colors.surface,
            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(
                    isLive ? LumenTheme.Colors.live.opacity(0.6) : LumenTheme.Colors.separator,
                    lineWidth: 1
                )
        }
        .padding(.trailing, 2)
    }
}

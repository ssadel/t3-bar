import SwiftUI

struct ThreadRowView: View {
    let thread: ThreadItem
    let isUnread: Bool
    let now: Date
    let action: () -> Void

    @State private var isHovered = false

    private var isEmphasized: Bool {
        thread.status != .done || isUnread
    }

    private var rowFill: Color {
        if thread.status == .needsInput {
            return Tone.amber.fill.opacity(isHovered ? 0.13 : 0.07)
        }
        return Color.primary.opacity(isHovered ? 0.06 : 0)
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 9) {
                ThreadStatusIndicator(status: thread.status, isUnread: isUnread)
                    .frame(width: 14, height: 16)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(thread.title)
                            .font(.system(size: 13, weight: isEmphasized ? .medium : .regular))
                            .foregroundStyle(isEmphasized ? .primary : .secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Spacer(minLength: 4)

                        trailingTime
                    }
                    metadata
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(height: PopoverMetrics.rowHeight)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(rowFill)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(thread.title)
    }

    private var metadata: some View {
        HStack(spacing: 5) {
            Text(thread.displayProject)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if let model = thread.shortModelLabel {
                Text("·")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                Text(model)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            if let hint = statusHint {
                Text("·")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                Text(hint.text)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(hint.tone.ink)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
        }
    }

    private var statusHint: (text: String, tone: Tone)? {
        if let attention = thread.attentionHint {
            return (attention, .amber)
        }
        if thread.status == .failed {
            return ("Failed", .red)
        }
        return nil
    }

    @ViewBuilder
    private var trailingTime: some View {
        if thread.status == .working {
            if thread.isParentRunActive || thread.activeSubagents.isEmpty {
                Text(thread.elapsedText(referenceDate: now))
                    .font(.system(size: 11.5))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        } else {
            Text(thread.relativeTimeText(referenceDate: now))
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)
        }
    }
}

struct SubagentRowView: View {
    let subagent: SubagentItem
    let now: Date
    let action: () -> Void

    @State private var isHovered = false

    private var rowFill: Color {
        if subagent.status == .needsInput {
            return Tone.amber.fill.opacity(isHovered ? 0.13 : 0.07)
        }
        return Color.primary.opacity(isHovered ? 0.055 : 0)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                ThreadStatusIndicator(
                    status: subagent.status,
                    isUnread: subagent.status == .needsInput,
                    size: .compact
                )
                .frame(width: 12, height: 12)

                Text(subagent.title)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if let model = subagent.shortModelLabel {
                    Text(model)
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .fixedSize()
                }

                Spacer(minLength: 4)

                if subagent.status == .needsInput {
                    Text(subagent.attentionHint ?? "Needs input")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Tone.amber.ink)
                        .lineLimit(1)
                } else {
                    Text(subagent.elapsedText(referenceDate: now))
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.leading, 31)
            .padding(.trailing, 8)
            .frame(height: PopoverMetrics.subagentRowHeight)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(rowFill)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(subagent.title)
    }
}

struct ThreadStatusIndicator: View {
    enum Size {
        case regular
        case compact
    }

    let status: ThreadStatus
    let isUnread: Bool
    var size: Size = .regular

    private var ringSize: CGFloat { size == .compact ? 10 : 12 }
    private var dotSize: CGFloat { size == .compact ? 5.5 : 6.5 }

    var body: some View {
        switch status {
        case .needsInput:
            Circle()
                .fill(Tone.amber.fill)
                .frame(width: dotSize, height: dotSize)
        case .working:
            WorkingRing(diameter: ringSize)
        case .done where isUnread:
            Circle()
                .fill(Tone.emerald.fill)
                .frame(width: dotSize, height: dotSize)
        case .done:
            Color.clear
                .frame(width: dotSize, height: dotSize)
        case .failed:
            Circle()
                .fill(Tone.red.fill)
                .frame(width: dotSize, height: dotSize)
        }
    }
}

/// Phase-locked to wall-clock time so every ring spins in unison; paused while the popover is closed.
private struct WorkingRing: View {
    let diameter: CGFloat

    @Environment(\.isSnapshot) private var isSnapshot
    @Environment(\.isPopoverOpen) private var isPopoverOpen

    private static let period: TimeInterval = 1.0
    private static let arcLength: CGFloat = 0.3

    private var lineWidth: CGFloat { diameter >= 12 ? 1.5 : 1.35 }

    var body: some View {
        TimelineView(.animation(paused: isSnapshot || !isPopoverOpen)) { context in
            let degrees: Double = isSnapshot
                ? 45
                : (context.date.timeIntervalSinceReferenceDate
                    .truncatingRemainder(dividingBy: Self.period) / Self.period) * 360

            ZStack {
                Circle()
                    .inset(by: lineWidth / 2)
                    .stroke(Color.primary.opacity(0.13), lineWidth: lineWidth)
                Circle()
                    .inset(by: lineWidth / 2)
                    .trim(from: 0, to: Self.arcLength)
                    .stroke(Tone.sky.fill, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(degrees))
            }
            .frame(width: diameter, height: diameter)
        }
    }
}

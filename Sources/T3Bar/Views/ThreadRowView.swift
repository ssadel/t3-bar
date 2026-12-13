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
            return Tone.amber.fill.opacity(isHovered ? 0.15 : 0.08)
        }
        return Color.primary.opacity(isHovered ? 0.06 : 0)
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                ThreadStatusIndicator(status: thread.status, isUnread: isUnread)
                    .frame(width: 16, height: 16)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 3) {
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
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(rowFill)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(thread.title)
    }

    private var metadata: some View {
        HStack(spacing: 6) {
            Text(thread.displayProject)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                )

            if let model = thread.shortModelLabel {
                Text(model)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            if let hint = statusHint {
                Text("·")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                Text(hint.text)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(hint.tone.ink)
                    .lineLimit(1)
                    .layoutPriority(1)
            } else if let subLabel = thread.subagentSummaryLabel {
                Text("·")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                Text(subLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Tone.sky.ink)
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
            // Avoid duplicating elapsed time on the parent row when only nested subagents are running
            if thread.isParentRunActive || thread.activeSubagents.isEmpty {
                Text(thread.elapsedText(referenceDate: now))
                    .font(.system(size: 11.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Tone.sky.ink)
            }
        } else {
            Text(thread.relativeTimeText(referenceDate: now))
                .font(.system(size: 11.5))
                .monospacedDigit()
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
            return Tone.amber.fill.opacity(isHovered ? 0.14 : 0.07)
        }
        return Color.primary.opacity(isHovered ? 0.055 : 0)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: "arrow.turn.down.right")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.quaternary)
                    .frame(width: 12)

                ThreadStatusIndicator(
                    status: subagent.status,
                    isUnread: subagent.status == .needsInput,
                    size: .compact
                )
                .frame(width: 13, height: 13)

                Text(subagent.title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if let model = subagent.shortModelLabel {
                    Text(model)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .fixedSize()
                }

                Spacer(minLength: 4)

                if subagent.status == .needsInput {
                    Text(subagent.attentionHint ?? "Needs input")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Tone.amber.ink)
                        .lineLimit(1)
                } else {
                    Text(subagent.elapsedText(referenceDate: now))
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Tone.sky.ink.opacity(0.85))
                }
            }
            .padding(.leading, 15)
            .padding(.trailing, 8)
            .frame(height: PopoverMetrics.subagentRowHeight)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(rowFill)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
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

    private var ringSize: CGFloat { size == .compact ? 9.5 : 11 }
    private var dotSize: CGFloat { size == .compact ? 6 : 7 }
    private var haloSize: CGFloat { size == .compact ? 12 : 14 }

    var body: some View {
        switch status {
        case .needsInput:
            ZStack {
                Circle()
                    .fill(Tone.amber.fill.opacity(0.25))
                    .frame(width: haloSize, height: haloSize)
                Circle()
                    .fill(Tone.amber.fill)
                    .frame(width: dotSize, height: dotSize)
            }
        case .working:
            WorkingRing(diameter: ringSize)
        case .done where isUnread:
            Circle()
                .fill(Tone.emerald.fill)
                .frame(width: dotSize, height: dotSize)
        case .done:
            Image(systemName: "checkmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.tertiary)
        case .failed:
            ZStack {
                Circle()
                    .fill(Tone.red.fill.opacity(0.2))
                    .frame(width: haloSize, height: haloSize)
                Image(systemName: "exclamationmark")
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(Tone.red.ink)
            }
        }
    }
}

/// Smooth, constant-speed spinner that never catches up across popover open/close cycles.
private struct WorkingRing: View {
    let diameter: CGFloat

    @Environment(\.isSnapshot) private var isSnapshot
    @State private var isSpinning = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(Tone.sky.fill.opacity(0.25), lineWidth: 1.75)
            Circle()
                .trim(from: 0, to: 0.3)
                .stroke(Tone.sky.fill, style: StrokeStyle(lineWidth: 1.75, lineCap: .round))
                .rotationEffect(.degrees(isSnapshot ? 45 : (isSpinning ? 360 : 0)))
        }
        .frame(width: diameter, height: diameter)
        .onAppear {
            guard !isSnapshot else { return }
            isSpinning = false
            withAnimation(.linear(duration: 1.0).repeatForever(autoreverses: false)) {
                isSpinning = true
            }
        }
        .onDisappear {
            isSpinning = false
        }
    }
}
